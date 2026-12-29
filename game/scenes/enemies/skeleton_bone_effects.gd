class_name SkeletonBoneEffects
extends RefCounted

const WORLD_LAYER: int = 1
const GIBS_LAYER: int = 128
const MAX_DEBRIS: int = 96
const BONE_LIFETIME: float = 6.0

static var _chip_mesh: PrismMesh


static func spray(parent: Node3D, at: Vector3, direction: Vector3, count: int) -> void:
	if _chip_mesh == null:
		var white: StandardMaterial3D = StandardMaterial3D.new()
		white.albedo_color = Color(0.98, 0.96, 0.90)
		white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_chip_mesh = PrismMesh.new()
		_chip_mesh.size = Vector3(0.062, 0.105, 0.034)
		_chip_mesh.left_to_right = 0.32
		_chip_mesh.material = white

	var chips: CPUParticles3D = CPUParticles3D.new()
	chips.mesh = _chip_mesh
	chips.amount = count
	chips.one_shot = true
	chips.emitting = false
	chips.explosiveness = 1.0
	chips.lifetime = 0.48
	chips.direction = direction.normalized() if not direction.is_zero_approx() else Vector3.UP
	chips.spread = 58.0
	chips.initial_velocity_min = 1.65
	chips.initial_velocity_max = 4.2
	chips.angular_velocity_min = -380.0
	chips.angular_velocity_max = 380.0
	chips.scale_amount_min = 0.48
	chips.scale_amount_max = 1.1
	chips.gravity = Vector3(0.0, -13.0, 0.0)
	parent.add_child(chips)
	chips.add_to_group(&"skeleton_bone_chips")
	chips.global_position = at
	chips.emitting = true
	parent.get_tree().create_timer(0.55, false).timeout.connect(chips.queue_free)


static func scatter_part(parent: Node3D, model: Node3D, pivot: Vector3, size: Vector3, kick: Vector3, center: Vector3 = Vector3.ZERO) -> RigidBody3D:
	var debris: Array[Node] = parent.get_tree().get_nodes_in_group(&"skeleton_bone_debris")
	if debris.size() >= MAX_DEBRIS:
		debris[0].remove_from_group(&"skeleton_bone_debris")
		debris[0].queue_free()
	var pose: Transform3D = model.global_transform
	var body: RigidBody3D = RigidBody3D.new()
	body.collision_layer = GIBS_LAYER
	body.collision_mask = WORLD_LAYER
	body.mass = 0.32
	body.linear_damp = 0.74
	body.can_sleep = true
	body.angular_damp = 1.7

	var model_scale: Vector3 = pose.basis.get_scale()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size * model_scale.abs()
	var collider: CollisionShape3D = CollisionShape3D.new()
	collider.shape = box
	body.add_child(collider)
	parent.add_child(body)
	body.add_to_group(&"skeleton_bone_debris")
	body.global_transform = pose.translated_local(center).orthonormalized()
	body.global_position.y = maxf(body.global_position.y, pivot.y + 0.10)
	model.reparent(body)
	model.transform = Transform3D(Basis.from_scale(model_scale), -center * model_scale)

	var outward: Vector3 = pose.origin - pivot
	outward.y = 0.0
	body.linear_velocity = outward.normalized() * 1.55 + kick + Vector3.UP * 1.35
	body.angular_velocity = Vector3(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0), randf_range(-6.0, 6.0))
	parent.get_tree().create_timer(BONE_LIFETIME, false).timeout.connect(body.queue_free)
	return body


# A brief articulated collapse precedes separation. Anchors are measured from
# the last animated pose so a bent arm does not snap back to a rest pose.
static func link_fall(parts: Dictionary[StringName, RigidBody3D], duration: float) -> void:
	var chest: RigidBody3D = parts.get(&"torso")
	if chest == null:
		return
	chest.mass = 1.65
	for zone: StringName in parts:
		if zone == &"torso":
			continue
		var piece: RigidBody3D = parts[zone]
		var pin := PinJoint3D.new()
		pin.name = "FallJoint"
		chest.get_parent().add_child(pin, true)
		pin.add_to_group(&"undead_fall_joint")
		var toward: float = 0.45 if zone == &"head" else 0.66
		pin.global_position = piece.global_position.lerp(chest.global_position, toward)
		pin.node_a = pin.get_path_to(chest)
		pin.node_b = pin.get_path_to(piece)
		pin.get_tree().create_timer(duration, false, true).timeout.connect(pin.queue_free)
