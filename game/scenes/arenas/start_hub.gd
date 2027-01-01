extends Node3D

const Profile := preload("res://scenes/ui/expedition_profile.gd")
const Inventory := preload("res://scenes/ui/expedition_inventory.gd")
const DeathScreen := preload("res://scenes/ui/expedition_death.gd")
const Controls := preload("res://scenes/ui/expedition_controls.gd")
const PLAYER := preload("res://scenes/player/player.tscn")
const SCONCE := preload("res://scenes/arenas/crypt_wall_sconce.tscn")
const MASONRY := preload("res://scenes/arenas/crypt_route_masonry.gdshader")
const RELICS := preload("res://assets/models/arenas/crypt_relics.glb")

const WAGON_BOARDING := Vector3(3.3, 0.0, -37.5)

@onready var _geometry: Node3D = $Geometry
var _player: PlayerController
var _inventory: Inventory
var _leaving: bool


func _ready() -> void:
	Controls.setup()
	GameManager.start_new_run()
	GameManager.current_state = GameManager.RunState.MENU
	_build_shelter()
	($HUD.get_node("%Wave") as Label).hide()
	_player = PLAYER.instantiate() as PlayerController
	_player.position = Vector3(0, 0.06, 2.5)
	Profile.prepare_player(_player)
	add_child(_player)
	var gamepad := Controls.new()
	gamepad.player = _player
	add_child(gamepad)
	_inventory = Inventory.new()
	add_child(_inventory)
	_inventory.setup(_player)
	if not GameManager.death_cause.is_empty():
		var screen := DeathScreen.new()
		add_child(screen)
		screen.present(GameManager.death_cause, GameManager.lost_souls, GameManager.lost_items)
		GameManager.death_cause = ""
		GameManager.lost_souls = 0
		GameManager.lost_items = 0


func _physics_process(_delta: float) -> void:
	if _leaving:
		return
	var at: Vector3 = _player.position
	if at.distance_squared_to(WAGON_BOARDING) < 2.45 * 2.45:
		_inventory.set_prompt("%s  ·  Отправиться в Твердыню" % Controls.hint(&"interact"))
		if Input.is_action_just_pressed(&"interact"):
			_depart()
	elif at.z < -5.2 and at.z > -17.0:
		_inventory.set_prompt("Повозка за воротами, в конце тропы")
	else:
		_inventory.set_prompt("")



func _depart() -> void:
	_leaving = true
	if get_tree().change_scene_to_file(Profile.LOADING) != OK:
		_leaving = false
		_inventory.announce("Путь в Твердыню недоступен.")


