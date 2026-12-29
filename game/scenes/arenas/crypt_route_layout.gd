extends Node3D
## Geometry and walkable footprint are laid out in the same room coordinates.

const MASONRY := preload("res://scenes/arenas/crypt_route_masonry.gdshader")
const Art := preload("res://scenes/arenas/crypt_route_art.gd")
const WATER := preload("res://scenes/arenas/crypt_route_water.gdshader")
const SCONCE := preload("res://scenes/arenas/crypt_wall_sconce.tscn")
const BASTION := preload("res://assets/models/arenas/bastion_courtyard.glb")
const HALF_SIZES: Array[Vector2i] = [
	Vector2i(10, 9), Vector2i(11, 10), Vector2i(9, 9), Vector2i(12, 10),
	Vector2i(10, 10), Vector2i(11, 9), Vector2i(12, 12)
]
const TITLES: Array[String] = [
	"Въездной двор", "Клуатр под открытым небом", "Архив погребений",
	"Двор цистерн", "Королевская кузня", "Виадук", "Двор Пламенного престола"
]
const MAP_NAMES: Array[String] = [
	"Двор", "Клуатр", "Архив", "Цистерны", "Кузня", "Виадук", "Тронный зал"
]
const TONES: Array[Color] = [
	Color("#66616b"), Color("#646956"), Color("#655b63"), Color("#516570"),
	Color("#69554d"), Color("#5d6370"), Color("#716061")
]
const HALL_WIDTH: int = 6
const LIGHT_TONES: Array[Color] = [Color("#ffb06e"), Color("#ebc48b"), Color("#c59c96"),
	Color("#81c5dd"), Color("#ff8b50"), Color("#8ab3e4"), Color("#f0a36d")]
const DAMP: Array[float] = [0.28, 0.52, 0.46, 0.76, 0.08, 0.36, 0.16]

const ROOM_CENTERS: Array[Vector2i] = [
	Vector2i(0, 0), Vector2i(-19, -42), Vector2i(19, -42), Vector2i(0, -84),
	Vector2i(-19, -126), Vector2i(19, -126), Vector2i(0, -168),
	Vector2i(-19, -210), Vector2i(19, -210), Vector2i(0, -252)
]
const EDGES: Array[Vector2i] = [
	Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 3), Vector2i(2, 3),
	Vector2i(3, 4), Vector2i(3, 5), Vector2i(4, 6), Vector2i(5, 6),
	Vector2i(6, 7), Vector2i(6, 8), Vector2i(7, 9), Vector2i(8, 9)
]
const THRONE: int = 9

class Passage:
	var rooms: Vector2i
	var mouth_x: Vector2i
	var gates: Array[StaticBody3D] = []
	var tween: Tween
	var signpost: Label3D
	var waypoints: PackedVector3Array

var passages: Array[Passage] = []
var themes: Array[int] = []
var _corridor_cells: Dictionary[Vector2i, bool] = {}
var _route_seed: int
var rooms: Array[Rect2i] = []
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
var _bastion_meshes: Dictionary[StringName, Mesh] = {}
var _rng := RandomNumberGenerator.new()


func build(navigation: NavigationRegion3D, spawns: Node3D, run_seed: int) -> void:
	_route_seed = run_seed
	_rng.seed = run_seed
	_water.shader = WATER
	var props: Node3D = BASTION.instantiate()
	for child: MeshInstance3D in props.find_children("*", "MeshInstance3D", true, false):
		_bastion_meshes[child.name] = child.mesh
	props.free()
	_coal.emission_enabled = true
	_coal.emission = Color("#d44017")
	_coal.emission_energy_multiplier = 1.15
	for theme: int in [0, 1, 2, 3, 4, 5, 1, 2, 4, 6]:
		themes.append(theme)
	# Swap siblings independently. Their positions stay fixed and the seed
	# determines the appearance, encounters and dressing on each side.
	for sibling: Vector2i in [Vector2i(1, 2), Vector2i(4, 5), Vector2i(7, 8)]:
		if _rng.randi_range(0, 1) == 1:
			var first: int = themes[sibling.x]
			themes[sibling.x] = themes[sibling.y]
			themes[sibling.y] = first
	for i: int in ROOM_CENTERS.size():
		var extent: Vector2i = HALF_SIZES[themes[i]]
		var rect := Rect2i(ROOM_CENTERS[i] - extent, extent * 2)
		rooms.append(rect)
		_floors.append(rect)
	for edge: Vector2i in EDGES:
		_link_rooms(edge)
	for i: int in rooms.size():
		_build_room(i, rooms[i])
		_add_spawns(i, rooms[i], spawns)
	_build_corridor_walls()
	navigation.navigation_mesh = _make_navigation()


