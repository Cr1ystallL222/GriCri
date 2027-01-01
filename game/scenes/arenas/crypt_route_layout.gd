extends Node3D
## Geometry and walkable footprint are laid out in the same room coordinates.

const MASONRY := preload("res://scenes/arenas/crypt_route_masonry.gdshader")
const BoarMerchant := preload("res://scenes/arenas/boar_merchant.gd")
const Art := preload("res://scenes/arenas/crypt_route_art.gd")
const WATER := preload("res://scenes/arenas/crypt_route_water.gdshader")
const SCONCE := preload("res://scenes/arenas/crypt_wall_sconce.tscn")
const BASTION := preload("res://assets/models/arenas/bastion_courtyard.glb")
const RELICS := preload("res://assets/models/arenas/crypt_relics.glb")
const GATE_CLOSE_SFX: AudioStream = preload("res://assets/audio/gate_close.wav")
const GATE_OPEN_SFX: AudioStream = preload("res://assets/audio/gate_open.wav")
const HALF_SIZES: Array[Vector2i] = [
	Vector2i(12, 11), Vector2i(13, 12), Vector2i(11, 11), Vector2i(14, 12),
	Vector2i(13, 12), Vector2i(13, 11), Vector2i(15, 14), Vector2i(8, 8), Vector2i(8, 9)
]
const TITLES: Array[String] = [
	"Въездной двор", "Клуатр под открытым небом", "Архив погребений",
	"Двор цистерн", "Королевская кузня", "Виадук", "Двор Пламенного престола", "Часовня источника"
]
const MAP_NAMES: Array[String] = [
	"Двор", "Клуатр", "Архив", "Цистерны", "Кузня", "Виадук", "Тронный зал", "Источник"
]
const TONES: Array[Color] = [
	Color("#66616b"), Color("#646956"), Color("#655b63"), Color("#516570"),
	Color("#69554d"), Color("#5d6370"), Color("#716061"), Color("#496c68"), Color("#78634e")
]
const HALL_WIDTH: int = 6
const CORRIDOR_WALL_HEIGHT: float = 3.9
const CORRIDOR_WALL_THICKNESS: float = 0.55
const LIGHT_TONES: Array[Color] = [Color("#ffb06e"), Color("#ebc48b"), Color("#c59c96"),
	Color("#81c5dd"), Color("#ff8b50"), Color("#8ab3e4"), Color("#f0a36d"), Color("#82d3bf"), Color("#f0c17f")]
const DAMP: Array[float] = [0.28, 0.52, 0.46, 0.76, 0.08, 0.36, 0.16, 0.42, 0.29]

const ROOM_GRID: Array[Vector2i] = [
	Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(1, -1),
	Vector2i(2, -1), Vector2i(1, -2), Vector2i(2, -2),
	Vector2i(3, -2), Vector2i(2, -3), Vector2i(3, -3)
]
const MIN_GRID_SPACING: int = 42
const MAX_GRID_SPACING: int = 49
const EDGES: Array[Vector2i] = [
	Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 3), Vector2i(2, 3),
	Vector2i(3, 4), Vector2i(3, 5), Vector2i(4, 6), Vector2i(5, 6),
	Vector2i(6, 7), Vector2i(6, 8), Vector2i(7, 9), Vector2i(8, 9)
]
const GUARD_WING: int = 1
const CROSS_FIRE_WING: int = 2
const THRONE: int = 9
const SHRINE: int = 10
const SHRINE_EDGE: int = 12
const TREASURY_ROOMS: Array[int] = [11, 12]
const TREASURY_EDGES: Array[int] = [13, 14]
const SHOP: int = 13
const SHOP_EDGE: int = 15
const OPTIONAL_EDGES: Array[int] = [SHRINE_EDGE, 13, 14, SHOP_EDGE]

class Passage:
	var rooms: Vector2i
	var source: Vector2i
	var destination: Vector2i
	var direction: Vector2i
	var gates: Array[StaticBody3D] = []
	var is_open: bool = false
	var tween: Tween
	var waypoints: PackedVector3Array

var passages: Array[Passage] = []
var route_edges: Array[Vector2i] = []
var shrine_marker: Marker3D
var shrine_lamp: OmniLight3D
var shop_marker: Marker3D
var shop_merchant: BoarMerchant
var treasury_markers: Dictionary[int, Marker3D] = {}
var treasury_lids: Dictionary[int, Node3D] = {}
var mirrored: bool = false
var themes: Array[int] = []
var _corridor_cells: Dictionary[Vector2i, bool] = {}
var _route_seed: int
var rooms: Array[Rect2i] = []
var centers: Array[Vector2i] = []
var _floors: Array[Rect2i] = []
var _blocked: Array[Rect2] = []
var _stone: ShaderMaterial
var _floor: ShaderMaterial
var _trim: StandardMaterial3D = _material(Color("#938578"))
var _iron: StandardMaterial3D = _material(Color("#292629"), 0.6)
var _oak: StandardMaterial3D = _material(Color("#433127"))
var _cloth: StandardMaterial3D = _material(Color("#612e2d"))
var _water := ShaderMaterial.new()
var _art := Art.new()
var _coal: StandardMaterial3D = _material(Color("#732b18"))
var _prop_meshes: Dictionary[StringName, Mesh] = {}
var _grate_mesh: ArrayMesh
var _rng := RandomNumberGenerator.new()


func build(navigation: NavigationRegion3D, spawns: Node3D, run_seed: int) -> void:
	_route_seed = run_seed
	_rng.seed = run_seed
	_water.shader = WATER
	_load_props(BASTION)
	_load_props(RELICS)
	_coal.emission_enabled = true
	_coal.emission = Color("#d44017")
	_coal.emission_energy_multiplier = 1.15
	var order: Array[int] = [1, 2, 3, 4, 5]
	for i: int in range(order.size() - 1, 0, -1):
		var other: int = _rng.randi_range(0, i)
		var previous: int = order[i]
		order[i] = order[other]
		order[other] = previous
	# Both consistent routes visit all five themes. Mixed routes can revisit
	# a theme in a different wing, with a different room between visits.
	var alternate: Array[int] = [order[2], order[4], order[0]]
	if _rng.randi_range(0, 1) == 1:
		alternate = [order[4], order[0], order[2]]
	themes.assign([0, order[0], alternate[0], order[1], order[2], alternate[1],
		order[3], order[4], alternate[2], 6, 7, 7, 7, 8])
	mirrored = (run_seed & 1) == 1
	var sign_x: int = -1 if mirrored else 1
	var spacing_x: PackedInt32Array = _grid_coordinates()
	var spacing_y: PackedInt32Array = _grid_coordinates()
	for slot: Vector2i in ROOM_GRID:
		centers.append(Vector2i(spacing_x[slot.x] * sign_x, -spacing_y[-slot.y]))
	if _rng.randi_range(0, 1) == 0:
		centers.append(Vector2i(0, spacing_y[1]))
	else:
		centers.append(Vector2i(-spacing_x[1] * sign_x, 0))
	var other_wing: Vector2i = Vector2i(-spacing_x[1] * sign_x, 0) if centers[SHRINE].x == 0 else Vector2i(0, spacing_y[1])
	centers.append(other_wing)
	centers.append(centers[THRONE] + Vector2i(sign_x * _rng.randi_range(MIN_GRID_SPACING, MAX_GRID_SPACING), 0))
	var shop_offset := Vector2i(-sign_x * 38, 0)
	centers.append(centers[SHRINE] + shop_offset)
	route_edges = EDGES.duplicate()
	route_edges.append(Vector2i(0, SHRINE))
	route_edges.append(Vector2i(0, TREASURY_ROOMS[0]))
	route_edges.append(Vector2i(THRONE, TREASURY_ROOMS[1]))
	route_edges.append(Vector2i(SHRINE, SHOP))
	for i: int in centers.size():
		var extent: Vector2i = HALF_SIZES[themes[i]]
		var rect := Rect2i(centers[i] - extent, extent * 2)
		rooms.append(rect)
		_floors.append(rect)
	for edge: Vector2i in route_edges:
		_link_rooms(edge)
	for i: int in rooms.size():
		_build_room(i, rooms[i])
		if i <= THRONE:
			_add_spawns(i, rooms[i], spawns)
	_build_corridor_walls()
	navigation.navigation_mesh = _make_navigation()


