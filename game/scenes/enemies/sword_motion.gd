extends RefCounted

enum Cut { OVERHEAD, SWEEP, DIAGONAL, THRUST, CLEAVE, BACKHAND, POMMEL }

const Timing := preload("res://scenes/enemies/sword_timing.gd")
const SWEEP: Timing = preload("res://data/enemies/sweep_timing.tres")
const THRUST: Timing = preload("res://data/enemies/thrust_timing.tres")

# Upper arm poses in radians.
const WIND: Array[Vector3] = [
	Vector3(2.85, 0.12, -0.10), Vector3(1.40, -1.32, 0.20),
	Vector3(2.20, -0.87, -0.22), Vector3(0.52, -0.06, 0.30),
	Vector3(2.63, -0.56, 0.22), Vector3(1.34, 1.17, -0.06), Vector3(0.66, -0.45, 0.28)
]
const STRIKE: Array[Vector3] = [
	Vector3(1.26, 0.27, 0.06), Vector3(1.16, 0.39, 0.0),
	Vector3(1.20, 0.26, -0.14), Vector3(1.49, 0.28, 0.02),
	Vector3(1.01, 0.31, 0.0), Vector3(1.13, 0.40, -0.06), Vector3(1.22, 0.26, -0.12)
]
const FINISH: Array[Vector3] = [
	Vector3(0.30, 0.36, -0.06), Vector3(1.03, 1.22, -0.13),
	Vector3(0.35, 0.92, -0.26), Vector3(1.45, 0.35, 0.0),
	Vector3(0.13, 0.44, 0.20), Vector3(1.27, -0.97, 0.32), Vector3(0.98, 0.40, -0.13)
]
const BLADE_AXIS := Vector3(0.795, 0.405, -0.46)
const PIVOT := Vector3(0.0, -0.335, -0.073)
# Move the imported grip through the fist until the index finger is
# just below the quillons. Keep the animation pivot at the palm.
const GRIP_OFFSET := BLADE_AXIS * 0.059
var cut: int = Cut.DIAGONAL
var _alternate: int = 0
const ALTERNATES := [Cut.DIAGONAL, Cut.OVERHEAD, Cut.BACKHAND, Cut.CLEAVE]


func select_next(distance: float, lateral: float = 0.0) -> Timing:
	if absf(lateral) >= 0.46:
		cut = Cut.SWEEP
	elif distance <= THRUST.reach and cut != Cut.THRUST:
		cut = Cut.THRUST
	elif cut != Cut.SWEEP:
		cut = Cut.SWEEP
	elif distance < 0.96:
		cut = Cut.POMMEL
	else:
		cut = ALTERNATES[_alternate]
		_alternate = (_alternate + 1) % ALTERNATES.size()
	if cut == Cut.SWEEP:
		return SWEEP
	if cut == Cut.THRUST:
		return THRUST
	return null


static func sweep_angle(elapsed: float) -> float:
	# Тяжёлая инерция клинка: медленный срыв с мёртвой точки -> взрывной пронос -> глубокий вылет по инерции!
	var raw: float = clampf((elapsed - 0.03) / maxf(SWEEP.contact + SWEEP.active - 0.03, 0.05), 0.0, 1.0)
	var whip: float = pow(raw, 1.90) if raw < 0.55 else 1.0 - pow(1.0 - raw, 2.6)
	return lerpf(-1.46, 1.66, whip)


static func frame(axis: Vector3, back: Vector3) -> Basis:
	var y: Vector3 = axis.normalized()
	var x: Vector3 = y.cross(back).normalized()
	return Basis(x, y, x.cross(y))


static func hilt_frame() -> Basis:
	return frame(BLADE_AXIS, Vector3(-0.44, 0.9, 0.0))


