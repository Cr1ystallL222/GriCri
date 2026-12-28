extends RefCounted

# Pivots in leg.glb space. The neutral sole is 0.347 m below the origin.
const HIP := Vector3(0.0, 0.33, 0.0)
const KNEE := Vector3(0.0, 0.01, 0.0)
const ANKLE := Vector3(0.0, -0.24, 0.0)
const THIGH_LENGTH: float = 0.32
const SHIN_LENGTH: float = 0.25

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
	return _boot.to_global(Vector3(0.0, -0.347, -0.06))


func emerge(offset: Vector3, pitch: float) -> void:
	thigh.rotation.x = pitch
	thigh.position = rest + offset + HIP - thigh.basis * HIP


func step(phase: float, weight: float, stride_length: float, drop: float) -> void:
	# The planted foot travels backwards at world speed. Only the return arc lifts.
	var swing: bool = phase > PI
	var t: float = fposmod(phase, PI) / PI
	var travel: float = smoothstep(0.0, 1.0, t) if swing else 1.0 - t
	var lift: float = sin(t * PI) if swing else 0.0
	var forward: float = (travel - 0.5) * stride_length * weight
	var down: float = THIGH_LENGTH + SHIN_LENGTH + drop - 0.103 * lift * weight
	var reach: float = Vector2(forward, down).length()
	# Extend the thigh slightly on long steps rather than sliding the planted boot.
	var length: float = maxf(THIGH_LENGTH, reach - SHIN_LENGTH)
	var cosine: float = (length * length + reach * reach - SHIN_LENGTH * SHIN_LENGTH) / (2.0 * length * reach)
	var pitch: float = atan2(forward, down) + acos(clampf(cosine, -1.0, 1.0))
	var shin_pitch: float = atan2(forward - length * sin(pitch), down - length * cos(pitch))
	var toe_pitch: float = -0.43 * lift * weight * (1.0 - t)
	thigh.rotation.x = pitch
	thigh.position = rest + HIP + Vector3.UP * drop - thigh.basis * HIP
	_knee.rotation.x = shin_pitch - pitch
	_knee.position = HIP + Vector3.DOWN * length - _knee.basis * KNEE
	_boot.rotation.x = toe_pitch - shin_pitch
	_boot.position = ANKLE - _boot.basis * ANKLE
