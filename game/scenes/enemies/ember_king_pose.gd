extends SkeletonAttackPose

const Appearance := preload("res://scenes/enemies/ember_king_model.gd")
const WRIST := Vector3(0, -0.285, -0.055)

var appearance := Appearance.new()


func _equip() -> void:
	appearance.dress(self)


func _ready() -> void:
	super._ready()
	appearance.build_mace(_sword)


func rise(progress: float) -> void:
	locomotion()
	var rise_weight: float = smoothstep(0.13, 0.81, progress)
	var brace: float = 1.0 - rise_weight
	var release: float = smoothstep(0.80, 1.0, progress)
	var sink: float = -0.38 * brace
	_left_step.step(0.0, brace, 0.39, sink, Vector3.FORWARD, 0.0, 1.0)
	_right_step.step(0.0, brace, 0.26, sink, Vector3.BACK, 0.0, 1.0)
	var shift := Vector3(0.036, -0.296, -0.16) * brace
	_torso.position += shift
	_torso.rotation.x -= brace * 0.45
	_head.position += shift + Vector3(0.0, -0.08, -0.09) * brace
	_head.rotation.x -= 0.65 * (1.0 - smoothstep(0.06, 0.55, progress))
	_right.position += shift
	_rotate_arm(_left, _left.rotation.lerp(Vector3(0.74, -0.22, -0.11), brace))
	_left.position += shift
	# Keep the mace head on the floor while the shoulders rise. Solve the
	# elbow from the shoulder and from the wrist locked to the mace handle.
	var weapon_frame: Basis = Blade.frame(Vector3(0.07, -1.0, -0.13), Vector3.RIGHT)
	var planted: Basis = weapon_frame * Blade.frame(Blade.TIP - Blade.PIVOT, Blade.hilt_frame().z).inverse()
	var planted_tip := Vector3(0.44, 0.052, -0.49)
	var planted_wrist: Vector3 = planted_tip + planted * (Blade.heel() - Blade.TIP)
	var shoulder: Vector3 = _right.transform * SHOULDER_PIVOT
	var wrist: Vector3 = planted_wrist - _right.get_parent().position
	var offset: Vector3 = wrist - shoulder
	var direction: Vector3 = offset.normalized()
	var upper: float = SHOULDER_PIVOT.length()
	var lower: float = WRIST.length()
	var reach: float = clampf(offset.length(), 0.05, upper + lower - 0.002)
	var along: float = (upper * upper - lower * lower + reach * reach) / (2.0 * reach)
	var pole: Vector3 = Vector3(0.86, -0.9, 0.10).slide(direction).normalized()
	var joint: Vector3 = shoulder + direction * along + pole * sqrt(maxf(0.0, upper * upper - along * along))
	var upper_basis := Basis(Quaternion(Vector3.DOWN, (joint - shoulder).normalized()))
	var forearm := Basis(Quaternion(WRIST.normalized(), (shoulder + direction * reach - joint).normalized()))
	var carry: Basis = _right.basis * _sword.basis
	_elbow.basis = (upper_basis.inverse() * forearm).slerp(_elbow.basis, release)
	_right.basis = upper_basis.slerp(_right.basis, release)
	_right.position = shoulder - _right.basis * SHOULDER_PIVOT
	_sword.basis = _right.basis.inverse() * planted.slerp(carry, release)
	_seat_hilt()
