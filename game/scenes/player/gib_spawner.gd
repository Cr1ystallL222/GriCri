class_name GibSpawner
extends Node

## Спавнит физические low-poly куски (gibs) и PSX-брызги при расчленёнке и казнях.
## Слушает EventBus.enemy_dismembered и EventBus.enemy_killed.

@export var gib_lifetime: float = 8.0
@export var gib_impulse_min: float = 3.5
@export var gib_impulse_max: float = 7.5

var _bone_material: StandardMaterial3D
var _blood_material: StandardMaterial3D


func _ready() -> void:
	_bone_material = StandardMaterial3D.new()
	_bone_material.albedo_color = Color(0.84, 0.8, 0.7, 1.0)
	_bone_material.roughness = 0.85

	_blood_material = StandardMaterial3D.new()
	_blood_material.albedo_color = Color(0.58, 0.04, 0.05, 1.0)
	_blood_material.roughness = 0.5
	_blood_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	EventBus.enemy_dismembered.connect(_on_enemy_dismembered)
	EventBus.enemy_killed.connect(_on_enemy_killed)


func spawn_hit_sparks(position: Vector3, normal: Vector3, color: Color = Color(0.65, 0.05, 0.06), count: int = 12) -> void:
	var particles: CPUParticles3D = CPUParticles3D.new()
	var quad_mesh: BoxMesh = BoxMesh.new()
	quad_mesh.size = Vector3(0.07, 0.07, 0.07)

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	quad_mesh.material = mat

	particles.mesh = quad_mesh
	particles.amount = count
	particles.one_shot = true
	particles.explosiveness = 0.92
	particles.lifetime = 0.45
	particles.direction = normal if normal.length_squared() > 0.01 else Vector3.UP
	particles.spread = 55.0
	particles.initial_velocity_min = 3.0
	particles.initial_velocity_max = 7.5
	particles.gravity = Vector3(0.0, -14.0, 0.0)
	particles.emitting = true

	var root: Node = get_tree().current_scene
	if root == null:
		particles.queue_free()
		return
	root.add_child(particles)
	particles.global_position = position

	var timer: SceneTreeTimer = get_tree().create_timer(1.2)
	timer.timeout.connect(particles.queue_free)


func spawn_limb_gib(position: Vector3, normal: Vector3, limb_zone: StringName) -> void:
	var root: Node = get_tree().current_scene
	if root == null:
		return

	var gib: RigidBody3D = RigidBody3D.new()
	# Layer 8 = Gibs (bit 128), Mask 1 = World (bit 1)
	gib.collision_layer = 128
	gib.collision_mask = 1
	gib.mass = 1.2

	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	var col_shape: CollisionShape3D = CollisionShape3D.new()

	var box_size: Vector3 = _get_limb_size(limb_zone)
	var box_mesh: BoxMesh = BoxMesh.new()
	box_mesh.size = box_size
	mesh_instance.mesh = box_mesh
	mesh_instance.material_override = _bone_material

	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = box_size
	col_shape.shape = shape

	gib.add_child(mesh_instance)
	gib.add_child(col_shape)
	root.add_child(gib)
	gib.global_position = position

	var dir: Vector3 = (normal + Vector3(randf_range(-0.5, 0.5), randf_range(0.4, 1.0), randf_range(-0.5, 0.5))).normalized()
	var impulse: float = randf_range(gib_impulse_min, gib_impulse_max)
	gib.apply_central_impulse(dir * impulse)
	gib.apply_torque_impulse(Vector3(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0), randf_range(-4.0, 4.0)))

	var cleanup: SceneTreeTimer = get_tree().create_timer(gib_lifetime)
	cleanup.timeout.connect(func() -> void:
		if is_instance_valid(gib):
			gib.queue_free()
	)


func _get_limb_size(limb_zone: StringName) -> Vector3:
	match limb_zone:
		&"head":
			return Vector3(0.32, 0.34, 0.32)
		&"arm_l", &"arm_r":
			return Vector3(0.16, 0.52, 0.16)
		_:
			return Vector3(0.24, 0.28, 0.22)


func _on_enemy_dismembered(enemy: Node, limb_zone: StringName, hit_point: Vector3) -> void:
	if enemy != null and enemy.is_in_group(&"skeleton_bone_effects"):
		return
	spawn_limb_gib(hit_point, Vector3.UP, limb_zone)
	spawn_hit_sparks(hit_point, Vector3.UP, Color(0.68, 0.04, 0.05), 18)


func _on_enemy_killed(enemy: Node, is_execution: bool, _souls_reward: int) -> void:
	if not is_execution or (enemy != null and enemy.is_in_group(&"skeleton_bone_effects")):
		return
	var pos: Vector3 = enemy.global_position + Vector3(0.0, 1.1, 0.0) if enemy is Node3D else Vector3.ZERO
	for zone: StringName in [&"head", &"arm_l", &"arm_r"]:
		spawn_limb_gib(pos, Vector3.UP, zone)
	spawn_hit_sparks(pos, Vector3.UP, Color(0.78, 0.04, 0.06), 28)