func _build_shelter() -> void:
	var stone: ShaderMaterial = _masonry(Color("#58515e"), Vector2(1.48, 0.55))
	var floor: ShaderMaterial = _masonry(Color("#4b474c"), Vector2(1.08, 1.11))
	var trim: ShaderMaterial = _masonry(Color("#827062"), Vector2(1.66, 0.78))
	var oak: StandardMaterial3D = _material(Color("#4a2d24"), 0.0)
	var copper: StandardMaterial3D = _material(Color("#b18a57"), 0.52)
	var cloth: StandardMaterial3D = _material(Color("#592e35"), 0.0)
	_box(Vector3(0, -0.3, -1.5), Vector3(18, 0.6, 25), floor, true)
	_box(Vector3(0, 2.7, 9.0), Vector3(18, 5.4, 0.65), stone, true)
	for side: int in [-1, 1]:
		_box(Vector3(side * 9.0, 2.7, -0.3), Vector3(0.7, 5.4, 19.0), stone, true)
		_box(Vector3(side * 5.43, 2.6, -9.45), Vector3(7.14, 5.2, 0.8), stone, true)
		_box(Vector3(side * 1.91, 1.5, -9.37), Vector3(0.58, 3.0, 1.12), trim, true)
		_box(Vector3(side * 2.2, 2.0, -11.9), Vector3(0.7, 4.0, 4.3), stone, true)
		for z: float in [-6.0, 1.2, 6.8]:
			_box(Vector3(side * 8.44, 2.3, z), Vector3(1.02, 4.6, 0.95), trim, true)
			var torch := SCONCE.instantiate() as Node3D
			torch.position = Vector3(side * 8.0, 2.35, z)
			torch.rotation.y = -side * PI * 0.5
			_geometry.add_child(torch)
	for i: int in 11:
		var angle: float = float(i) * PI / 10.0
		var wedge: MeshInstance3D = _box(Vector3(cos(angle) * 1.9, 2.95 + sin(angle) * 1.79, -9.39),
			Vector3(0.56, 0.67, 1.15), trim, false)
		wedge.rotation.z = angle
	_box(Vector3(0, 5.05, -9.4), Vector3(4.0, 0.55, 0.85), stone, true)
	_build_forest(oak, trim)
	for side: int in [-1, 1]:
		_box(Vector3(side * 5.65, 2.78, -8.97), Vector3(1.05, 2.65, 0.06), cloth, false)
		_box(Vector3(side * 5.65, 4.09, -8.89), Vector3(1.27, 0.083, 0.08), copper, false)
		for z: float in [-5.9, -4.65, -3.4]:
			_box(Vector3(side * 6.35, 4.96, z), Vector3(5.35, 0.22, 0.22), oak, false)
			_box(Vector3(side * 3.86, 2.56, z), Vector3(0.31, 5.12, 0.31), oak, true)
	_light(Vector3(0, 2.6, -11.15), Color("#93addf"), 3.7, 9.8)
	_box(Vector3(0, 0.014, -3.2), Vector3(2.9, 0.028, 10.8), cloth, false)
	for x: float in [-1.4, 1.4]:
		_box(Vector3(x, 0.023, -3.2), Vector3(0.085, 0.031, 10.76), copper, false)
	_sign("ЛЕСНЫЕ ВОРОТА", Vector3(0, 4.93, -8.67), Color("#edc68d"), 0.008)


	var relics := RELICS.instantiate() as Node3D
	for id: String in ["GnarledDeadTree", "HoodedGuardianStatue", "CentralMedallion"]:
		var source := relics.find_child(id, true, false) as MeshInstance3D
		if source == null:
			continue
		var detail := MeshInstance3D.new()
		detail.mesh = source.mesh
		_geometry.add_child(detail)
		match id:
			"GnarledDeadTree":
				detail.position = Vector3(6.7, 0, -4.7)
				_box(Vector3(6.7, 0.17, -4.7), Vector3(1.5, 0.34, 1.5), trim, true)
			"HoodedGuardianStatue":
				detail.position = Vector3(6.5, 0, 2.6)
			_:
				detail.position = Vector3(0, 0.034, 3.5)
	relics.free()
	for i: int in 3:
		_box(Vector3(7.2, 0.46, 1.2 + i * 1.15), Vector3(1.2, 0.92, 0.96), oak, true)