func _grid_coordinates() -> PackedInt32Array:
	var result := PackedInt32Array([0])
	for i: int in 3:
		result.append(result[i] + _rng.randi_range(MIN_GRID_SPACING, MAX_GRID_SPACING))
	return result


func _load_props(pack: PackedScene) -> void:
	var props: Node3D = pack.instantiate()
	for child: MeshInstance3D in props.find_children("*", "MeshInstance3D", true, false):
		_prop_meshes[child.name] = child.mesh
	props.free()


func title_for(room: int, short: bool = false) -> String:
	if room in TREASURY_ROOMS:
		return "Сокровища" if short else "Сокровищница"
	if room == SHOP:
		return "Лавка" if short else "Лавка угольщика"
	var name: String = MAP_NAMES[themes[room]] if short else TITLES[themes[room]]
	if not short and room in [2, 5, 8]:
		return name + " · боковое крыло"
	return name


func exits_from(room: int) -> Array[int]:
	var exits: Array[int] = []
	for i: int in passages.size():
		if passages[i].rooms.x == room and i < SHRINE_EDGE:
			exits.append(i)
	return exits


func set_passage_open(index: int, opened: bool, play_sfx: bool = true) -> void:
	var link: Passage = passages[index]
	if link.is_open == opened:
		return
	link.is_open = opened
	if link.tween != null and link.tween.is_valid():
		link.tween.kill()
	link.tween = create_tween().set_parallel(true)
	var dur: float = 0.78 if opened else 0.42
	var trans: Tween.TransitionType = Tween.TRANS_CUBIC if opened else Tween.TRANS_BOUNCE
	for gate: StaticBody3D in link.gates:
		link.tween.tween_property(gate, "position:y", 4.25 if opened else 0.0, dur).set_trans(trans).set_ease(Tween.EASE_OUT)
		if play_sfx and is_inside_tree():
			var jamb: Node3D = gate.get_parent() as Node3D
			_play_gate_audio(jamb.global_position + Vector3.UP * 1.4, opened)
			if not opened:
				link.tween.tween_callback(_spawn_gate_slam_dust.bind(jamb)).set_delay(dur)


func _play_gate_audio(world_pos: Vector3, opened: bool) -> void:
	var stream: AudioStream = GATE_OPEN_SFX if opened else GATE_CLOSE_SFX
	if stream == null:
		return
	var asp: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
	asp.stream = stream
	asp.unit_size = 9.0
	asp.max_distance = 32.0
	asp.volume_db = -1.5 if not opened else -4.0
	asp.pitch_scale = randf_range(0.92, 1.06)
	add_child(asp)
	asp.global_position = world_pos
	asp.finished.connect(asp.queue_free)
	asp.play()


func _spawn_gate_slam_dust(jamb: Node3D) -> void:
	var dust: CPUParticles3D = CPUParticles3D.new()
	var dm: SphereMesh = SphereMesh.new()
	dm.radius = 0.18
	dm.height = 0.24
	dm.radial_segments = 5
	dm.rings = 3
	var dmat: StandardMaterial3D = StandardMaterial3D.new()
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.albedo_color = Color(0.32, 0.29, 0.27, 0.52)
	dm.material = dmat
	dust.mesh = dm
	dust.amount = 16
	dust.one_shot = true
	dust.explosiveness = 0.92
	dust.lifetime = 0.65
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(2.6, 0.1, 0.3)
	dust.direction = Vector3.UP
	dust.spread = 75.0
	dust.initial_velocity_min = 0.8
	dust.initial_velocity_max = 2.4
	dust.gravity = Vector3(0.0, -1.5, 0.0)
	dust.emitting = true
	add_child(dust)
	dust.global_transform = jamb.global_transform.translated(Vector3.UP * 0.15)
	dust.finished.connect(dust.queue_free)


func _wall_apertures(id: int, side: Vector2i) -> Array[int]:
	var openings: Array[int] = []
	for link: Passage in passages:
		if link.rooms.x == id and link.direction == side:
			openings.append(_side_coordinate(link.source - centers[id], side))
		elif link.rooms.y == id and link.direction == -side:
			openings.append(_side_coordinate(link.destination - centers[id], side))
	openings.sort()
	return openings


func _room_wall_end(room: Node3D, id: int, side: Vector2i, extent: Vector2i, height: float) -> void:
	var sideways: bool = side.x != 0
	var span: float = extent.y if sideways else extent.x
	var normal: float = side.x * extent.x if sideways else side.y * extent.y
	var start: float = -span
	for opening: int in _wall_apertures(id, side):
		var cut: float = opening - HALL_WIDTH * 0.5
		_wall_strip(room, sideways, normal, start, cut, height)
		var arch := Node3D.new()
		arch.position = Vector3(normal, 0, opening) if sideways else Vector3(opening, 0, normal)
		arch.rotation.y = PI * 0.5 if sideways else 0.0
		room.add_child(arch)
		_arch(arch, Vector3.ZERO, HALL_WIDTH * 0.5 + 0.2, 3.55)
		start = opening + HALL_WIDTH * 0.5
	_wall_strip(room, sideways, normal, start, span, height)


func _wall_strip(room: Node3D, sideways: bool, normal: float, start: float, end: float, height: float) -> void:
	if end - start <= 0.01:
		return
	var mid: float = (start + end) * 0.5
	var at := Vector3(normal, 0, mid) if sideways else Vector3(mid, 0, normal)
	var size := Vector3(0.65, height, end - start) if sideways else Vector3(end - start, height, 0.65)
	_wall(room, at, size)


static func _side_coordinate(point: Vector2i, side: Vector2i) -> int:
	return point.y if side.x != 0 else point.x