func title_for(room: int, short: bool = false) -> String:
	var name: String = MAP_NAMES[themes[room]] if short else TITLES[themes[room]]
	if room in [6, 7] and themes[room] in [1, 2]:
		return ("Южный " if room == 6 else "Нижний ") + name.to_lower()
	return name


func exits_from(room: int) -> Array[int]:
	var exits: Array[int] = []
	for i: int in passages.size():
		if passages[i].rooms.x == room:
			exits.append(i)
	return exits


func set_passage_open(index: int, opened: bool) -> void:
	var link: Passage = passages[index]
	if link.tween != null and link.tween.is_valid():
		link.tween.kill()
	link.tween = create_tween().set_parallel(true)
	for gate: StaticBody3D in link.gates:
		link.tween.tween_property(gate, "position:y", 4.25 if opened else 0.0, 0.68).set_trans(Tween.TRANS_CUBIC)
	if link.signpost != null:
		link.signpost.modulate = Color("#ffdfa1") if opened else Color("#ad9585")


func _room_wall_end(room: Node3D, id: int, side: int, width: float, z_end: float) -> void:
	var openings: Array[int] = []
	for link: Passage in passages:
		if side < 0 and link.rooms.x == id:
			openings.append(link.mouth_x.x - int(room.position.x))
		elif side > 0 and link.rooms.y == id:
			openings.append(link.mouth_x.y - int(room.position.x))
	openings.sort()
	var start: float = -width * 0.5
	for opening: int in openings:
		var cut: float = opening - HALL_WIDTH * 0.5
		_wall(room, Vector3((start + cut) * 0.5, 0, z_end), Vector3(cut - start, 5.35, 0.7))
		_arch(room, Vector3(opening, 0, z_end), HALL_WIDTH * 0.5 + 0.2, 3.55)
		start = opening + HALL_WIDTH * 0.5
	_wall(room, Vector3((start + width * 0.5) * 0.5, 0, z_end), Vector3(width * 0.5 - start, 5.35, 0.7))


func _build_room(id: int, rect: Rect2i) -> void:
	var index: int = themes[id]
	var room := Node3D.new()
	room.name = "%s%d" % [["Arrival", "Cloister", "Archive", "Cistern", "Forge", "Viaduct", "CrownCourt"][index], id]
	room.position = Vector3(ROOM_CENTERS[id].x, 0.0, ROOM_CENTERS[id].y)
	add_child(room)
	_stone = _masonry(TONES[index], Vector2(1.48, 0.55), DAMP[index])
	_floor = _masonry(TONES[index].darkened(0.18), Vector2(1.13, 1.08), DAMP[index] * 0.86)
	var width: float = rect.size.x
	var depth: float = rect.size.y
	_box(room, Vector3(0, -0.28, 0), Vector3(width + 0.18, 0.56, depth + 0.18), _floor, true)
	var wall_height: float = 6.0 if index in [2, 4] else (1.80 if index == 5 else 4.85)
	for side: int in [-1, 1]:
		var x: float = side * width * 0.5
		_wall(room, Vector3(x, 0, 0), Vector3(0.65, wall_height, depth))
		for z: int in range(-int(depth * 0.5) + 2, int(depth * 0.5), 4):
			_pier(room, Vector3(x - side * 0.36, 0, z), wall_height - 0.2, 1.15)
		if index in [2, 4]:
			_box(room, Vector3(x * 0.49, 5.34, 0), Vector3(width * 0.50, 0.33, depth - 1.0), _stone, true, false)
		else:
			for z: int in range(-int(depth * 0.5) + 1, int(depth * 0.5), 3):
				_box(room, Vector3(x, wall_height + 0.37, z), Vector3(0.90, 0.75, 1.18), _stone)
		_room_wall_end(room, id, side, width, side * depth * 0.5)
	for s: int in [-1, 1]:
		for z: float in [-depth * 0.23, depth * 0.23]:
			var light_position := Vector3(s * (width * 0.5 - 1.1), 2.45, z)
			_light(room, light_position, LIGHT_TONES[index], 2.45 if index in [4, 6] else 3.05, 10.4)
			var fixture: Node3D = SCONCE.instantiate()
			room.add_child(fixture)
			fixture.position = light_position
			fixture.rotation.y = -s * PI * 0.5
	_decorate(room, index, width, depth)
	_art.dress(room, index, _route_seed ^ (id * 1637))
	_shuffle_furnishings(room, index)
	_set_dressing_colliders(room, index)
	for i: int in 25:
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var point := Vector3(side * (width * 0.5 - _rng.randf_range(0.68, 1.4)), 0.09,
			_rng.randf_range(-depth * 0.43, depth * 0.43))
		var chip: MeshInstance3D = _box(room, point, Vector3(_rng.randf_range(0.13, 0.39), 0.18, 0.24), _stone)
		chip.rotation.y = _rng.randf_range(0, TAU)
	if index not in [2, 4]:
		_light(room, Vector3(0, 8.2, 0), Color("#9cb9ec"), 2.2, 15.0)


