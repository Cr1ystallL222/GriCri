class_name SkeletonAttackPose
extends Node3D

const SWORD_COILED: Vector3 = Vector3(1.93, -0.64, -0.34)
const SWORD_CONTACT: Vector3 = Vector3(0.75, 0.88, 0.26)
const SWORD_FOLLOW_THROUGH: Vector3 = Vector3(0.28, 1.45, 0.48)
const SHOULDER_PIVOT: Vector3 = Vector3(0.0, 0.265, 0.0)
const BOW_ARM_ROTATION: Vector3 = Vector3(1.13, 0.12, 0.58)
const BOW_WRIST: Vector3 = Vector3(0.0, -0.27, -0.06)
const BOW_GRIP: Vector3 = Vector3(-0.36, -0.235, -0.251)

@onready var _right: Node3D = $ArmRight/Pose
@onready var _left: Node3D = $ArmLeft/Pose
@onready var _torso: Node3D = $Torso/Pose
@onready var bow: ArcherBow = get_node_or_null("ArmLeft/Pose/Bow") as ArcherBow


func wind_up(progress: float) -> void:
	if bow == null:
		var coil: float = smoothstep(0.0, 0.78, progress)
		_rotate_arm(_right, SWORD_COILED * coil)
		_rotate_arm(_left, Vector3(0.48 * coil, 0.0, 0.0))
		_torso.rotation.y = -0.30 * coil
	else:
		var lift: float = smoothstep(0.0, 0.46, progress)
		var draw: float = smoothstep(0.26, 1.0, progress)
		_pose_archer(lift, draw)
		bow.set_draw(draw, progress >= 0.20)


func swing(progress: float, contact_progress: float) -> void:
	if bow != null:
		var settle: float = 1.0 - smoothstep(0.10, 0.92, progress)
		var loose: float = 1.0 - smoothstep(0.0, 0.17, progress)
		_pose_archer(settle, loose)
		bow.set_draw(loose, false)
		return

	if progress < contact_progress:
		_rotate_arm(_right, SWORD_COILED.lerp(SWORD_CONTACT, smoothstep(0.0, contact_progress, progress)))
	else:
		var follow_end: float = (contact_progress + 1.0) * 0.5
		var carry: float = smoothstep(contact_progress, follow_end, progress)
		var settle: float = 1.0 - smoothstep(follow_end, 1.0, progress)
		_rotate_arm(_right, SWORD_CONTACT.lerp(SWORD_FOLLOW_THROUGH, carry) * settle)
	_rotate_arm(_left, Vector3(0.48 * (1.0 - progress), 0.0, 0.0))
	_torso.rotation.y = lerpf(-0.30, 0.25, smoothstep(0.0, contact_progress, progress)) * (1.0 - progress)


func reset_pose() -> void:
	_right.rotation = Vector3.ZERO
	_right.position = Vector3.ZERO
	_left.rotation = Vector3.ZERO
	_left.position = Vector3.ZERO
	_torso.rotation = Vector3.ZERO
	if bow != null:
		_align_bow(0.0)
		bow.set_draw(0.0, false)


func _pose_archer(lift: float, draw: float) -> void:
	_rotate_arm(_left, BOW_ARM_ROTATION * lift)
	_rotate_arm(_right, Vector3(lerpf(1.24, 0.83, draw), -0.10, lerpf(-1.04, -1.28, draw)) * lift)
	_align_bow(lift)
	_torso.rotation.y = -0.24 * lift


func _rotate_arm(arm: Node3D, angle: Vector3) -> void:
	arm.rotation = angle
	arm.position = SHOULDER_PIVOT - arm.basis * SHOULDER_PIVOT


func _align_bow(lift: float) -> void:
	# Keep the bow in the hand as the arm rotates, with a slight cant while aiming.
	bow.basis = _left.basis.inverse() * Basis.from_euler(Vector3(0.0, 0.0, -0.18 * lift))
	bow.position = BOW_WRIST - bow.basis * BOW_GRIP