func _build_room(id: int, rect: Rect2i) -> void:
	var index: int = themes[id]
	var room := Node3D.new()
	room.name = "%s%d" % [["Arrival", "Cloister", "Archive", "Cistern", "Forge", "Viaduct", "CrownCourt", "Shrine", "Shop"][index], id]
	if id in TREASURY_ROOMS:
		room.name = "Treasury%d" % id
	room.position = Vector3(centers[id].x, 0.0, centers[id].y)
	add_child(room)
	_stone = _masonry(TONES[index], Vector2(1.48, 0.55), DAMP[index])
	_floor = _masonry(TONES[index].darkened(0.18), Vector2(1.13, 1.08), DAMP[index] * 0.86)
	var width: float = rect.size.x
	var depth: float = rect.size.y
	_box(room, Vector3(0, -0.28, 0), Vector3(width + 0.18, 0.56, depth + 0.18), _floor, true)
	var wall_height: float = 6.0 if index in [2, 4] else (1.80 if index == 5 else 4.85)
	for side: int in [-1, 1]:
		var x: float = side * width * 0.5
		var flank := Vector2i(side, 0)
		_room_wall_end(room, id, flank, rect.size / 2, wall_height)
		var openings: Array[int] = _wall_apertures(id, flank)
		for z: int in range(-int(depth * 0.5) + 2, int(depth * 0.5), 4):
			if _clear_of_openings(openings, z, 4.1):
				_pier(room, Vector3(x - side * 0.36, 0, z), wall_height - 0.2, 1.15)
		if index in [2, 4]:
			_box(room, Vector3(x * 0.49, 5.34, 0), Vector3(width * 0.50, 0.33, depth - 1.0), _stone, true, false)
		else:
			for z: int in range(-int(depth * 0.5) + 1, int(depth * 0.5), 3):
				if not _clear_of_openings(openings, z, HALL_WIDTH * 0.5 + 0.60):
					continue
				_box(room, Vector3(x, wall_height + 0.37, z), Vector3(0.90, 0.75, 1.18), _stone)
		_room_wall_end(room, id, Vector2i(0, side), rect.size / 2, 5.35)
	for side: int in [-1, 1]:
		var openings: Array[int] = _wall_apertures(id, Vector2i(side, 0))
		if index == 5:
			# The viaduct has low parapets. Its sconces attach to the taller piers.
			for z: float in [-6.0, 6.0, -2.0, 2.0]:
				if _clear_of_openings(openings, z, 4.0):
					_sconce(room, Vector3(side * (10.0 - 1.42 * 0.5), 2.27, z), side, index)
		else:
			var wall_face: float = side * (width * 0.5 - 0.65 * 0.5)
			for z: float in [-depth * 0.23, depth * 0.23]:
				var mount_z: float = z if _clear_of_openings(openings, z, 3.28) else signf(z) * (depth * 0.5 - 1.45)
				if _clear_of_openings(openings, mount_z, 3.28):
					_sconce(room, Vector3(wall_face, 2.45, mount_z), side, index)
	if id in TREASURY_ROOMS:
		_build_treasury(room, id)
	elif id == SHOP:
		_build_shop(room)
	else:
		_decorate(room, id, index, width, depth)
		_art.dress(room, index, _route_seed ^ (id * 1637), width, depth, _wall_apertures(id, Vector2i.UP),
			_wall_apertures(id, Vector2i.LEFT), _wall_apertures(id, Vector2i.RIGHT))
	if id <= THRONE:
		_shuffle_furnishings(room, id, index)
	_set_dressing_colliders(room, index)
	for i: int in 25:
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var point := Vector3(side * (width * 0.5 - _rng.randf_range(0.68, 1.4)), 0.09,
			_rng.randf_range(-depth * 0.43, depth * 0.43))
		var chip: MeshInstance3D = _box(room, point, Vector3(_rng.randf_range(0.13, 0.39), 0.18, 0.24), _stone)
		chip.rotation.y = _rng.randf_range(0, TAU)
	if index not in [2, 4]:
		_light(room, Vector3(0, 8.2, 0), Color("#9cb9ec"), 2.2, 15.0)


func _sconce(room: Node3D, mount: Vector3, side: int, theme: int) -> void:
	var fixture := SCONCE.instantiate() as Node3D
	fixture.position = mount
	fixture.rotation.y = -side * PI * 0.5
	room.add_child(fixture)
	_light(room, mount + Vector3(-side * 0.76, 0.04, 0), LIGHT_TONES[theme],
		2.45 if theme in [4, 6] else 3.05, 10.4)


static func _clear_of_openings(openings: Array[int], point: float, clearance: float) -> bool:
	for opening: int in openings:
		if absf(point - opening) <= clearance:
			return false
	return true


