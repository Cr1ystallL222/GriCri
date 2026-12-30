class_name EmberWave
extends Area3D

## Стелющаяся по полу реалистичная огненная волна Короля Тлеющих Углей.
## Низкий профиль (высота хитбокса 0.42 м) — уверенно перепрыгивается обычным прыжком (Пробел)!

const WORLD_MASK: int = 1
const PLAYER_HURTBOX_MASK: int = 1 << 4
const FIRE_SHADER: Shader = preload("res://shaders/ember_fire_wave.gdshader")
const SCORCH_SHADER: Shader = preload("res://shaders/ground_impact_mark.gdshader")

var owner_actor: Node3D
var direction: Vector3 = Vector3.FORWARD
var speed: float = 13.8
var damage_amount: float = 18.0
var lifetime: float = 2.1

var _age: float = 0.0
var _scorch_timer: float = 0.0
var _hit_done: bool = false
var _flame_root: Node3D
var _fire_mats: Array[ShaderMaterial] = []
var _floor_glow_mat: ShaderMaterial
var _light: OmniLight3D


func _ready() -> void:
	collision_layer = 0
	collision_mask = PLAYER_HURTBOX_MASK
	monitoring = true
	monitorable = false
	area_entered.connect(_on_area_entered)

	# Низкий стелющийся хитбокс (верх на 0.42 м) — прыжок игрока поднимает ступни почти на 1.0 м!
	var col: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(1.20, 0.42, 0.78)
	col.shape = box
	col.position = Vector3(0.0, 0.21, 0.0)
	add_child(col)

	_build_visuals()
	if not direction.is_zero_approx():
		look_at(global_position + direction.normalized(), Vector3.UP)


func _build_visuals() -> void:
	_flame_root = Node3D.new()
	add_child(_flame_root)

	# 1. Раскалённое пятно тлеющих углей и трещин прямо на камне пола (органический круг без острых углов!)
	_floor_glow_mat = ShaderMaterial.new()
	_floor_glow_mat.shader = SCORCH_SHADER
	_floor_glow_mat.set_shader_parameter("mark_type", 1.0)
	_floor_glow_mat.set_shader_parameter("fade_alpha", 0.88)
	_floor_glow_mat.set_shader_parameter("heat", 1.0)
	_floor_glow_mat.set_shader_parameter("seed_val", randf() * 12.0)
	var scorch: MeshInstance3D = MeshInstance3D.new()
	var scorch_plane: PlaneMesh = PlaneMesh.new()
	scorch_plane.size = Vector2(1.55, 1.65)
	scorch.mesh = scorch_plane
	scorch.material_override = _floor_glow_mat
	scorch.position = Vector3(0.0, 0.03, 0.12)
	scorch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flame_root.add_child(scorch)

	# 2. Многослойный объёмный веер реалистичного шейдерного пламени (5 перекрещённых плоскостей!)
	var configs: Array[Dictionary] = [
		{"pos": Vector3(0.0, 0.40, 0.0),   "rot": Vector3(-14.0, 0.0, 0.0),   "size": Vector2(1.38, 0.82), "off": 0.0},
		{"pos": Vector3(-0.34, 0.33, 0.12),"rot": Vector3(-10.0, 26.0, 6.0),  "size": Vector2(0.96, 0.68), "off": 1.7},
		{"pos": Vector3(0.34, 0.33, 0.12), "rot": Vector3(-10.0, -26.0, -6.0),"size": Vector2(0.96, 0.68), "off": 3.1},
		{"pos": Vector3(0.0, 0.35, 0.24),  "rot": Vector3(-8.0, 72.0, 0.0),   "size": Vector2(1.10, 0.72), "off": 4.4},
		{"pos": Vector3(0.0, 0.35, 0.24),  "rot": Vector3(-8.0, -72.0, 0.0),  "size": Vector2(1.10, 0.72), "off": 5.9},
	]
	for cfg: Dictionary in configs:
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = FIRE_SHADER
		mat.set_shader_parameter("time_offset", float(cfg["off"]))
		mat.set_shader_parameter("fade_alpha", 1.0)
		mat.set_shader_parameter("intensity", 2.0)
		_fire_mats.append(mat)

		var mi: MeshInstance3D = MeshInstance3D.new()
		var q: QuadMesh = QuadMesh.new()
		q.size = cfg["size"] as Vector2
		mi.mesh = q
		mi.material_override = mat
		mi.position = cfg["pos"] as Vector3
		mi.rotation_degrees = cfg["rot"] as Vector3
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_flame_root.add_child(mi)

	# 3. Реалистичный тёмный пепельный дым над пламенем
	var smoke: CPUParticles3D = CPUParticles3D.new()
	var sm_mesh: SphereMesh = SphereMesh.new()
	sm_mesh.radius = 0.15
	sm_mesh.height = 0.24
	sm_mesh.radial_segments = 6
	sm_mesh.rings = 4
	var sm_mat: StandardMaterial3D = StandardMaterial3D.new()
	sm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm_mat.albedo_color = Color(0.10, 0.08, 0.08, 0.44)
	sm_mat.roughness = 1.0
	sm_mesh.material = sm_mat
	smoke.mesh = sm_mesh
	smoke.amount = 18
	smoke.lifetime = 0.62
	smoke.direction = Vector3(0.0, 1.0, 0.5)
	smoke.spread = 32.0
	smoke.initial_velocity_min = 0.8
	smoke.initial_velocity_max = 2.0
	smoke.gravity = Vector3(0.0, 1.4, 0.0)
	smoke.scale_amount_min = 0.6
	smoke.scale_amount_max = 1.65
	smoke.position = Vector3(0.0, 0.36, 0.22)
	add_child(smoke)

	# 4. Мелкие летящие искры и раскалённый пепел
	var sparks: CPUParticles3D = CPUParticles3D.new()
	var sp_mesh: BoxMesh = BoxMesh.new()
	sp_mesh.size = Vector3(0.045, 0.045, 0.085)
	var sp_mat: StandardMaterial3D = StandardMaterial3D.new()
	sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sp_mat.albedo_color = Color(1.0, 0.72, 0.24)
	sp_mat.emission_enabled = true
	sp_mat.emission = Color(1.0, 0.55, 0.12)
	sp_mat.emission_energy_multiplier = 3.2
	sp_mesh.material = sp_mat
	sparks.mesh = sp_mesh
	sparks.amount = 30
	sparks.lifetime = 0.48
	sparks.direction = Vector3(0.0, 0.9, 0.9)
	sparks.spread = 42.0
	sparks.initial_velocity_min = 2.0
	sparks.initial_velocity_max = 5.0
	sparks.gravity = Vector3(0.0, -4.5, 0.0)
	sparks.position = Vector3(0.0, 0.22, 0.05)
	add_child(sparks)

	# 5. Тёплое мерцающее освещение камней под волной
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.42, 0.12)
	_light.light_energy = 2.6
	_light.omni_range = 5.2
	_light.position = Vector3(0.0, 0.45, 0.0)
	add_child(_light)


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= lifetime:
		queue_free()
		return

	var step: Vector3 = direction.normalized() * speed * delta
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 0.35,
		global_position + Vector3.UP * 0.35 + step * 1.4,
		WORLD_MASK
	)
	if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		queue_free()
		return

	global_position += step

	# Оставляем временный тлеющий след выжженной земли на камне по пути волны!
	_scorch_timer -= delta
	if _scorch_timer <= 0.0:
		_scorch_timer = 0.16
		_leave_scorch_trail()

	var fade: float = 1.0 - smoothstep(lifetime - 0.38, lifetime, _age)
	var grow: float = 1.0 + _age * 0.24
	_flame_root.scale = Vector3(grow, clampf(0.85 + _age * 0.35, 0.85, 1.12), 1.0)
	for mat: ShaderMaterial in _fire_mats:
		mat.set_shader_parameter("fade_alpha", fade)
	if _floor_glow_mat != null:
		_floor_glow_mat.set_shader_parameter("fade_alpha", 0.88 * fade)
	if _light != null:
		_light.light_energy = (2.4 + 0.5 * sin(_age * 28.0)) * fade