func _decorate(room: Node3D, index: int, width: float, depth: float) -> void:
	match index:
		0: # Cart staging and a stone compass frame a broad central approach.
			_imported(room, &"CentralMedallion", Vector3.UP * 0.007)
			_imported(room, &"GnarledDeadTree", Vector3(3.2, 0, 3.2))
			_box(room, Vector3(-6.2, 0.54, -5.2), Vector3(1.25, 1.08, 1.35), _stone, true)
			_box(room, Vector3(-6.2, 1.13, -5.2), Vector3(1.44, 0.20, 1.52), _trim)
			_imported(room, &"HoodedGuardianStatue", Vector3(3.9, 0.04, -3.0))
			for i: int in 3:
				_crate(room, Vector3(-6.3, 0.0, 1.3 + i * 1.16), 0.87)
			for side: int in [-1, 1]:
				_brazier(room, Vector3(side * 5.9, 0, -5.7))
		1: # Two roofed arcades surround the open, mossy garden.
			for side: int in [-1, 1]:
				for z: int in [-6, -2, 2, 6]:
					_pier(room, Vector3(side * 7.3, 0, z), 3.8, 0.94)
				_box(room, Vector3(side * 8.8, 3.98, 0), Vector3(3.7, 0.27, 16.0), _stone, true, false)
			var earth := _masonry(Color("#4b5437"), Vector2(0.54, 0.44))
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
					_arch(room, Vector3(side * 7.3, 0, z), 1.65, 2.25)
		2: # Low roof and stone ribs frame the burial archive's separate aisles.
			_box(room, Vector3(0, 5.57, 0), Vector3(9.8, 0.30, depth), _stone, true, false)
			for z: float in [-8.9, -3.0, 3.0, 8.9]:
				_box(room, Vector3(0, 5.31, z), Vector3(10, 0.28, 0.38), _trim)
			_light(room, Vector3(0, 4.65, 0), Color("#aaa6c1"), 1.5, 9.0)
			for z: float in [-5.8, 0.0, 5.8]:
				_arch(room, Vector3(0, 0, z), 5.0, 3.35)
			for side: int in [-1, 1]:
				for z: float in [-3.1, 3.1]:
					_box(room, Vector3(side * 5.4, 0.40, z), Vector3(1.18, 0.8, 2.35), _stone, true)
					_box(room, Vector3(side * 5.4, 0.87, z), Vector3(1.32, 0.19, 2.55), _trim, true)
					_box(room, Vector3(side * 5.4, 1.0, z), Vector3(0.68, 0.07, 1.6), _stone)
		3: # Twin cisterns and a dry central strip with side crossings.
			for side: int in [-1, 1]:
				for z: float in [-4.1, 3.9]:
					var pool := Vector3(side * 7.6, 0, z)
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
				for j: int in 3:
					_box(room, bench + Vector3(0, 1.0, -0.85 + j * 0.55), Vector3(0.76, 0.10, 0.13), _iron)
		5: # Low parapets, tall buttresses and a clear view over the ravine.
			_imported(room, &"BastionCliffBase", Vector3(0, -0.5, 0)).scale = Vector3(0.99, 1.0, 0.88)
			_imported(room, &"DistantViaducts", Vector3(-93.0 - room.position.x, 3.8, -8.0))
			_imported(room, &"DistantViaductArches", Vector3(-43.0, -2.0, -4.0))
			_imported(room, &"BastionCliffBase", Vector3(39.0, -3.9, -4.4)).scale = Vector3(0.67, 1.05, 0.81)
			for s: int in [-1, 1]:
				for z: int in [-6, -2, 2, 6]:
					_pier(room, Vector3(s * 10.0, 0, z), 2.65, 1.42)
					_box(room, Vector3(s * 10.8, -3.1, z), Vector3(1.48, 5.9, 1.35), _stone)
				for z: float in [-5.0, 5.0]:
					_brazier(room, Vector3(s * 6.1, 0, z))
			_inlay(room, Vector3.ZERO, 3.25, 0.11)
		6: # A central court with a clear boss footprint and a recessed ceremonial end.
			_inlay(room, Vector3(0, 0, -1.0), 4.9, 0.13)
			_inlay(room, Vector3(0, 0, -1.0), 4.48, 0.06)
			_box(room, Vector3(0, 0.13, -9.83), Vector3(5.4, 0.26, 3.78), _masonry(Color("#4b3944"), Vector2(0.86, 0.48), 0.08), true)
			_box(room, Vector3(0, 0.37, -10.09), Vector3(4.65, 0.22, 3.18), _stone, true)
			_box(room, Vector3(0, 0.565, -10.39), Vector3(4.0, 0.17, 2.54), _trim, true)
			_arch(room, Vector3(0, 0, -10.37), 3.86, 5.55)
			_box(room, Vector3(0.0, 3.92, -11.53), Vector3(1.72, 3.28, 0.13), _cloth)
			_light(room, Vector3(0.0, 3.2, -10.65), Color("#e96a4a"), 4.1, 8.6)
			for side: int in [-1, 1]:
				for z: float in [-6.4, 4.8]:
					_pier(room, Vector3(side * 8.05, 0, z), 5.4, 1.5)
					_brazier(room, Vector3(side * 6.2, 0, z))
				_box(room, Vector3(side * 5.1, 3.38, -11.54), Vector3(1.55, 2.7, 0.12), _cloth)
				_box(room, Vector3(side * 5.1, 4.78, -11.52), Vector3(1.82, 0.11, 0.13), _trim)