func _decorate(room: Node3D, id: int, index: int, width: float, depth: float) -> void:
	match index:
		0: # Cart staging and a stone compass frame a broad central approach.
			_fortress_standard(room)
			_imported(room, &"CentralMedallion", Vector3.UP * 0.007)
			# Статуя и мёртвое дерево теперь из crypt_relics.glb (строго на Y=0.0) и разнесены по разным сторонам двора!
			var tree: MeshInstance3D = _imported(room, &"GnarledDeadTree", Vector3(-6.8, 0.0, 2.2))
			tree.rotation.y = 0.42
			_attach_collider(room, Vector3(-6.8, 1.2, 2.2), Vector3(1.1, 2.4, 1.1), true)
			var cart := Vector3(-6.2, 0.0, -6.63)
			_imported(room, &"BrokenHandcart", cart)
			_attach_collider(room, cart + Vector3(0, 0.48, 0.40), Vector3(1.83, 0.96, 2.36), true)
			var guard_statue: MeshInstance3D = _imported(room, &"HoodedGuardianStatue", Vector3(6.8, 0.0, -4.4))
			guard_statue.rotation.y = -0.68
			_attach_collider(room, Vector3(6.8, 1.1, -4.4), Vector3(1.05, 2.2, 1.05), true)
			for i: int in 3:
				_crate(room, Vector3(-6.3, 0.0, 5.85 + i * 1.14), 0.87)
			for side: int in [-1, 1]:
				_brazier(room, Vector3(side * 5.9, 0, -5.7))
				var plinth := Vector3(side * 8.73, 0.0, -depth * 0.5 + 2.45)
				_box(room, plinth + Vector3.UP * 0.29, Vector3(1.38, 0.58, 1.32), _stone, true)
				_box(room, plinth + Vector3.UP * 0.64, Vector3(1.57, 0.15, 1.49), _trim)
				var guardian: MeshInstance3D = _imported(room, &"HoodedGuardianStatue", plinth + Vector3.UP * 0.72)
				guardian.scale = Vector3.ONE * 0.74
				guardian.rotation.y = side * -0.78
		1: # Two roofed arcades surround the open, mossy garden.
			for side: int in [-1, 1]:
				for z: int in [-6, -2, 2, 6]:
					if _away_from_side_door(id, side, z):
						_pier(room, Vector3(side * 7.3, 0, z), 3.8, 0.94)
				_box(room, Vector3(side * 9.0, 3.98, 0), Vector3(4.0, 0.27, depth - 3.8), _stone, true, false)
			var earth := _masonry(Color("#4b5437"), Vector2(0.54, 0.44))
			var votive := Vector3(3.0, 0.38, -3.3)
			_imported(room, &"CloisterVotive", votive)
			_attach_collider(room, votive + Vector3.UP * 0.43, Vector3(0.93, 0.86, 0.58), true)
			for z: float in [-3.3, 3.3]:
				for side: int in [-1, 1]:
					_box(room, Vector3(side * 3.0, 0.19, z), Vector3(2.6, 0.38, 1.2), earth, true)
					_box(room, Vector3(side * 3.0, 0.11, z + 0.60), Vector3(2.7, 0.22, 0.12), _trim, true)
					for blade: int in 6:
						var height: float = _rng.randf_range(0.13, 0.38)
						var sprig: MeshInstance3D = _box(room, Vector3(side * 3.0 - 0.92 + blade * 0.36, 0.39 + height * 0.4,
								z + _rng.randf_range(-0.4, 0.4)), Vector3(0.045, height, 0.051), earth)
						sprig.rotation.z = _rng.randf_range(-0.36, 0.36)
			for side: int in [-1, 1]:
				for z: float in [-4.0, 0.0, 4.0]:
					if _away_from_side_door(id, side, z):
						_arch(room, Vector3(side * 7.3, 0, z), 1.65, 2.25)
		2: # Low roof and stone ribs frame the burial archive's separate aisles.
			_box(room, Vector3(0, 5.57, 0), Vector3(9.8, 0.30, depth), _stone, true, false)
			for z: float in [-8.9, -3.0, 3.0, 8.9]:
				_box(room, Vector3(0, 5.31, z), Vector3(width * 0.55, 0.28, 0.38), _trim)
			_light(room, Vector3(0, 4.65, 0), Color("#aaa6c1"), 1.5, 9.0)
			for z: float in [-5.8, 0.0, 5.8]:
				_arch(room, Vector3(0, 0, z), 5.0, 3.35)
			for side: int in [-1, 1]:
				for z: float in [-3.65, 3.65]:
					_box(room, Vector3(side * 5.4, 0.40, z), Vector3(1.18, 0.8, 2.35), _stone, true)
					_box(room, Vector3(side * 5.4, 0.87, z), Vector3(1.32, 0.19, 2.55), _trim, true)
					var lid: MeshInstance3D = _imported(room, &"EffigyLid", Vector3(side * 5.4, 0.96, z))
					lid.rotation.y = PI if (side > 0) != (z > 0) else 0.0
		3: # Twin cisterns and a dry central strip with side crossings.
			for side: int in [-1, 1]:
				for z: float in [-5.65, 5.65]:
					var pool := Vector3(side * 7.6, 0, z)
					var mouth: MeshInstance3D = _imported(room, &"CisternSpout",
						pool + Vector3(side * 1.56, 1.65, -1.60))
					mouth.rotation.y = 0.0 if side > 0 else PI
					_box(room, pool + Vector3.UP * 0.18, Vector3(3.8, 0.36, 4.0), _stone, true)
					_box(room, pool + Vector3.UP * 0.365, Vector3(3.53, 0.025, 3.73), _water)
					for lip: int in [-1, 1]:
						_box(room, pool + Vector3(lip * 1.86, 0.42, 0), Vector3(0.18, 0.21, 4.0), _trim)
						_box(room, pool + Vector3(0, 0.42, lip * 1.94), Vector3(3.8, 0.21, 0.18), _trim)
			_box(room, Vector3(0, 0.013, 0), Vector3(3.35, 0.022, depth - 1.0), _masonry(Color("#63717b"), Vector2(0.63, 1.02)))
		4: # Tall furnaces, anvils and tool racks leave three routes through the forge.
			for side: int in [-1, 1]:
				var pos := Vector3(side * (width * 0.5 - 2.0), 0, -4.7)
				_box(room, pos + Vector3.UP * 1.54, Vector3(2.2, 3.08, 2.25), _stone, true)
				_box(room, pos + Vector3(0, 0.76, 1.15), Vector3(1.25, 0.71, 0.12), _coal)
				_box(room, pos + Vector3.UP * 3.8, Vector3(1.08, 1.51, 1.10), _iron)
				_light(room, pos + Vector3(0, 1.3, 1.72), Color("#ff753b"), 5.3, 8.2)
				for band: int in 3:
					_box(room, pos + Vector3(0, 0.53 + 0.23 * band, 1.22), Vector3(1.34, 0.061, 0.11), _iron)
				var bench := Vector3(side * 4.45, 0, 2.0)
				_box(room, bench + Vector3.UP * 0.41, Vector3(1.2, 0.82, 2.75), _oak, true)
				_box(room, bench + Vector3.UP * 0.87, Vector3(1.5, 0.18, 2.98), _iron)
				var anvil: MeshInstance3D = _imported(room, &"ForgedAnvil", bench + Vector3(0, 0.96, 0.41))
				anvil.rotation.y = side * PI * 0.5
				for j: int in 3:
					_box(room, bench + Vector3(0, 1.0, -0.85 + j * 0.55), Vector3(0.76, 0.10, 0.13), _iron)
		5: # Low parapets, tall buttresses and a clear view over the ravine.
			_imported(room, &"BastionCliffBase", Vector3(0, -0.79, 0)).scale = Vector3(width / 22.65, 1.0, depth / 20.65)
			_imported(room, &"DistantViaducts", Vector3(-214.0 - room.position.x, 3.8, -8.0))
			_imported(room, &"DistantViaductArches", Vector3(-214.0 - room.position.x, 3.8, -8.0))
			_imported(room, &"BastionCliffBase", Vector3(182.0 - room.position.x, -3.9, -4.4)).scale = Vector3(0.67, 1.05, 0.81)
			for s: int in [-1, 1]:
				for z: int in [-6, -2, 2, 6]:
					if _away_from_side_door(id, s, z):
						_pier(room, Vector3(s * 10.0, 0, z), 2.65, 1.42)
						_box(room, Vector3(s * 10.0, -2.95, z), Vector3(1.48, 5.9, 1.42), _stone)
				for z: float in [-5.0, 5.0]:
					_brazier(room, Vector3(s * 6.1, 0, z))
				var marker := Vector3(s * 10.1, 0, 8.8)
				var waystone: MeshInstance3D = _imported(room, &"ViaductMilepost", marker)
				waystone.rotation.y = s * -0.84
				_attach_collider(room, marker + Vector3.UP * 0.48, Vector3(0.94, 0.96, 0.94), true)
			_inlay(room, Vector3.ZERO, 3.25, 0.11)
			var vista: float = -1.0 if mirrored else 1.0
			for i: int in 3:
				var distant := Vector3(vista * (20.2 + i * 6.1), -0.8 - i * 1.3, -11.0 - i * 3.7)
				_distant_watchtower(room, distant, 10.4 - i * 1.25, 3.4 - i * 0.32)
		6: # A central court with a clear boss footprint and a recessed ceremonial end.
			_inlay(room, Vector3(0, 0, -0.5), 6.3, 0.13)
			_inlay(room, Vector3(0, 0, -0.5), 5.85, 0.06)
			_box(room, Vector3(0, 0.13, -9.83), Vector3(5.4, 0.26, 3.78), _masonry(Color("#4b3944"), Vector2(0.86, 0.48), 0.08), true)
			_box(room, Vector3(0, 0.37, -10.09), Vector3(4.65, 0.22, 3.18), _stone, true)
			_box(room, Vector3(0, 0.565, -10.39), Vector3(4.0, 0.17, 2.54), _trim, true)
			_arch(room, Vector3(0, 0, -10.37), 3.86, 5.55)
			for side: int in [-1, 1]:
				var foot := Vector3(side * 4.12, 0, -11.38)
				_pier(room, foot, 6.35, 1.30)
				_box(room, foot + Vector3.UP * 6.46, Vector3(1.56, 0.23, 1.50), _trim)
			_light(room, Vector3(0, 3.5, 1.6), Color("#f0a371"), 1.62, 14.0)
			_box(room, Vector3(0.0, 3.92, -depth * 0.5 + 0.50), Vector3(1.72, 3.28, 0.13), _cloth)
			_imported(room, &"AshenThrone", Vector3(0, 0.65, -10.56))
			_light(room, Vector3(0.0, 3.2, -10.65), Color("#e96a4a"), 4.1, 8.6)
			for side: int in [-1, 1]:
				for z: float in [-6.4, 7.2]:
					_pier(room, Vector3(side * 8.05, 0, z), 5.4, 1.5)
					_brazier(room, Vector3(side * 6.2, 0, z))


		7:
			_build_shrine(room)