func _build_forest(oak: Material, trim: Material) -> void:
	var iron: StandardMaterial3D = _material(Color("#41454d"), 0.68)
	var root_earth: ShaderMaterial = _masonry(Color("#363d35"), Vector2(1.42, 0.86))
	var moss: StandardMaterial3D = _material(Color("#283d34"), 0.0)
	var fir: StandardMaterial3D = _material(Color("#354a42"), 0.0)
	var bark: StandardMaterial3D = _material(Color("#3a302f"), 0.0)
	var trail: StandardMaterial3D = _material(Color("#635348"), 0.0)
	trail.cull_mode = BaseMaterial3D.CULL_DISABLED
	_box(Vector3(0, -0.34, -28.0), Vector3(36, 0.66, 39), root_earth, true)
	for side: int in [-1, 1]:
		_box(Vector3(side * 18, 1.1, -28.5), Vector3(0.5, 2.2, 39), bark, true).hide()
		var leaf := Node3D.new()
		leaf.position = Vector3(side * 1.78, 0.0, -9.83)
		leaf.rotation.y = side * -1.32
		_geometry.add_child(leaf)
		for i: int in 7:
			_piece(leaf, Vector3(-side * (0.12 + i * 0.23), 1.55, 0),
				Vector3(0.215, 3.04 - 0.053 * i, 0.15), oak)
		for y: float in [0.61, 1.58, 2.45]:
			_piece(leaf, Vector3(-side * 0.81, y, 0.09), Vector3(1.64, 0.095, 0.13), iron)
		var sconce := SCONCE.instantiate() as Node3D
		sconce.position = Vector3(side * 2.0, 2.33, -10.36)
		sconce.rotation.y = PI
		_geometry.add_child(sconce)
	_box(Vector3(0, 1.1, -47.5), Vector3(36, 2.2, 0.5), bark, true).hide()

	var points: Array[Vector2] = [Vector2(0, -13.8), Vector2(-0.15, -17.5), Vector2(-1.75, -22),
		Vector2(-1.25, -27), Vector2(0.6, -32), Vector2(2.6, -36.5), Vector2(3.2, -42.1)]
	var ribbon := SurfaceTool.new()
	ribbon.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in points.size() - 1:
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		for point: Vector2 in [a + Vector2.LEFT * 1.77, a + Vector2.RIGHT * 1.77,
				b + Vector2.LEFT * 1.77, b + Vector2.LEFT * 1.77, a + Vector2.RIGHT * 1.77, b + Vector2.RIGHT * 1.77]:
			ribbon.set_normal(Vector3.UP)
			ribbon.add_vertex(Vector3(point.x, 0.009, point.y))
	var path := MeshInstance3D.new()
	path.mesh = ribbon.commit()
	path.material_override = trail
	_geometry.add_child(path)

	var rng := RandomNumberGenerator.new()
	rng.seed = 719
	for side: int in [-1, 1]:
		for i: int in 23:
			var at := Vector3(side * rng.randf_range(5.8, 17.0), 0.0, rng.randf_range(-46.6, -12.8))
			if i >= 19:
				at = Vector3(side * (0.6 + (i - 19) * 2.85), 0, -46.5 - rng.randf_range(0.0, 0.7))
			var height: float = rng.randf_range(3.7, 7.1)
			var trunk := CylinderMesh.new()
			trunk.top_radius = 0.15
			trunk.bottom_radius = 0.27
			trunk.radial_segments = 6
			trunk.height = height * 0.78
			_mesh(_geometry, trunk, at + Vector3.UP * trunk.height * 0.5, bark)
			_box(at + Vector3.UP * 0.85, Vector3(0.50, 1.7, 0.50), bark, true).hide()
			for tier: int in 3:
				var needles := CylinderMesh.new()
				needles.top_radius = 0.0
				needles.bottom_radius = height * (0.29 - tier * 0.052)
				needles.height = height * 0.50
				needles.radial_segments = 6 + tier
				_mesh(_geometry, needles, at + Vector3.UP * (height * (0.54 + tier * 0.18)), fir if tier == 1 else moss)
		for z: float in [-16, -24, -31, -42]:
			var stone: MeshInstance3D = _box(Vector3(side * 3.7, 0.13, z), Vector3(0.60, 0.28, 0.41), trim, false)
			stone.rotation.y = rng.randf_range(-0.6, 0.6)
	_light(Vector3(0, 3, -13), Color("#8ab2de"), 2.4, 10.4)
	_light(Vector3(-0.9, 6, -25), Color("#8fb4e2"), 2.3, 18)
	_build_wagon(oak, iron)