func direct_blade(sword: Node3D, arm: Node3D, yaw: float, amount: float, pitch: float, sweeping: bool = false) -> void:
	if not is_instance_valid(sword) or not arm.is_ancestor_of(sword):
		return
	var direction: Vector3 = Basis(Vector3.UP, yaw) * Vector3(0, pitch, -1.0)
	var back: Vector3 = Basis(Vector3.UP, yaw) * Vector3.RIGHT if sweeping else Vector3.UP
	var desired: Basis = frame(direction, back) * hilt_frame().inverse()
	var local: Basis = arm.basis.orthonormalized().inverse() * desired
	sword.basis = sword.basis.orthonormalized().slerp(local, amount).orthonormalized()


func wind_weight(t: float) -> float:
	var end: float = 0.94 if cut == Cut.CLEAVE else 0.76
	return smoothstep(0.0, end, t)


func twist() -> float:
	return 0.54 if cut == Cut.BACKHAND else -0.52


# Plan the cut in actor space. Interpolating from a moving shoulder
# can switch quaternion arcs halfway through an overhead strike.
func aim(sword: Node3D, arm: Node3D, weight: float, impact: float, follow: float) -> void:
	if not is_instance_valid(sword) or not arm.is_ancestor_of(sword):
		return
	var elevation: float = lerpf(1.97, -0.22, impact) - 0.53 * follow
	var yaw: float = 0.0
	var roll: float = 0.0
	match cut:
		Cut.DIAGONAL, Cut.BACKHAND:
			var side: float = -1.0 if cut == Cut.BACKHAND else 1.0
			yaw = side * (-1.24 * (1.0 - impact) + 0.89 * follow)
			elevation = lerpf(0.52 if cut == Cut.BACKHAND else 1.1, -0.22, impact) - 0.24 * follow
			roll = -side * 0.87
		Cut.POMMEL:
			elevation = 2.44
			yaw = 0.53
		Cut.THRUST:
			elevation = -0.06
	var arc := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, elevation) * Basis(Vector3.BACK, roll)
	var target: Basis = arc * frame(Vector3.FORWARD, Vector3.UP) * hilt_frame().inverse()
	var local: Basis = arm.basis.orthonormalized().inverse() * target
	sword.basis = sword.basis.orthonormalized().slerp(local, weight).orthonormalized()


const HEAVY_SCALE: float = 1.24
const TIP := PIVOT + (Vector3(0.803, 0.074, -0.538) - PIVOT - GRIP_OFFSET) * HEAVY_SCALE


static func heel() -> Vector3:
	return PIVOT + hilt_frame() * Vector3(0, -0.022, 0.054)


func drag_arc(sword: Node3D, arm: Node3D, limbs: Node3D, lift: float, strike: float, follow: float, reset: float) -> void:
	if not is_instance_valid(sword) or not limbs.is_ancestor_of(sword):
		return
	# Solve from the wrist to the actual tip, including the offset of the grip.
	var wrist: Vector3 = sword.transform * heel()
	var height: float = limbs.to_local(arm.to_global(wrist)).y
	var axis: Vector3 = TIP - heel()
	var down: float = asin(clampf((height + 0.008) / axis.length(), 0.0, 0.999))
	# Rotate through the back half of the vertical plane. The blade trails
	# the hand on the lift, crosses overhead, then follows through to stone.
	var elevation: float = lerpf(-down, 1.23, lift)
	elevation = lerpf(elevation, PI + 0.21, strike)
	elevation = lerpf(elevation, PI + down, follow)
	var side: float = lerpf(0.30, 0.08, lift) + strike * (0.10 + 0.12 * reset)
	var heading: float = side - PI * reset
	var direction := Vector3(sin(heading) * cos(elevation), sin(elevation), cos(heading) * cos(elevation))
	var back := Vector3(sin(heading) * sin(elevation), -cos(elevation), cos(heading) * sin(elevation))
	# As the point circles back to the trailing side, roll the wrist
	# through half a turn to meet the starting guard without a flip.
	back = back.rotated(direction, PI * reset)
	var rotation: Basis = frame(direction, back) * frame(axis, hilt_frame().z).inverse()
	sword.basis = arm.basis.inverse() * rotation
	sword.position = wrist - sword.basis * heel()