func _distant_watchtower(room: Node3D, at: Vector3, height: float, width: float) -> void:
	_box(room, at + Vector3.UP * height * 0.37, Vector3(width, height * 0.74, width), _stone)
	_box(room, at + Vector3.UP * height * 0.72, Vector3(width * 1.21, 0.29, width * 1.21), _trim)
	_box(room, at + Vector3.UP * height * 0.80, Vector3(width * 1.16, height * 0.14, width * 1.16), _stone)
	for side: int in [-1, 1]:
		for offset: int in [-1, 0, 1]:
			var crenel := Vector3(offset * width * 0.48, height * 0.88, side * width * 0.50)
			_box(room, at + crenel, Vector3(width * 0.20, 0.67, width * 0.18), _stone)
		_box(room, at + Vector3(width * 0.502 * side, height * 0.60, 0), Vector3(0.06, 0.98, 0.30), _coal)
		_box(room, at + Vector3(0, height * 0.60, width * 0.502 * side), Vector3(0.30, 0.98, 0.06), _coal)


func _build_shrine(room: Node3D) -> void:
	var altar := Vector3(0, 0, 2.85)
	_inlay(room, altar, 2.48, 0.13)
	_inlay(room, altar, 2.13, 0.052)
	_box(room, altar + Vector3.UP * 0.14, Vector3(2.4, 0.28, 1.65), _stone, true)
	_box(room, altar + Vector3.UP * 0.49, Vector3(1.45, 0.65, 1.1), _stone, true)
	_box(room, altar + Vector3.UP * 0.84, Vector3(1.65, 0.13, 1.27), _trim)
	_arch(room, Vector3(0, 0, 5.8), 3.35, 3.55)
	_imported(room, &"BronzeFont", altar + Vector3.UP * 0.905)
	for side: int in [-1, 1]:
		var lantern: MeshInstance3D = _imported(room, &"ChapelLantern", altar + Vector3(side * 0.60, 0.905, -0.32))
		lantern.scale = Vector3.ONE * 0.77
	shrine_marker = Marker3D.new()
	shrine_marker.position = altar
	room.add_child(shrine_marker)
	shrine_lamp = OmniLight3D.new()
	shrine_lamp.light_color = Color("#91e6ba")
	shrine_lamp.light_energy = 4.5
	shrine_lamp.omni_range = 9.0
	room.add_child(shrine_lamp)
	shrine_lamp.position = altar + Vector3.UP * 1.32
	for side: int in [-1, 1]:
		_light(room, Vector3(side * 5.6, 2.9, -1.0), Color("#477e88"), 2.5, 8.2)



func _fortress_standard(room: Node3D) -> void:
	# Two timbers brace the shield above the inner courtyard, leaving the floor open.
	var face := Vector3(0, 3.65, -7.40)
	for side: int in [-1, 1]:
		var post := face + Vector3.RIGHT * side * 0.96
		_box(room, Vector3(post.x, 1.77, post.z), Vector3(0.20, 3.54, 0.22), _oak, true)
		_box(room, Vector3(post.x, 0.15, post.z), Vector3(0.29, 0.30, 0.33), _trim)
	_box(room, face, Vector3(2.42, 0.22, 0.23), _oak)
	_box(room, face + Vector3(0, -0.55, 0.04), Vector3(1.43, 0.99, 0.16), _cloth)
	var crest := Label3D.new()
	crest.text = "ПОГАСШИЙ ГОРН"
	crest.font_size = 34
	crest.pixel_size = 0.0031
	crest.modulate = Color("#dec38e")
	crest.position = face + Vector3(0, -0.55, 0.14)
	room.add_child(crest)


func _build_treasury(room: Node3D, id: int) -> void:
	var bronze: StandardMaterial3D = _material(Color("#ad8252"), 0.62, 0.56)
	var light_color := Color("#ceabff") if id == TREASURY_ROOMS[0] else Color("#ffb76f")
	var point := Vector3(0, 0, 0)
	_inlay(room, point, 2.80, 0.12)
	_inlay(room, point, 2.48, 0.055)
	_box(room, point + Vector3.UP * 0.10, Vector3(2.6, 0.20, 1.74), _trim, true)
	_box(room, point + Vector3.UP * 0.47, Vector3(1.76, 0.59, 0.94), _oak, true)
	var lid := Node3D.new()
	lid.position = point + Vector3(0, 0.79, 0.48)
	room.add_child(lid)
	_box(lid, Vector3(0, 0.09, -0.46), Vector3(1.88, 0.25, 1.03), _oak)
	for side: int in [-1, 1]:
		_box(lid, Vector3(side * 0.64, 0.21, -0.46), Vector3(0.13, 0.084, 1.07), bronze)
		_box(room, Vector3(side * 0.64, 0.46, -0.477), Vector3(0.13, 0.66, 0.048), bronze)
		for z: float in [-6.0, 6.0]:
			_pier(room, Vector3(side * 6.0, 0, z), 2.7, 0.61)
			_brazier(room, Vector3(side * 5.6, 0, z))
	_box(room, Vector3(0, 0.65, -0.51), Vector3(0.28, 0.26, 0.09), bronze)
	_light(room, point + Vector3.UP * 2.4, light_color, 3.65, 8.6)
	var marker := Marker3D.new()
	marker.position = point
	room.add_child(marker)
	treasury_markers[id] = marker
	treasury_lids[id] = lid



