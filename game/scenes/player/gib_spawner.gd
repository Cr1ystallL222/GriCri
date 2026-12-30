class_name GibSpawner
extends Node

## Спавнит физические low-poly куски (gibs), брызги крови, декали крови на камне,
## яркие искры парирования со вспышкой света, осколки сломанного оружия и пыль ударов.

const WORLD_MASK: int = 1
const MAX_BLOOD_DECALS: int = 48

@export var gib_lifetime: float = 8.0
@export var gib_impulse_min: float = 3.5
@export var gib_impulse_max: float = 7.5

var _bone_material: StandardMaterial3D
var _blood_material: StandardMaterial3D
var _decal_material: StandardMaterial3D
var _shard_material: StandardMaterial3D
var _blood_decals: Array[Node3D] = []


func _ready() -> void:
	_bone_material = StandardMaterial3D.new()
	_bone_material.albedo_color = Color(0.84, 0.8, 0.7, 1.0)
	_bone_material.roughness = 0.85

	_blood_material = StandardMaterial3D.new()
	_blood_material.albedo_color = Color(0.58, 0.04, 0.05, 1.0)
	_blood_material.roughness = 0.45
	_blood_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_decal_material = StandardMaterial3D.new()
	_decal_material.albedo_color = Color(0.28, 0.02, 0.025, 0.88)
	_decal_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_decal_material.roughness = 0.22
	_decal_material.metallic = 0.08

	_shard_material = StandardMaterial3D.new()
	_shard_material.albedo_color = Color(0.52, 0.48, 0.46, 1.0)
	_shard_material.metallic = 0.86
	_shard_material.roughness = 0.34

	EventBus.enemy_dismembered.connect(_on_enemy_dismembered)
	EventBus.enemy_killed.connect(_on_enemy_killed)


func spawn_hit_sparks(position: Vector3, normal: Vector3, color: Color = Color(0.65, 0.05, 0.06), count: int = 12) -> void:
	var particles: CPUParticles3D = CPUParticles3D.new()
	var quad_mesh: BoxMesh = BoxMesh.new()
	quad_mesh.size = Vector3(0.065, 0.065, 0.065)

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
	particles.initial_velocity_max = 7.8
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


func spawn_parry_flash(position: Vector3) -> void:
	var root: Node = get_tree().current_scene
	if root == null:
		return

	# Яркие раскалённые искры стали + вспышка света в точке столкновения клинков!
	var sparks: CPUParticles3D = CPUParticles3D.new()
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3(0.045, 0.045, 0.14)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.94, 0.65)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.82, 0.34)
	mat.emission_energy_multiplier = 4.5
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat

	sparks.mesh = mesh
	sparks.amount = 28
	sparks.one_shot = true
	sparks.explosiveness = 0.98
	sparks.lifetime = 0.38
	sparks.direction = Vector3.UP
	sparks.spread = 88.0
	sparks.initial_velocity_min = 5.0
	sparks.initial_velocity_max = 12.0
	sparks.gravity = Vector3(0.0, -16.0, 0.0)
	sparks.emitting = true
	root.add_child(sparks)
	sparks.global_position = position

	var flash: OmniLight3D = OmniLight3D.new()
	flash.light_color = Color(1.0, 0.86, 0.45)
	flash.light_energy = 6.2
	flash.omni_range = 6.5
	root.add_child(flash)
	flash.global_position = position

	var tw: Tween = flash.create_tween()
	tw.tween_property(flash, "light_energy", 0.0, 0.18).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_callback(flash.queue_free)
	get_tree().create_timer(0.95).timeout.connect(sparks.queue_free)


func spawn_blood_decal(world_pos: Vector3, scale_mult: float = 1.0) -> void:
	var root: Node3D = get_tree().current_scene as Node3D
	if root == null or not is_inside_tree():
		return
	var space: PhysicsDirectSpaceState3D = root.get_world_3d().direct_space_state
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		world_pos + Vector3.UP * 0.45,
		world_pos + Vector3.DOWN * 3.2,
		WORLD_MASK
	)
	var hit: Dictionary = space.intersect_ray(ray)
	if hit.is_empty():
		return
	var floor_pos: Vector3 = hit["position"] as Vector3
	var normal: Vector3 = hit["normal"] as Vector3
	if normal.y < 0.65:
		return

	# Очищаем пул, если пятен стало больше лимита
	while _blood_decals.size() >= MAX_BLOOD_DECALS:
		var old: Node3D = _blood_decals.pop_front()
		if is_instance_valid(old):
			old.queue_free()

	var holder: Node3D = Node3D.new()
	holder.name = "BloodDecal"
	# Органичная многолепестковая лужица крови + мелкие капли вокруг
	var main_r: float = randf_range(0.32, 0.56) * scale_mult
	var main_cyl: CylinderMesh = CylinderMesh.new()
	main_cyl.top_radius = main_r
	main_cyl.bottom_radius = main_r * 1.04
	main_cyl.height = 0.008
	main_cyl.radial_segments = 9
	var main_mi: MeshInstance3D = MeshInstance3D.new()
	main_mi.mesh = main_cyl
	main_mi.material_override = _decal_material
	main_mi.scale = Vector3(1.0, 1.0, randf_range(0.72, 1.32))
	main_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(main_mi)

	for i: int in randi_range(2, 4):
		var drop: MeshInstance3D = MeshInstance3D.new()
		var d_cyl: CylinderMesh = CylinderMesh.new()
		var dr: float = randf_range(0.08, 0.22) * scale_mult
		d_cyl.top_radius = dr
		d_cyl.bottom_radius = dr
		d_cyl.height = 0.008
		d_cyl.radial_segments = 7
		drop.mesh = d_cyl
		drop.material_override = _decal_material
		var ang: float = randf_range(0.0, TAU)
		var dist: float = randf_range(main_r * 0.65, main_r * 1.55)
		drop.position = Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)
		drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(drop)

	root.add_child(holder)
	holder.global_position = floor_pos + Vector3(0.0, 0.014 + randf_range(0.0, 0.004), 0.0)
	holder.rotation.y = randf_range(0.0, TAU)
	_blood_decals.append(holder)


