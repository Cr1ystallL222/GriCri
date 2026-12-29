extends RefCounted

# Pivots in leg.glb space. The neutral sole is 0.517 m below the origin.
const HIP := Vector3(0.0, 0.44, 0.0)
const KNEE := Vector3(0.0, 0.0, 0.0)
const ANKLE := Vector3(0.0, -0.42, 0.0)
const THIGH_LENGTH: float = 0.44
const SHIN_LENGTH: float = 0.42

var _anchored: bool = false
var _anchor: Vector3
var _normal: Vector3 = Vector3.UP
var _ground_height: float = 0.0
var _floor: float = 0.0
var thigh: Node3D
var rest: Vector3
var _knee: Node3D
var _boot: Node3D


func _init(model: Node3D) -> void:
	thigh = model
	rest = model.position
	_knee = model.get_node("leg/Knee")
	_boot = _knee.get_node("Boot")


func contact_point() -> Vector3:
	return _boot.to_global(Vector3(0.0, -0.517, -0.06))


func emerge(offset: Vector3, pitch: float) -> void:
	thigh.rotation.x = pitch
	thigh.position = rest + offset + HIP - thigh.basis * HIP


func drag(amount: float, swing: float) -> void:
	if not is_instance_valid(_knee) or not thigh.is_ancestor_of(_knee):
		return
	var hip: Vector3 = rest + HIP + Vector3.DOWN * 0.71 * amount
	var upper := Basis(Vector3.RIGHT, -(1.34 + 0.04 * swing) * amount)
	var lower := Basis(Vector3.RIGHT, -(1.46 - 0.04 * swing) * amount)
	thigh.basis = thigh.basis.orthonormalized().slerp(upper, amount).orthonormalized()
	thigh.position = hip - thigh.basis * HIP
	_knee.position = Vector3.ZERO
	_knee.basis = thigh.basis.inverse() * lower
	_boot.basis = lower.inverse() * Basis(Vector3.RIGHT, -0.09 * amount)
	_boot.position = ANKLE - _boot.basis * ANKLE


func sample_ground() -> void:
	if not is_instance_valid(_boot) or not thigh.is_ancestor_of(_boot):
		return
	var sole: Vector3 = contact_point()
	var query := PhysicsRayQueryParameters3D.create(sole + Vector3.UP * 0.25, sole + Vector3.DOWN * 0.48, 1)
	var hit: Dictionary = thigh.get_world_3d().direct_space_state.intersect_ray(query)
	_ground_height = 0.0
	_normal = Vector3.UP
	if hit.is_empty():
		return
	var actor: Node3D = thigh.get_parent()
	var local: Vector3 = actor.to_local(hit.position)
	if absf(local.y) <= 0.18 and hit.normal.y > 0.69:
		_ground_height = local.y
		_normal = actor.global_basis.inverse() * hit.normal


func step(phase: float, weight: float, stride_length: float, drop: float, axis: Vector3, delta: float, lift_scale: float, extra_lift: float = 0.0, run_blend: float = 0.0) -> void:
	if not is_instance_valid(_knee) or not thigh.is_ancestor_of(_knee):
		return
	var swing: bool = phase > PI
	var t: float = fposmod(phase, PI) / PI
	var travel: float = smoothstep(0.0, 1.0, t) if swing else 1.0 - t
	var lift: float = sin(PI * smoothstep(0.0, 0.92, t)) if swing else 0.0
	var offset: Vector3 = axis * ((travel - 0.5) * stride_length * weight)
	var lat_cap: float = lerpf(0.19, 0.28, run_blend)
	offset.x = clampf(offset.x, -lat_cap, lat_cap)
	var actor: Node3D = thigh.get_parent()
	if not swing and weight > 0.7 and delta > 0.0 and run_blend < 0.45:
		if not _anchored:
			_anchor = actor.to_global(rest + offset)
			_anchored = true
		var locked: Vector3 = actor.to_local(_anchor) - rest
		offset = Vector3(locked.x, 0, locked.z).limit_length(0.52)
	else:
		_anchored = false
	_floor = lerpf(_floor, _ground_height, 1.0 - exp(-23.0 * delta))
	var dyn_lift: float = (0.115 + 0.135 * run_blend) * lift * weight * lift_scale
	var down: float = THIGH_LENGTH + SHIN_LENGTH + drop - extra_lift - dyn_lift - _floor
	var target: Vector3 = offset + Vector3.DOWN * maxf(0.24, down)
	var reach: float = target.length()
	var direction: Vector3 = target.normalized()
	var length: float = maxf(THIGH_LENGTH, reach - SHIN_LENGTH)
	var along: float = (length * length + reach * reach - SHIN_LENGTH * SHIN_LENGTH) / (2.0 * maxf(reach, 0.001))
	var pole: Vector3 = Vector3(signf(rest.x) * (0.16 + 0.06 * run_blend), 0.0, -1.0).slide(direction).normalized()
	var knee: Vector3 = direction * along + pole * sqrt(maxf(0.0, length * length - along * along))
	var shin: Basis = Basis(Quaternion(Vector3.DOWN, (target - knee).normalized()))
	thigh.basis = Basis(Quaternion(Vector3.DOWN, knee.normalized()))
	thigh.position = rest + HIP + Vector3.UP * drop - thigh.basis * HIP
	_knee.basis = thigh.basis.inverse() * shin
	_knee.position = HIP + Vector3.DOWN * length - _knee.basis * KNEE
	var toe: float = -(0.45 + 0.28 * run_blend) * lift * weight * (1.0 - t) + (0.22 * run_blend * t if not swing else 0.0)
	var sole_basis := Basis(Quaternion(Vector3.UP, _normal.normalized())) * Basis(Vector3.RIGHT, toe)
	_boot.basis = shin.inverse() * sole_basis
	_boot.position = ANKLE - _boot.basis * ANKLE


func airborne(leap_t: float, is_lead: bool) -> void:
	if not is_instance_valid(_knee) or not thigh.is_ancestor_of(_knee):
		return
	_anchored = false
	var t: float = clampf(leap_t, 0.0, 1.0)
	# 0.0..0.25 отталкивание, 0.25..0.72 поджатые в полёте ноги, 0.72..1.0 вытягивание вниз к земле!
	var tuck: float = sin(PI * clampf(t * 1.12, 0.0, 1.0))
	var brace_down: float = smoothstep(0.68, 1.0, t)
	var thigh_pitch: float = lerpf((0.96 if is_lead else -0.72) * tuck, 0.36 if is_lead else -0.18, brace_down)
	var knee_bend: float = lerpf((-1.24 if is_lead else -0.88) * tuck, -0.42 if is_lead else -0.28, brace_down)
	var upper := Basis(Vector3.RIGHT, thigh_pitch) * Basis(Vector3.BACK, signf(rest.x) * (0.14 * tuck + 0.08 * brace_down))
	var lower := upper * Basis(Vector3.RIGHT, knee_bend)
	thigh.basis = upper
	thigh.position = rest + HIP - thigh.basis * HIP
	_knee.basis = thigh.basis.inverse() * lower
	_knee.position = Vector3.ZERO
	_boot.basis = Basis(Vector3.RIGHT, lerpf(-0.38 * tuck, 0.16, brace_down))
	_boot.position = ANKLE - _boot.basis * ANKLE