func _shuffle_furnishings(room: Node3D, theme: int) -> void:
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
			_attach_collider(room, Vector3(side * 8.1, 0.46, 4.8), Vector3(0.86, 0.92, 0.86), true)
			_attach_collider(room, Vector3(side * 8.54, 0.375, 3.89), Vector3(0.72, 0.75, 0.72), true)
	elif index == 6:
		_attach_collider(room, Vector3(0, 1.74, -10.56), Vector3(2.0, 2.4, 1.43), true)


func _link_rooms(edge: Vector2i) -> void:
	var previous: Rect2i = rooms[edge.x]
	var next: Rect2i = rooms[edge.y]
	var south: Vector2i = ROOM_CENTERS[edge.x]
	var north: Vector2i = ROOM_CENTERS[edge.y]
	var from_x: int = south.x if south.x != 0 else signi(north.x) * 5
	var to_x: int = north.x if north.x != 0 else signi(south.x) * 5
	var from_z: int = previous.position.y
	var to_z: int = next.end.y
	var mid: int = floori((from_z + to_z) * 0.5)
	var half: int = HALL_WIDTH >> 1
	var link := Passage.new()
	link.rooms = edge
	link.mouth_x = Vector2i(from_x, to_x)
	link.waypoints = PackedVector3Array([
		Vector3(from_x, 0.04, from_z + 1.4), Vector3(from_x, 0.04, mid),
		Vector3(to_x, 0.04, mid), Vector3(to_x, 0.04, to_z - 1.4)
	])
	passages.append(link)
	_stone = _masonry(Color("#56525c"), Vector2(1.55, 0.49))
	_corridor_floor(Rect2i(from_x - half, mid + half, HALL_WIDTH, from_z - mid - half))
	_corridor_floor(Rect2i(mini(from_x, to_x) - half, mid - half, absi(from_x - to_x) + HALL_WIDTH, HALL_WIDTH))
	_corridor_floor(Rect2i(to_x - half, to_z, HALL_WIDTH, mid - half - to_z))
	var long_span: float = absf(from_x - to_x) + 1.4
	_box(self, Vector3((from_x + to_x) * 0.5, 5.36, mid), Vector3(long_span, 0.48, 5.35), _stone, true, false)
	for side: int in [-1, 1]:
		_box(self, Vector3((from_x + to_x) * 0.5, 5.77, mid + side * 2.45),
			Vector3(long_span, 0.51, 0.39), _trim)
	for bend: int in [from_x, to_x]:
		_light(self, Vector3(bend, 3.68, mid), Color("#e6a76c"), 2.2, 8.6)
	for gate_at: Vector3 in [Vector3(from_x, 0, from_z - 0.78), Vector3(to_x, 0, to_z + 0.78)]:
		_gatehouse(gate_at)
		link.gates.append(_gate(gate_at))
	var signpost := Label3D.new()
	signpost.text = title_for(edge.y)
	signpost.pixel_size = 0.007
	signpost.font_size = 49
	signpost.outline_size = 11
	signpost.modulate = Color("#ad9585")
	signpost.position = Vector3(from_x, 3.89, from_z + 0.45)
	add_child(signpost)
	link.signpost = signpost