func _on_area_entered(area: Area3D) -> void:
	if _hit_done:
		return
	var hurtbox: HurtboxComponent = area as HurtboxComponent
	if hurtbox == null:
		return
	if is_instance_valid(owner_actor) and hurtbox.owner_actor == owner_actor:
		return
	# Гарантированная возможность перепрыгнуть огненную волну: если ступни игрока подняты над волной — пролетает мимо!
	if hurtbox.owner_actor is Node3D:
		var feet_y: float = (hurtbox.owner_actor as Node3D).global_position.y
		if feet_y >= global_position.y + 0.44:
			return
	_hit_done = true
	var dmg: DamageData = DamageData.new()
	dmg.amount = damage_amount
	dmg.knockback_force = 6.0
	dmg.hit_point = global_position + Vector3.UP * 0.35
	dmg.hit_normal = -direction.normalized()
	dmg.is_heavy = false
	dmg.can_dismember = false
	dmg.source = owner_actor if is_instance_valid(owner_actor) else null
	hurtbox.receive_hit(dmg)
	queue_free()


func _leave_scorch_trail() -> void:
	var root: Node = get_tree().current_scene
	if root == null:
		return
	var mi: MeshInstance3D = MeshInstance3D.new()
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(1.45, 1.45)
	var smat: ShaderMaterial = ShaderMaterial.new()
	smat.shader = SCORCH_SHADER
	smat.set_shader_parameter("mark_type", 1.0)
	smat.set_shader_parameter("fade_alpha", 0.85)
	smat.set_shader_parameter("heat", 0.90)
	smat.set_shader_parameter("seed_val", randf() * 15.0)
	mi.mesh = pm
	mi.material_override = smat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.global_position = Vector3(global_position.x, global_position.y + 0.018, global_position.z)
	mi.rotation.y = randf() * TAU
	var tw: Tween = root.create_tween()
	tw.tween_method(func(h: float) -> void:
		if is_instance_valid(mi):
			smat.set_shader_parameter("heat", h)
	, 0.90, 0.0, 3.8)
	tw.tween_method(func(a: float) -> void:
		if is_instance_valid(mi):
			smat.set_shader_parameter("fade_alpha", a)
	, 0.85, 0.0, 2.5)
	tw.tween_callback(mi.queue_free)