func _build_shop(room: Node3D) -> void:
	var direction: Vector2i = passages[SHOP_EDGE].direction
	var forward := Vector3(direction.x, 0, direction.y)
	var stall := Node3D.new()
	stall.position = forward * 4.45
	stall.rotation.y = atan2(-forward.x, -forward.z)
	room.add_child(stall)
	var brass: StandardMaterial3D = _material(Color("#af8351"), 0.62, 0.58)
	var felt: StandardMaterial3D = _material(Color("#3a3530"))
	shop_merchant = BoarMerchant.new()
	shop_merchant.name = "BoarMerchant"
	shop_merchant.position = Vector3(0, 0, -0.99)
	stall.add_child(shop_merchant)
	_attach_collider(stall, Vector3(0, 0.75, -1.20), Vector3(1.78, 1.50, 0.99), true)
	for board: int in 14:
		_box(room, Vector3(-2.6 + board * 0.4, 0.008, 0), Vector3(0.385, 0.018, 6.4), _oak)
	_box(stall, Vector3(0, 0.54, 0), Vector3(4.0, 1.08, 0.92), _oak, true)
	_box(stall, Vector3(0, 1.12, 0), Vector3(4.14, 0.14, 1.06), _trim)
	_box(stall, Vector3(0, 0.65, 0.47), Vector3(2.4, 0.57, 0.06), felt)
	for side: int in [-1, 1]:
		_box(stall, Vector3(side * 2.19, 1.72, -0.07), Vector3(0.23, 3.44, 0.32), _oak, true)
		_brazier(stall, Vector3(side * 2.75, 0, -0.85))
		_crate(stall, Vector3(side * 2.72, 0, -1.86), 0.88)
		for y: float in [1.01, 1.65, 2.17]:
			_box(stall, Vector3(side * 1.69, y, -1.83), Vector3(0.98, 0.12, 0.45), _oak)
	for x: float in [-2.13, -1.21, 1.21, 2.13]:
		_box(stall, Vector3(x, 1.25, -1.99), Vector3(0.12, 2.50, 0.32), _oak)
	_box(stall, Vector3(0, 3.40, -0.08), Vector3(4.87, 0.30, 0.45), _oak)
	_box(stall, Vector3(0, 3.13, 0.17), Vector3(2.96, 0.43, 0.17), _iron)
	var nameplate := Label3D.new()
	nameplate.text = "ЛАВКА УГОЛЬЩИКА"
	nameplate.font_size = 48
	nameplate.pixel_size = 0.0058
	nameplate.modulate = Color("#f3ca88")
	nameplate.position = Vector3(0, 3.13, 0.27)
	stall.add_child(nameplate)
	for i: int in 4:
		var x: float = -2.02 + i * 0.22
		_box(stall, Vector3(x, 1.77, -1.72), Vector3(0.17, 0.12, 0.14), brass)
		_box(stall, Vector3(x + 3.39, 1.82, -1.77), Vector3(0.22, 0.23, 0.20), _cloth)
		_box(stall, Vector3(x + 2.36, 1.95, -1.77), Vector3(0.105, 0.10, 0.10), brass)
	var steel: StandardMaterial3D = _material(Color("#9c9192"), 0.66)
	for x: float in [-1.57, 0.27, 1.48]:
		var blade: MeshInstance3D = _box(stall, Vector3(x, 1.205, 0.05), Vector3(0.82, 0.038, 0.092), steel)
		blade.rotation.y = PI * 0.14
		_box(stall, Vector3(x + 0.35, 1.223, -0.12), Vector3(0.078, 0.057, 0.24), brass)
	_light(stall, Vector3(0, 2.63, 1.24), Color("#eec58a"), 4.25, 10.2)
	shop_marker = Marker3D.new()
	shop_marker.position = Vector3(0, 0.06, 1.42)
	stall.add_child(shop_marker)


func _away_from_side_door(room: int, side: int, z: float) -> bool:
	return _clear_of_openings(_wall_apertures(room, Vector2i(side, 0)), z, 4.0)


func _shuffle_furnishings(room: Node3D, id: int, theme: int) -> void:
	# Leave the axial routes and the spawn markers clear. Place each large prop
	# before navigation is built so its footprint matches the collision body.
	var placed: int = 0
	for attempt: int in 18:
		if placed >= 2:
			break
		var side: float = -1.0 if (placed + theme) % 2 == 0 else 1.0
		var at := Vector3(side * _rng.randf_range(4.7, 6.35), 0.0, _rng.randf_range(-4.1, 4.1))
		var p := Vector2(room.position.x + at.x, room.position.z + at.z)
		var footprint := Rect2(p - Vector2.ONE * 1.02, Vector2.ONE * 2.04)
		var clear: bool = true
		for link: Passage in passages:
			var door: Vector2i
			var approach: Vector2i
			if link.rooms.x == id:
				door = link.source
				approach = -link.direction
			elif link.rooms.y == id:
				door = link.destination
				approach = link.direction
			else:
				continue
			var size := Vector2(5.4, 5.4) + Vector2(absi(approach.x), absi(approach.y)) * 4.0
			var mouth := Rect2(Vector2(door + approach * 4) - size * 0.5, size)
			if footprint.intersects(mouth):
				clear = false
				break
		for obstruction: Rect2 in _blocked:
			if footprint.intersects(obstruction):
				clear = false
				break
		if not clear:
			continue
		if theme in [0, 4, 5] and _rng.randf() < 0.62:
			_crate(room, at, _rng.randf_range(0.68, 0.96))
		else:
			var width: float = _rng.randf_range(0.73, 1.0)
			_box(room, at + Vector3.UP * 0.32, Vector3(width, 0.64, 0.76), _stone, true)
			_box(room, at + Vector3.UP * 0.68, Vector3(width + 0.12, 0.13, 0.9), _trim)
			_box(room, at + Vector3(0, 0.76, -0.12), Vector3(width * 0.48, 0.04, 0.44), _iron)
		placed += 1


func _set_dressing_colliders(room: Node3D, index: int) -> void:
	if index == 0:
		for side: int in [-1, 1]:
			_attach_collider(room, Vector3(side * 8.1, 0.46, 7.45), Vector3(0.86, 0.92, 0.86), true)
			_attach_collider(room, Vector3(side * 8.54, 0.375, 6.54), Vector3(0.72, 0.75, 0.72), true)
	elif index == 6:
		_attach_collider(room, Vector3(0, 2.23, -10.56), Vector3(1.81, 3.16, 1.32), true)


func _link_rooms(edge: Vector2i) -> void:
	var a: Vector2i = centers[edge.x]
	var b: Vector2i = centers[edge.y]
	var is_shrine: bool = edge.y == SHRINE
	var is_treasury: bool = edge.y in TREASURY_ROOMS
	var axis: Vector2i = (b - a).sign()
	var tangent := Vector2i(absi(axis.y), absi(axis.x))
	var from_along: int = _project(a, axis) + _axis_extent(edge.x, axis)
	var to_along: int = _project(b, axis) - _axis_extent(edge.y, axis)
	var turn: int = floori((from_along + to_along) * 0.5)
	var cross_a: int = _project(a, tangent) + _door_offset()
	var cross_b: int = _project(b, tangent) + _door_offset()
	var half: int = HALL_WIDTH >> 1
	var link := Passage.new()
	link.rooms = edge
	link.direction = axis
	link.source = axis * from_along + tangent * cross_a
	link.destination = axis * to_along + tangent * cross_b
	link.waypoints = PackedVector3Array([
		_at(link.source - axis * 2), _at(axis * turn + tangent * cross_a),
		_at(axis * turn + tangent * cross_b), _at(link.destination + axis * 2)
	])
	passages.append(link)
	_stone = _masonry(Color("#56525c"), Vector2(1.55, 0.49))
	_orthogonal_floor(axis, tangent, from_along, turn - half, cross_a - half, cross_a + half)
	_orthogonal_floor(axis, tangent, turn - half, turn + half, mini(cross_a, cross_b) - half, maxi(cross_a, cross_b) + half)
	_orthogonal_floor(axis, tangent, turn + half, to_along, cross_b - half, cross_b + half)
	var angle: float = atan2(-axis.x, -axis.y)
	for gate_index: int in 2:
		var point: Vector2i = link.source if gate_index == 0 else link.destination
		var forward: float = 0.78 if gate_index == 0 else -0.78
		var entry := Node3D.new()
		entry.name = "Gatehouse"
		add_child(entry)
		entry.position = Vector3(point.x + axis.x * forward, 0, point.y + axis.y * forward)
		entry.rotation.y = angle
		_gatehouse(entry, Vector3.ZERO)
		link.gates.append(_gate(entry))
		var gate_tint := Color("#91d8b8") if is_shrine else Color("#e6a76c")
		if edge == Vector2i(0, CROSS_FIRE_WING):
			gate_tint = Color("#99c6e8")
		if gate_index == 0 and edge.x == 0 and not wing_warning(edge.y).is_empty():
			var banner := Label3D.new()
			banner.text = wing_warning(edge.y).to_upper()
			banner.font_size = 38
			banner.pixel_size = 0.008
			banner.modulate = gate_tint
			banner.position = Vector3(0, 5.3, 0.70)
			entry.add_child(banner)
		if edge.y == SHOP:
			gate_tint = Color("#efc465")
		if is_treasury:
			gate_tint = Color("#c6a9ee")
		_light(entry, Vector3(0, 3.60, -1.6 if gate_index == 0 else 1.6), gate_tint, 2.25, 7.6)
	_corridor_lantern(axis, tangent, from_along, turn - half, cross_a, angle, is_shrine)
	_corridor_lantern(axis, tangent, turn + half, to_along, cross_b, angle, is_shrine)