func _build_wagon(oak: Material, iron: Material) -> void:
	var wagon := Node3D.new()
	wagon.name = "CryptWagon"
	wagon.position = Vector3(WAGON_BOARDING.x, 0, -40.05)
	_geometry.add_child(wagon)
	var leather: StandardMaterial3D = _material(Color("#713e3b"), 0.0)
	var canvas: StandardMaterial3D = _material(Color("#85765b"), 0.0)
	_box(wagon.position + Vector3.UP * 0.88, Vector3(2.1, 0.39, 3.1), oak, true)
	for side: int in [-1, 1]:
		for i: int in 3:
			_piece(wagon, Vector3(side * 0.98, 1.16 + i * 0.19, 0), Vector3(0.12, 0.16, 3.05), oak)
		for z: float in [-1.21, 0.89]:
			_piece(wagon, Vector3(side * 0.99, 1.32, z), Vector3(0.16, 0.74, 0.21), iron)
			var wheel := Node3D.new()
			wheel.position = Vector3(side * 1.16, 0.63, z)
			wheel.rotation.z = PI * 0.5
			wagon.add_child(wheel)
			var rim := TorusMesh.new()
			rim.inner_radius = 0.54
			rim.outer_radius = 0.64
			rim.rings = 18
			rim.ring_segments = 8
			_mesh(wheel, rim, Vector3.ZERO, iron)
			for i: int in 4:
				var spoke: MeshInstance3D = _piece(wheel, Vector3.ZERO, Vector3(0.095, 0.12, 1.14), oak)
				spoke.rotation.y = PI * i / 4.0
			_piece(wheel, Vector3.ZERO, Vector3(0.26, 0.27, 0.26), iron)
		_piece(wagon, Vector3(side * 0.69, 0.71, -2.35), Vector3(0.13, 0.14, 2.15), oak)
	_piece(wagon, Vector3(0, 1.29, -1.02), Vector3(1.77, 0.22, 0.47), leather)
	_piece(wagon, Vector3(0, 1.29, 1.0), Vector3(1.77, 0.17, 0.48), canvas)
	for index: int in 2:
		_piece(wagon, Vector3(0, 0.26 + index * 0.22, 2.12 - index * 0.25), Vector3(1.22, 0.15, 0.37), oak)
	var sign_at := Vector3(0.18, 1.77, -33.2)
	_box(sign_at + Vector3.DOWN * 0.83, Vector3(0.16, 1.88, 0.15), oak, true)
	_box(sign_at, Vector3(2.12, 0.46, 0.12), oak, false)
	_sign("К ПОВОЗКЕ  →", sign_at + Vector3.BACK * 0.069, Color("#edc68d"), 0.0045)
	_light(wagon.position + Vector3(0, 2.54, 1.95), Color("#ffb978"), 4.75, 12.5)


static func _piece(parent: Node3D, at: Vector3, size: Vector3, surface: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh(parent, mesh, at, surface)


static func _mesh(parent: Node3D, mesh: Mesh, at: Vector3, surface: Material) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.material_override = surface
	item.position = at
	parent.add_child(item)
	return item


func _sign(caption: String, at: Vector3, color: Color, pixels: float, billboarded: bool = false) -> void:
	var sign := Label3D.new()
	sign.text = caption
	sign.font_size = 57
	sign.pixel_size = pixels
	sign.modulate = color
	sign.outline_size = 12
	sign.position = at
	if billboarded:
		sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_geometry.add_child(sign)


func _box(at: Vector3, size: Vector3, surface: Material, solid: bool) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.material_override = surface
	item.position = at
	_geometry.add_child(item)
	if solid:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		body.collision_mask = 0
		body.add_child(shape)
		item.add_child(body)
	return item


func _light(at: Vector3, color: Color, energy: float, light_range: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.omni_range = light_range
	lamp.position = at
	_geometry.add_child(lamp)


static func _masonry(tone: Color, tile: Vector2) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = MASONRY
	material.set_shader_parameter(&"stone", tone)
	material.set_shader_parameter(&"tile_size", tile)
	return material


static func _material(tone: Color, metal: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tone
	material.metallic = metal
	material.roughness = 0.77
	return material