func spawn_weapon_shatter(world_pos: Vector3, forward_dir: Vector3) -> void:
	var root: Node = get_tree().current_scene
	if root == null:
		return
	spawn_parry_flash(world_pos)
	for i: int in 10:
		var shard: RigidBody3D = RigidBody3D.new()
		shard.collision_layer = 128
		shard.collision_mask = 1
		shard.mass = 0.45

		var sz: Vector3 = Vector3(randf_range(0.02, 0.045), randf_range(0.09, 0.22), randf_range(0.04, 0.09))
		var mi: MeshInstance3D = MeshInstance3D.new()
		var bm: BoxMesh = BoxMesh.new()
		bm.size = sz
		mi.mesh = bm
		mi.material_override = _shard_material

		var cs: CollisionShape3D = CollisionShape3D.new()
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = sz
		cs.shape = shape

		shard.add_child(mi)
		shard.add_child(cs)
		root.add_child(shard)
		shard.global_position = world_pos + Vector3(randf_range(-0.12, 0.12), randf_range(-0.12, 0.18), randf_range(-0.12, 0.12))

		var burst_dir: Vector3 = (forward_dir + Vector3(randf_range(-0.85, 0.85), randf_range(0.25, 0.95), randf_range(-0.85, 0.85))).normalized()
		shard.apply_central_impulse(burst_dir * randf_range(3.5, 7.2))
		shard.apply_torque_impulse(Vector3(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0), randf_range(-8.0, 8.0)))
		get_tree().create_timer(4.5).timeout.connect(func() -> void:
			if is_instance_valid(shard):
				shard.queue_free()
		)


func spawn_slam_dust(world_pos: Vector3, count: int = 24) -> void:
	var root: Node = get_tree().current_scene
	if root == null:
		return
	var dust: CPUParticles3D = CPUParticles3D.new()
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3(0.11, 0.11, 0.11)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.50, 0.45, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = mat
	dust.mesh = mesh
	dust.amount = count
	dust.one_shot = true
	dust.explosiveness = 0.94
	dust.lifetime = 0.55
	dust.direction = Vector3.UP
	dust.spread = 82.0
	dust.initial_velocity_min = 2.6
	dust.initial_velocity_max = 6.8
	dust.gravity = Vector3(0.0, -9.5, 0.0)
	dust.emitting = true
	root.add_child(dust)
	dust.global_position = world_pos + Vector3(0.0, 0.12, 0.0)
	get_tree().create_timer(1.1).timeout.connect(dust.queue_free)