func _gatehouse(at: Vector3) -> void:
	# The grate fits into this upper gate chamber when fully raised.
	_box(self, at + Vector3.UP * 6.26, Vector3(6.78, 3.80, 1.28), _stone)
	_box(self, at + Vector3.UP * 8.19, Vector3(6.98, 0.28, 1.49), _trim)
	for offset: float in [-2.7, 0.0, 2.7]:
		_box(self, at + Vector3(offset, 8.61, 0), Vector3(1.15, 0.62, 1.13), _stone)
	for side: int in [-1, 1]:
		for offset: float in [-1.22, 1.22]:
			_box(self, at + Vector3(offset, 6.54, side * 0.66), Vector3(0.27, 1.02, 0.055), _iron)
			_box(self, at + Vector3(offset, 5.99, side * 0.73), Vector3(0.54, 0.11, 0.19), _trim)


func _gate(at: Vector3) -> StaticBody3D:
	var gate := StaticBody3D.new()
	add_child(gate)
	gate.position = at
	var shape := BoxShape3D.new()
	shape.size = Vector3(HALL_WIDTH, 3.8, 0.30)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position.y = 1.9
	gate.add_child(collision)
	for x: int in range(-13, 14):
		_box(gate, Vector3(x * 0.207, 1.84, 0), Vector3(0.068, 3.60, 0.074), _iron)
	for y: float in [0.35, 1.34, 2.37, 3.55]:
		_box(gate, Vector3(0, y, 0), Vector3(HALL_WIDTH, 0.12, 0.17), _iron)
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
		_wall(self, Vector3(axis.y, 0, mid), Vector3(0.55, 3.9, length))
	else:
		_wall(self, Vector3(mid, 0, axis.y), Vector3(length, 3.9, 0.55))


func _add_spawns(index: int, room: Rect2i, root: Node3D) -> void:
	var center := Vector2(room.get_center())
	for z: float in [-5.2, -0.25, 5.75]:
		for x: float in [-4.0, 0.0, 4.0]:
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
	_box(parent, at + Vector3.UP * size * 0.5, Vector3.ONE * size, _oak, true)
	for offset: float in [-0.31, 0.31]:
		_box(parent, at + Vector3(offset * size, size * 0.51, size * 0.5), Vector3(0.078, size, 0.045), _iron)
	_box(parent, at + Vector3(0, size * 0.5, size * 0.51), Vector3(size * 1.28, 0.075, 0.047), _trim).rotation.z = PI / 4


func _brazier(parent: Node3D, at: Vector3) -> void:
	_box(parent, at + Vector3.UP * 0.44, Vector3(0.72, 0.88, 0.72), _stone, true)
	var bowl := CylinderMesh.new()
	bowl.top_radius = 0.47
	bowl.bottom_radius = 0.23
	bowl.height = 0.29
	bowl.radial_segments = 10
	_mesh(parent, at + Vector3.UP * 1.03, bowl, _iron)
	var coals := SphereMesh.new()
	coals.radius = 0.37
	coals.height = 0.16
	_mesh(parent, at + Vector3.UP * 1.14, coals, _coal)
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
	return _mesh(parent, at, _bastion_meshes[piece], null)


func _block_path(parent: Node3D, at: Vector3, size: Vector3) -> void:
	var world: Vector3 = to_local(parent.to_global(at))
	var half_size := Vector2(size.x, size.z) * 0.5
	_blocked.append(Rect2(Vector2(world.x, world.z) - half_size, half_size * 2.0).grow(0.62))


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