func _corridor_lantern(axis: Vector2i, tangent: Vector2i, start: int, end: int,
		cross: int, angle: float, sacred: bool) -> void:
	if end - start < 3:
		return
	var mid: Vector2 = Vector2(axis) * ((start + end) * 0.5) + Vector2(tangent * cross)
	var beam := Node3D.new()
	beam.name = "CorridorLantern"
	beam.position = Vector3(mid.x, 0, mid.y)
	beam.rotation.y = angle
	add_child(beam, true)
	var span: float = HALL_WIDTH + CORRIDOR_WALL_THICKNESS
	_box(beam, Vector3(0, CORRIDOR_WALL_HEIGHT + 0.10, 0), Vector3(span, 0.28, 0.42), _oak, true, false)
	for side: int in [-1, 1]:
		_box(beam, Vector3(side * HALL_WIDTH * 0.5, CORRIDOR_WALL_HEIGHT - 0.09, 0),
			Vector3(0.56, 0.32, 0.56), _stone)
	if _prop_meshes.has(&"HangingLantern"):
		_imported(beam, &"HangingLantern", Vector3(0, CORRIDOR_WALL_HEIGHT - 0.045, 0))
	var tint := Color("#75cdc0") if sacred else Color("#f2a45c")
	_light(beam, Vector3(0, 2.92, 0), tint, 1.85, 8.2)


func _axis_extent(room: int, axis: Vector2i) -> int:
	return rooms[room].size.x >> 1 if axis.x != 0 else rooms[room].size.y >> 1


static func wing_warning(room: int) -> String:
	match room:
		GUARD_WING: return "Дозор"
		CROSS_FIRE_WING: return "Лучник"
		_: return ""


func _door_offset() -> int:
	var distance: int = _rng.randi_range(2, 3)
	return distance if _rng.randi_range(0, 1) == 0 else -distance


static func _project(point: Vector2i, axis: Vector2i) -> int:
	return point.x * axis.x + point.y * axis.y


static func _at(point: Vector2i) -> Vector3:
	return Vector3(point.x, 0.04, point.y)


func _orthogonal_floor(axis: Vector2i, tangent: Vector2i, from_along: int, to_along: int,
		from_cross: int, to_cross: int) -> void:
	var a: Vector2i = axis * from_along + tangent * from_cross
	var b: Vector2i = axis * to_along + tangent * to_cross
	var minimum := Vector2i(mini(a.x, b.x), mini(a.y, b.y))
	var span := Vector2i(absi(a.x - b.x), absi(a.y - b.y))
	if span.x > 0 and span.y > 0:
		_corridor_floor(Rect2i(minimum, span))


func _gatehouse(parent: Node3D, at: Vector3) -> void:
	# Stone jambs continue all the way to the chamber that hides the raised grate.
	for side: int in [-1, 1]:
		var jamb := at + Vector3(side * (HALL_WIDTH * 0.5 + 0.36), 0, 0)
		_box(parent, jamb + Vector3.UP * 2.21, Vector3(0.72, 4.42, 1.28), _stone, true, false)
		_box(parent, jamb + Vector3.UP * 0.20, Vector3(0.82, 0.40, 1.39), _trim)
		_box(parent, at + Vector3(side * 3.13, 3.76, 0), Vector3(0.58, 0.38, 1.37), _trim)
	_box(parent, at + Vector3.UP * 4.18, Vector3(7.43, 0.43, 1.28), _stone)
	_box(parent, at + Vector3.UP * 6.26, Vector3(6.78, 3.80, 1.28), _stone)
	_box(parent, at + Vector3.UP * 8.19, Vector3(6.98, 0.28, 1.49), _trim)
	for offset: float in [-2.7, 0.0, 2.7]:
		_box(parent, at + Vector3(offset, 8.61, 0), Vector3(1.15, 0.62, 1.13), _stone)
	for side: int in [-1, 1]:
		for offset: float in [-1.22, 1.22]:
			_box(parent, at + Vector3(offset, 6.54, side * 0.66), Vector3(0.27, 1.02, 0.055), _iron)
			_box(parent, at + Vector3(offset, 5.99, side * 0.73), Vector3(0.54, 0.11, 0.19), _trim)


func _gate(parent: Node3D) -> StaticBody3D:
	var gate := StaticBody3D.new()
	parent.add_child(gate)
	var shape := BoxShape3D.new()
	shape.size = Vector3(HALL_WIDTH, 3.8, 0.30)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position.y = 1.9
	gate.add_child(collision)
	if _grate_mesh == null:
		var grate := SurfaceTool.new()
		grate.begin(Mesh.PRIMITIVE_TRIANGLES)
		var bar := BoxMesh.new()
		bar.size = Vector3(0.068, 3.60, 0.074)
		for x: int in range(-13, 14):
			grate.append_from(bar, 0, Transform3D(Basis.IDENTITY, Vector3(x * 0.207, 1.84, 0)))
		var brace := BoxMesh.new()
		brace.size = Vector3(HALL_WIDTH, 0.12, 0.17)
		for y: float in [0.35, 1.34, 2.37, 3.55]:
			grate.append_from(brace, 0, Transform3D(Basis.IDENTITY, Vector3(0, y, 0)))
		_grate_mesh = grate.commit()
	_mesh(gate, Vector3.ZERO, _grate_mesh, _iron)
	return gate


func _corridor_floor(rect: Rect2i) -> void:
	_floors.append(rect)
	var center := Vector2(rect.position) + Vector2(rect.size) * 0.5
	_box(self, Vector3(center.x, -0.25, center.y), Vector3(rect.size.x, 0.50, rect.size.y), _stone, true)
	for x: int in range(rect.position.x, rect.end.x):
		for z: int in range(rect.position.y, rect.end.y):
			_corridor_cells[Vector2i(x, z)] = true


func _build_corridor_walls() -> void:
	_stone = _masonry(Color("#56525c"), Vector2(1.55, 0.49))
	var runs: Dictionary[Vector2i, Array] = {}
	for cell: Vector2i in _corridor_cells:
		for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var neighbor: Vector2i = cell + side
			if _corridor_cells.has(neighbor) or _inside_room_cell(neighbor):
				continue
			var x_edge: bool = side.x != 0
			var axis: int = cell.x + maxi(0, side.x) if x_edge else cell.y + maxi(0, side.y)
			var key := Vector2i(0 if x_edge else 1, axis)
			if not runs.has(key):
				runs[key] = []
			runs[key].append(cell.y if x_edge else cell.x)
	for key: Vector2i in runs:
		var cells: Array = runs[key]
		cells.sort()
		var start: int = cells[0]
		var finish: int = start
		for i: int in range(1, cells.size()):
			var next: int = cells[i]
			if next > finish + 1:
				_corridor_wall(key, start, finish + 1)
				start = next
			finish = next
		_corridor_wall(key, start, finish + 1)


