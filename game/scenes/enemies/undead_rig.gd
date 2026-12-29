extends Skeleton3D

# The pose controls supply IK goals in actor space. Rigid bone attachments stay
# under Pose/Model so a severed section can leave the rig as a single body.
const SIDES: Array[String] = ["Left", "Right"]

var reduced: bool = false
var _since_update: float = 0.0
var _controls: Array[Node3D] = []
var _pivots: Array[Vector3] = []
var _solved: Array[Transform3D] = []
var _rest: Array[Vector3] = []
var _jaw: Node3D
var _pelvis: Node3D
var _hands: Array[Node3D] = []
var _phase: float = randf() * TAU
var _time: float = 0.0

@onready var _limbs: SkeletonAttackPose = $"../Limbs"


func _ready() -> void:
	var chest: Node3D = _limbs.get_node("Torso/Pose")
	var skull: Node3D = _limbs.get_node("Head/Pose")
	_jaw = skull.get_node("Model/skull/Jaw")
	_pelvis = chest.get_node("Model/ribcage/Pelvis")
	var root: int = _joint("Root", -1, self, Vector3.ZERO)
	var pelvis: int = _joint("Pelvis", root, chest, Vector3(0, -0.33, 0))
	var spine: int = _joint("Spine", pelvis, chest, Vector3(0, -0.14, 0))
	var thorax: int = _joint("Chest", spine, chest, Vector3(0, 0.11, 0))
	var neck: int = _joint("Neck", thorax, chest, Vector3(0, 0.30, 0))
	var head: int = _joint("Skull", neck, skull, Vector3.ZERO)
	_joint("Jaw", head, _jaw, Vector3(0, -0.039, -0.016))
	for side: String in SIDES:
		var arm: Node3D = _limbs.get_node("Arm" + side + "/Pose")
		var elbow: Node3D = arm.get_node("Model/arm/Elbow")
		var thigh: Node3D = get_node("../Leg" + side)
		var knee: Node3D = thigh.get_node("leg/Knee")
		var sign_x: float = -1.0 if side == "Left" else 1.0
		var clavicle: int = _joint("Clavicle" + side, thorax, chest, Vector3(sign_x * 0.05, 0.23, 0))
		var shoulder: int = _joint("UpperArm" + side, clavicle, arm, SkeletonAttackPose.SHOULDER_PIVOT)
		var forearm: int = _joint("Forearm" + side, shoulder, elbow, Vector3.ZERO)
		var hand: int = _joint("Hand" + side, forearm, elbow, Vector3(0, -0.285, -0.055))
		var fingers: Node3D = elbow.get_node("Fingers")
		_hands.append(fingers)
		_joint("Fingers" + side, hand, fingers, Vector3(0, -0.334, -0.096))
		var hip: int = _joint("Thigh" + side, pelvis, thigh, SkeletonAttackPose.Leg.HIP)
		var shin: int = _joint("Shin" + side, hip, knee, SkeletonAttackPose.Leg.KNEE)
		_joint("Foot" + side, shin, knee.get_node("Boot"), SkeletonAttackPose.Leg.ANKLE)
	_solve()


func _joint(label: String, parent: int, control: Node3D, pivot: Vector3) -> int:
	var id: int = add_bone(label)
	set_bone_parent(id, parent)
	var origin: Vector3 = to_local(control.to_global(pivot))
	_rest.append(origin)
	set_bone_rest(id, Transform3D(Basis.IDENTITY, origin - _rest[parent] if parent >= 0 else origin))
	_controls.append(control)
	_pivots.append(pivot)
	_solved.append(Transform3D.IDENTITY)
	return id


func _process(delta: float) -> void:
	_time += delta
	_since_update += delta
	if _since_update < (0.083 if reduced else 0.015):
		return
	_since_update = 0.0
	_solve()


func _solve() -> void:
	var inverse: Transform3D = global_transform.affine_inverse()
	for id: int in range(1, _controls.size()):
		var control: Node3D = _controls[id]
		if not is_instance_valid(control) or not get_parent().is_ancestor_of(control):
			continue
		var target: Transform3D = (inverse * control.global_transform).translated_local(_pivots[id])
		var parent: int = get_bone_parent(id)
		var pose: Transform3D = _solved[parent].affine_inverse() * target
		if control == _jaw or control == _hands[0] or control == _hands[1]:
			var roar: float = _limbs.roar_intensity if _limbs != null else 0.0
			var angle: float = -0.045 - 0.08 * pow(maxf(0.0, sin(_phase + _time * 3.2)), 8.0) - roar * 0.44
			if control != _jaw:
				angle = 0.09 * sin(_phase + _time * 3.1) - roar * 0.22
			pose = get_bone_rest(id)
			pose.basis = Basis(Vector3.RIGHT, angle)
		set_bone_pose(id, pose)
		_solved[id] = _solved[parent] * pose
		if control == _jaw or control == _hands[0] or control == _hands[1]:
			var rotation_basis: Basis = get_bone_pose(id).basis
			control.transform = Transform3D(rotation_basis, _pivots[id] - rotation_basis * _pivots[id])
	if is_instance_valid(_pelvis) and get_parent().is_ancestor_of(_pelvis):
		_pelvis.rotation.y = -0.55 * get_bone_pose(1).basis.get_euler().y