func spawn_shockwave_ring(world_pos: Vector3, max_radius: float = 2.65, tint: Color = Color(0.78, 0.72, 0.62, 0.90)) -> void:
	var root: Node3D = get_tree().current_scene as Node3D
	if root == null or not is_inside_tree():
		return

	# Привязываем ударный круг строго к каменному полу
	var floor_pos: Vector3 = world_pos
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		world_pos + Vector3.UP * 1.2,
		world_pos + Vector3.DOWN * 3.5,
		WORLD_MASK
	)
	var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		floor_pos = hit["position"] as Vector3

	var holder: Node3D = Node3D.new()
	holder.name = "ShockwaveDustRing"
	root.add_child(holder)
	holder.global_position = floor_pos + Vector3(0.0, 0.05, 0.0)

	# 1. Внешний толстый пылевой вал (ровно по радиусу AoE-сплэша!)
	var outer_mesh: TorusMesh = TorusMesh.new()
	outer_mesh.inner_radius = maxf(0.1, max_radius - 0.34)
	outer_mesh.outer_radius = max_radius
	outer_mesh.rings = 32
	outer_mesh.ring_segments = 10
	var outer_mat: StandardMaterial3D = StandardMaterial3D.new()
	outer_mat.albedo_color = tint
	outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outer_mat.emission_enabled = true
	outer_mat.emission = Color(tint.r, tint.g, tint.b) * 0.65
	outer_mat.emission_energy_multiplier = 1.25
	var outer_mi: MeshInstance3D = MeshInstance3D.new()
	outer_mi.mesh = outer_mesh
	outer_mi.material_override = outer_mat
	outer_mi.scale = Vector3(0.12, 1.35, 0.12)
	outer_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(outer_mi)

	# 2. Внутреннее яркое ударное кольцо (показывает эпицентр и волну)
	var inner_mesh: TorusMesh = TorusMesh.new()
	inner_mesh.inner_radius = maxf(0.1, max_radius * 0.84 - 0.14)
	inner_mesh.outer_radius = max_radius * 0.84
	inner_mesh.rings = 28
	inner_mesh.ring_segments = 8
	var inner_mat: StandardMaterial3D = StandardMaterial3D.new()
	inner_mat.albedo_color = Color(1.0, 0.84, 0.56, 0.92)
	inner_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	inner_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inner_mat.emission_enabled = true
	inner_mat.emission = Color(1.0, 0.72, 0.35)
	inner_mat.emission_energy_multiplier = 2.4
	var inner_mi: MeshInstance3D = MeshInstance3D.new()
	inner_mi.mesh = inner_mesh
	inner_mi.material_override = inner_mat
	inner_mi.position.y = 0.03
	inner_mi.scale = Vector3(0.10, 0.65, 0.10)
	inner_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(inner_mi)

	# 3. Кольцевой веер пыли и каменной крошки, летящий вдоль пола во все стороны!
	var rim_dust: CPUParticles3D = CPUParticles3D.new()
	var chip_mesh: BoxMesh = BoxMesh.new()
	chip_mesh.size = Vector3(0.13, 0.09, 0.13)
	var chip_mat: StandardMaterial3D = StandardMaterial3D.new()
	chip_mat.albedo_color = Color(tint.r * 0.85, tint.g * 0.85, tint.b * 0.85, 0.88)
	chip_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	chip_mesh.material = chip_mat
	rim_dust.mesh = chip_mesh
	rim_dust.amount = 28
	rim_dust.one_shot = true
	rim_dust.explosiveness = 0.96
	rim_dust.lifetime = 0.52
	rim_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	rim_dust.emission_ring_axis = Vector3.UP
	rim_dust.emission_ring_radius = max_radius * 0.32
	rim_dust.emission_ring_inner_radius = max_radius * 0.18
	rim_dust.emission_ring_height = 0.08
	rim_dust.direction = Vector3.UP
	rim_dust.spread = 88.0
	rim_dust.initial_velocity_min = max_radius * 1.4
	rim_dust.initial_velocity_max = max_radius * 2.4
	rim_dust.gravity = Vector3(0.0, -9.0, 0.0)
	rim_dust.emitting = true
	holder.add_child(rim_dust)

	# Короткая ударная вспышка света на полу
	var flash: OmniLight3D = OmniLight3D.new()
	flash.light_color = Color(1.0, 0.78, 0.45)
	flash.light_energy = 4.2
	flash.omni_range = max_radius * 2.2
	flash.position.y = 0.35
	holder.add_child(flash)

	var tw: Tween = holder.create_tween().set_parallel(true)
	tw.tween_property(outer_mi, "scale", Vector3(1.0, 0.28, 1.0), 0.32).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(outer_mat, "albedo_color:a", 0.0, 0.44).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(inner_mi, "scale", Vector3(1.06, 0.18, 1.06), 0.26).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(inner_mat, "albedo_color:a", 0.0, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(flash, "light_energy", 0.0, 0.24).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	get_tree().create_timer(0.68).timeout.connect(func() -> void:
		if is_instance_valid(holder):
			holder.queue_free()
	)


func spawn_limb_gib(position: Vector3, normal: Vector3, limb_zone: StringName) -> void:
	var root: Node = get_tree().current_scene
	if root == null:
		return

	var gib: RigidBody3D = RigidBody3D.new()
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
	spawn_blood_decal(hit_point, 1.15)
	if enemy != null and enemy.is_in_group(&"skeleton_bone_effects"):
		return
	spawn_limb_gib(hit_point, Vector3.UP, limb_zone)
	spawn_hit_sparks(hit_point, Vector3.UP, Color(0.68, 0.04, 0.05), 18)


func _on_enemy_killed(enemy: Node, is_execution: bool, _souls_reward: int) -> void:
	var pos: Vector3 = enemy.global_position + Vector3(0.0, 1.0, 0.0) if enemy is Node3D else Vector3.ZERO
	spawn_blood_decal(pos, 1.55 if is_execution else 0.95)
	if not is_execution or (enemy != null and enemy.is_in_group(&"skeleton_bone_effects")):
		return
	for zone: StringName in [&"head", &"arm_l", &"arm_r"]:
		spawn_limb_gib(pos, Vector3.UP, zone)
	spawn_hit_sparks(pos, Vector3.UP, Color(0.78, 0.04, 0.06), 28)
