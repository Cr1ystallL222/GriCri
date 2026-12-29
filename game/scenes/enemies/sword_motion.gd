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
	var across: float = smoothstep(0.04, SWEEP.contact + SWEEP.active, elapsed)
	return lerpf(-1.30, 1.48, across)


func direct_blade(sword: Node3D, arm: Node3D, yaw: float, amount: float, pitch: float) -> void:
	if not is_instance_valid(sword):
		return
	var direction: Vector3 = Basis(Vector3.UP, yaw) * Vector3(0, pitch, -1.0)
	var desired := Basis(Quaternion(BLADE_AXIS.normalized(), direction.normalized()))
	var grip: Vector3 = sword.transform * PIVOT
	var local: Basis = arm.basis.orthonormalized().inverse() * desired
	sword.basis = sword.basis.orthonormalized().slerp(local, amount).orthonormalized()
	sword.position = grip - sword.basis * PIVOT


func wind_weight(t: float) -> float:
	var end: float = 0.94 if cut == Cut.CLEAVE else 0.76
	return smoothstep(0.0, end, t)


func twist() -> float:
	return 0.36 if cut == Cut.BACKHAND else -0.34


func aim(sword: Node3D, arm: Node3D, amount: float, follow: float) -> void:
	if not is_instance_valid(sword):
		return
	var direction := Vector3(0.0, -0.22, -1.0)
	match cut:
		Cut.OVERHEAD, Cut.CLEAVE:
			direction.y -= 0.65 * follow
		Cut.SWEEP, Cut.DIAGONAL:
			direction.x -= 0.92 * follow
		Cut.BACKHAND:
			direction.x += 1.1 * follow
		Cut.THRUST:
			direction.y = -0.06
		Cut.POMMEL:
			direction = Vector3(0.43, 0.68, 0.73)
	var target := Basis(Quaternion(BLADE_AXIS.normalized(), direction.normalized()))
	var grip: Vector3 = sword.basis * PIVOT
	sword.basis = sword.basis.orthonormalized().slerp(arm.basis.orthonormalized().inverse() * target, amount).orthonormalized()
	sword.position = grip - sword.basis * PIVOT


const HEAVY_SCALE: float = 1.24
const TIP := PIVOT + (Vector3(0.803, 0.074, -0.538) - PIVOT) * HEAVY_SCALE


func drag_arc(sword: Node3D, arm: Node3D, limbs: Node3D, lift: float, strike: float, follow: float, reset: float) -> void:
	if not is_instance_valid(sword) or not limbs.is_ancestor_of(sword):
		return
	var grip: Vector3 = sword.transform * PIVOT
	var height: float = limbs.to_local(arm.to_global(grip)).y
	var axis: Vector3 = TIP - PIVOT
	var down: float = asin(clampf((height + 0.008) / axis.length(), 0.0, 0.999))
	# Rotate through the back half of the vertical plane. The blade trails
	# the hand on the lift, crosses overhead, then follows through to stone.
	var elevation: float = lerpf(-down, 1.23, lift)
	elevation = lerpf(elevation, PI + 0.21, strike)
	elevation = lerpf(elevation, PI + down, follow)
	var side: float = lerpf(0.30, 0.08, lift) + strike * (0.10 + 0.12 * reset)
	var heading: float = side - PI * reset
	var direction := Vector3(sin(heading) * cos(elevation), sin(elevation), cos(heading) * cos(elevation))
	var rotation := Basis(Quaternion(axis.normalized(), direction))
	sword.basis = arm.basis.inverse() * rotation
	sword.position = grip - sword.basis * PIVOT
