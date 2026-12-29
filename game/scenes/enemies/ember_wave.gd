class_name EmberWave
extends Area3D

## Огненная ударная волна Короля Тлеющих Углей: стелется по земле навстречу игроку,
## не давая бесконечно кайтить босса назад. Можно перепрыгнуть, проскочить дэшем или заблокировать.

const WORLD_MASK: int = 1
const PLAYER_HURTBOX_MASK: int = 1 << 4

var owner_actor: Node3D
var direction: Vector3 = Vector3.FORWARD
var speed: float = 14.5
var damage_amount: float = 18.0
var lifetime: float = 2.0

var _age: float = 0.0
var _hit_done: bool = false
var _crest: MeshInstance3D
var _core: MeshInstance3D
var _light: OmniLight3D


func _ready() -> void:
	collision_layer = 0
	collision_mask = PLAYER_HURTBOX_MASK
	monitoring = true
	monitorable = false
	area_entered.connect(_on_area_entered)

	var col: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(1.15, 0.92, 0.72)
	col.shape = box
	col.position = Vector3(0.0, 0.46, 0.0)
	add_child(col)

	_build_visuals()
	if not direction.is_zero_approx():
		look_at(global_position + direction.normalized(), Vector3.UP)


func _build_visuals() -> void:
	var outer_mat: StandardMaterial3D = StandardMaterial3D.new()
	outer_mat.albedo_color = Color(1.0, 0.34, 0.05, 0.92)
	outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	outer_mat.emission_enabled = true
	outer_mat.emission = Color(1.0, 0.28, 0.03)
	outer_mat.emission_energy_multiplier = 3.2
	outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var core_mat: StandardMaterial3D = StandardMaterial3D.new()
	core_mat.albedo_color = Color(1.0, 0.85, 0.36, 1.0)
	core_mat.emission_enabled = true
	core_mat.emission = Color(1.0, 0.72, 0.22)
	core_mat.emission_energy_multiplier = 4.5
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Скошенный огненный гребень (как раскалённый серп пламени, ползущий по камням)
	_crest = MeshInstance3D.new()
	var prism: PrismMesh = PrismMesh.new()
	prism.size = Vector3(1.18, 0.88, 0.42)
	_crest.mesh = prism
	_crest.material_override = outer_mat
	_crest.position = Vector3(0.0, 0.42, 0.0)
	_crest.rotation_degrees = Vector3(-16.0, 0.0, 0.0)
	add_child(_crest)

	_core = MeshInstance3D.new()
	var inner_prism: PrismMesh = PrismMesh.new()
	inner_prism.size = Vector3(0.76, 0.54, 0.24)
	_core.mesh = inner_prism
	_core.material_override = core_mat
	_core.position = Vector3(0.0, 0.30, -0.06)
	_core.rotation_degrees = Vector3(-16.0, 0.0, 0.0)
	add_child(_core)

	# Шлейф горящих угольков
	var sparks: CPUParticles3D = CPUParticles3D.new()
	var sp_mesh: BoxMesh = BoxMesh.new()
	sp_mesh.size = Vector3(0.08, 0.08, 0.08)
	sp_mesh.material = core_mat
	sparks.mesh = sp_mesh
	sparks.amount = 22
	sparks.lifetime = 0.42
	sparks.direction = Vector3(0.0, 0.8, 1.0)
	sparks.spread = 36.0
	sparks.initial_velocity_min = 1.6
	sparks.initial_velocity_max = 4.2
	sparks.gravity = Vector3(0.0, -5.0, 0.0)
	sparks.position = Vector3(0.0, 0.25, 0.0)
	add_child(sparks)

	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.42, 0.10)
	_light.light_energy = 3.2
	_light.omni_range = 5.5
	_light.position = Vector3(0.0, 0.55, 0.0)
	add_child(_light)


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= lifetime:
		queue_free()
		return

	var step: Vector3 = direction.normalized() * speed * delta
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 0.45,
		global_position + Vector3.UP * 0.45 + step * 1.4,
		WORLD_MASK
	)
	if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		queue_free()
		return

	global_position += step

	# Живая пульсация высоты и затухание в конце полёта
	var fade: float = 1.0 - smoothstep(lifetime - 0.35, lifetime, _age)
	var pulse: float = 1.0 + 0.14 * sin(_age * 26.0)
	_crest.scale = Vector3(1.0 + _age * 0.32, pulse * fade, 1.0)
	_core.scale = Vector3(1.0 + _age * 0.25, pulse * fade, 1.0)
	_light.light_energy = 3.2 * fade


func _on_area_entered(area: Area3D) -> void:
	if _hit_done:
		return
	var hurtbox: HurtboxComponent = area as HurtboxComponent
	if hurtbox == null:
		return
	if is_instance_valid(owner_actor) and hurtbox.owner_actor == owner_actor:
		return
	_hit_done = true
	var dmg: DamageData = DamageData.new()
	dmg.amount = damage_amount
	dmg.knockback_force = 6.5
	dmg.hit_point = global_position + Vector3.UP * 0.5
	dmg.hit_normal = -direction.normalized()
	dmg.is_heavy = false
	dmg.can_dismember = false
	dmg.source = owner_actor if is_instance_valid(owner_actor) else null
	hurtbox.receive_hit(dmg)
	queue_free()
