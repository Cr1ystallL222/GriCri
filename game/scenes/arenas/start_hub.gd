extends Node3D

const Profile := preload("res://scenes/ui/expedition_profile.gd")
const Inventory := preload("res://scenes/ui/expedition_inventory.gd")
const PLAYER := preload("res://scenes/player/player.tscn")
const SCONCE := preload("res://scenes/arenas/crypt_wall_sconce.tscn")
const MASONRY := preload("res://scenes/arenas/crypt_route_masonry.gdshader")
const RELICS := preload("res://assets/models/arenas/crypt_relics.glb")
const SHOP_POINT := Vector3(-5.55, 0.1, -0.75)

@onready var _geometry: Node3D = $Geometry
var _player: PlayerController
var _inventory: Inventory
var _leaving: bool


func _ready() -> void:
	GameManager.start_new_run()
	GameManager.current_state = GameManager.RunState.MENU
	_build_shelter()
	($HUD.get_node("%Wave") as Label).hide()
	_player = PLAYER.instantiate() as PlayerController
	_player.position = Vector3(0, 0.06, 5.2)
	Profile.prepare_player(_player)
	add_child(_player)
	_inventory = Inventory.new()
	add_child(_inventory)
	_inventory.setup(_player, true)


func _physics_process(_delta: float) -> void:
	if _leaving:
		return
	var position_in_hub: Vector3 = _player.position
	if position_in_hub.z < -10.6 and absf(position_in_hub.x) < 1.65:
		_depart()
		return
	var shop: bool = position_in_hub.distance_squared_to(SHOP_POINT) < 2.45 * 2.45
	if shop:
		_inventory.set_prompt("E  ·  Открыть лавку")
		if Input.is_action_just_pressed(&"interact"):
			_inventory.open_panel(true)
	elif position_in_hub.z < -5.2 and absf(position_in_hub.x) < 2.9:
		_inventory.set_prompt("Пройдите под аркой, чтобы начать вылазку")
	else:
		_inventory.set_prompt("")


func _depart() -> void:
	_leaving = true
	if get_tree().change_scene_to_file(Profile.LOADING) != OK:
		_leaving = false
		_inventory.announce("Путь в крипту недоступен.")


func _build_shelter() -> void:
	var stone: ShaderMaterial = _masonry(Color("#58515e"), Vector2(1.48, 0.55))
	var floor: ShaderMaterial = _masonry(Color("#4b474c"), Vector2(1.08, 1.11))
	var trim: ShaderMaterial = _masonry(Color("#827062"), Vector2(1.66, 0.78))
	var oak: StandardMaterial3D = _material(Color("#4a2d24"), 0.0)
	var iron: StandardMaterial3D = _material(Color("#534d49"), 0.56)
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
	_box(Vector3(0, 3.97, -12.02), Vector3(4.6, 0.4, 4.0), stone, true)
	for i: int in 8:
		_box(Vector3(0, -0.15 - i * 0.23, -12.37 - i * 0.47), Vector3(4.15, 0.28, 0.49), floor, false)
	_box(Vector3(0, 1.4, -16.20), Vector3(4.65, 6.0, 0.45), _material(Color("#14121d"), 0.0), true)
	for x: float in [-2.2, 2.2]:
		_box(Vector3(x, 1.3, -15.1), Vector3(0.7, 5.3, 3.17), stone, true)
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
	_sign("ВХОД В КРИПТУ", Vector3(0, 4.93, -8.67), Color("#edc68d"), 0.008)

	_box(Vector3(-6.9, 0.59, -1.15), Vector3(1.03, 1.18, 3.85), iron, true)
	_box(Vector3(-6.9, 1.21, -1.15), Vector3(1.25, 0.15, 4.05), oak, false)
	_box(Vector3(-8.1, 1.76, -1.15), Vector3(0.55, 2.0, 4.1), oak, true)
	for height: float in [1.32, 1.96, 2.6]:
		_box(Vector3(-7.93, height, -1.15), Vector3(0.81, 0.1, 4.28), trim, false)
	for i: int in 4:
		var spike: MeshInstance3D = _box(Vector3(-6.92, 1.34, -2.35 + i * 0.58),
			Vector3(0.89, 0.062, 0.11), copper if i % 2 == 0 else iron, false)
		spike.rotation.y = 0.28 + i * 0.14
		_box(Vector3(-7.99, 1.52, -2.6 + i * 0.95), Vector3(0.29, 0.35, 0.32), iron, false)
	var steel: StandardMaterial3D = _material(Color("#94908c"), 0.64)
	for i: int in 3:
		var z: float = -2.42 + i * 0.77
		var rack_height: float = 1.85 + i * 0.075
		_box(Vector3(-7.65, rack_height, z), Vector3(0.07, 0.78, 0.10), steel, false)
		_box(Vector3(-7.65, rack_height - 0.35, z), Vector3(0.12, 0.10, 0.38), copper, false)
		_box(Vector3(-7.65, rack_height - 0.50, z), Vector3(0.09, 0.23, 0.10), oak, false)
	_sign("ЛАВКА УГОЛЬЩИКА", Vector3(-6.83, 2.92, -0.96), Color("#ffd299"), 0.006, true)
	_light(Vector3(-6.2, 2.45, -1.22), Color("#ffb87c"), 3.25, 8.9)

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
			"CrownedStatue":
				detail.position = Vector3(6.5, 0, 2.6)
			_:
				detail.position = Vector3(0, 0.034, 3.5)
	relics.free()
	for i: int in 3:
		_box(Vector3(7.2, 0.46, 1.2 + i * 1.15), Vector3(1.2, 0.92, 0.96), oak, true)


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