func _inside_room_cell(cell: Vector2i) -> bool:
	for room: Rect2i in rooms:
		if room.has_point(cell):
			return true
	return false


func _corridor_wall(axis: Vector2i, start: int, end: int) -> void:
	var length: float = end - start
	var mid: float = (start + end) * 0.5
	if axis.x == 0:
		_wall(self, Vector3(axis.y, 0, mid), Vector3(CORRIDOR_WALL_THICKNESS, CORRIDOR_WALL_HEIGHT, length))
	else:
		_wall(self, Vector3(mid, 0, axis.y), Vector3(length, CORRIDOR_WALL_HEIGHT, CORRIDOR_WALL_THICKNESS))


func _add_spawns(index: int, room: Rect2i, root: Node3D) -> void:
	var center := Vector2(room.get_center())
	var reach_x: float = minf(room.size.x * 0.27, 6.5)
	var reach_z: float = minf(room.size.y * 0.29, 7.0)
	for z: float in [-reach_z, -0.25, reach_z]:
		for x: float in [-reach_x, -3.0, 0.0, 3.0, reach_x]:
			var p := center + Vector2(x, z)
			if not _walkable(p):
				continue
			var marker := Marker3D.new()
			marker.set_meta(&"room", index)
			marker.position = Vector3(p.x, 0.04, p.y)
			root.add_child(marker)


func _make_navigation() -> NavigationMesh:
	var nav := NavigationMesh.new()
	var vertices := PackedVector3Array()
	var ids: Dictionary[Vector2i, int] = {}
	var polygons: Array[PackedInt32Array] = []
	for rect: Rect2i in _floors:
		for z: int in range(rect.position.y, rect.end.y):
			for x: int in range(rect.position.x, rect.end.x):
				if not _walkable(Vector2(x + 0.5, z + 0.5)):
					continue
				var polygon := PackedInt32Array()
				for corner: Vector2i in [Vector2i(x, z), Vector2i(x + 1, z), Vector2i(x + 1, z + 1), Vector2i(x, z + 1)]:
					if not ids.has(corner):
						ids[corner] = vertices.size()
						vertices.append(Vector3(corner.x, 0.025, corner.y))
					polygon.append(ids[corner])
				polygons.append(polygon)
	nav.vertices = vertices
	for polygon: PackedInt32Array in polygons:
		nav.add_polygon(polygon)
	return nav


func _walkable(point: Vector2) -> bool:
	for obstacle: Rect2 in _blocked:
		if obstacle.has_point(point):
			return false
	return true


func _wall(parent: Node3D, at: Vector3, size: Vector3) -> void:
	_box(parent, at + Vector3.UP * size.y * 0.5, size, _stone, true)
	_box(parent, at + Vector3.UP * (size.y - 0.15), Vector3(size.x + 0.19, 0.21, size.z + 0.19), _trim)
	_box(parent, at + Vector3.UP * 0.18, Vector3(size.x + 0.13, 0.36, size.z + 0.13), _trim)


func _pier(parent: Node3D, at: Vector3, height: float, width: float) -> void:
	_box(parent, at + Vector3.UP * (height * 0.5), Vector3(width, height, width), _stone, true)
	_box(parent, at + Vector3.UP * 0.17, Vector3(width * 1.20, 0.34, width * 1.20), _trim)
	_box(parent, at + Vector3.UP * (height - 0.17), Vector3(width * 1.18, 0.30, width * 1.18), _trim)


func _arch(parent: Node3D, at: Vector3, radius: float, spring: float) -> void:
	for s: int in [-1, 1]:
		_pier(parent, at + Vector3.RIGHT * s * radius, spring, 0.54)
	for i: int in 13:
		var angle: float = float(i) * PI / 12.0
		var p := Vector3(cos(angle) * radius, spring + sin(angle) * radius * 0.44, 0.0)
		var segment: MeshInstance3D = _box(parent, at + p, Vector3(radius * 0.27 + 0.18, 0.40, 0.82), _trim)
		segment.rotation.z = atan2(0.44 * cos(angle), -sin(angle))


func _crate(parent: Node3D, at: Vector3, size: float) -> void:
	if _prop_meshes.has(&"GothicCrate"):
		var cr: MeshInstance3D = _imported(parent, &"GothicCrate", at)
		cr.scale = Vector3.ONE * size
		_attach_collider(parent, at + Vector3.UP * size * 0.5, Vector3.ONE * size, true)
		return
	_box(parent, at + Vector3.UP * size * 0.5, Vector3.ONE * size, _oak, true)


func _brazier(parent: Node3D, at: Vector3) -> void:
	if _prop_meshes.has(&"GothicBrazier"):
		_imported(parent, &"GothicBrazier", at)
		_attach_collider(parent, at + Vector3.UP * 0.55, Vector3(0.86, 1.1, 0.86), true)
		_light(parent, at + Vector3.UP * 1.48, Color("#ff8f44"), 2.75, 7.8)
		return
	_box(parent, at + Vector3.UP * 0.44, Vector3(0.72, 0.88, 0.72), _stone, true)
	_light(parent, at + Vector3.UP * 1.38, Color("#ff9454"), 2.25, 6.5)


func _inlay(parent: Node3D, at: Vector3, radius: float, thickness: float) -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = radius - thickness
	ring.outer_radius = radius
	ring.rings = 44
	ring.ring_segments = 8
	_mesh(parent, at + Vector3.UP * 0.025, ring, _trim).scale.y = 0.23


func _box(parent: Node3D, at: Vector3, size: Vector3, material: Material,
		solid: bool = false, obstructs: bool = true) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var visible_box: MeshInstance3D = _mesh(parent, at, mesh, material)
	if solid:
		_attach_collider(parent, at, size, obstructs)
	return visible_box


func _attach_collider(parent: Node3D, at: Vector3, size: Vector3, obstructs: bool) -> void:
	var body := StaticBody3D.new()
	parent.add_child(body)
	body.position = at
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	if obstructs and at.y + size.y * 0.5 > 0.20:
		_block_path(parent, at, size)


func _imported(parent: Node3D, piece: StringName, at: Vector3) -> MeshInstance3D:
	return _mesh(parent, at, _prop_meshes[piece], null)


func _block_path(parent: Node3D, at: Vector3, size: Vector3) -> void:
	var world: Vector3 = to_local(parent.to_global(at))
	var rotation_in_layout: Basis = global_basis.inverse() * parent.global_basis
	var along_x: Vector3 = rotation_in_layout.x.abs() * size.x
	var along_z: Vector3 = rotation_in_layout.z.abs() * size.z
	var half_size := Vector2(along_x.x + along_z.x, along_x.z + along_z.z) * 0.5
	_blocked.append(Rect2(Vector2(world.x, world.z) - half_size, half_size * 2.0).grow(0.97))


static func _mesh(parent: Node3D, at: Vector3, mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	parent.add_child(node)
	node.position = at
	return node


static func _light(parent: Node3D, at: Vector3, tone: Color, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = tone
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.4
	parent.add_child(lamp)
	lamp.position = at


static func _masonry(tone: Color, tiles: Vector2, dampness: float = 0.32) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = MASONRY
	material.set_shader_parameter("stone", tone)
	material.set_shader_parameter("tile_size", tiles)
	material.set_shader_parameter("dampness", dampness)
	return material


static func _material(tone: Color, metal: float = 0.0, rough: float = 0.83) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tone
	material.metallic = metal
	material.roughness = rough
	return material
