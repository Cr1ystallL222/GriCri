extends Node3D

# Local anchors are in the unposed GLB coordinate system.
const PIVOTS: Dictionary[StringName, Vector3] = {
	&"Sash": Vector3(0, -0.22, -0.13),
	&"Lappet": Vector3(0, -0.22, -0.13),
	&"Cloak": Vector3(0, 0.21, 0.14),
	&"BackRag": Vector3(0, 0.25, 0.12),
	&"Chain": Vector3(0, -0.24, 0.03),
	&"Quiver": Vector3(0.0, 0.18, 0.20),
	&"Scabbard": Vector3(-0.19, -0.24, 0.01),
	&"Shoulder": Vector3(0, 0.34, 0),
}
const HELMETS: Array[StringName] = [&"Helm", &"Kettle", &"Barrel", &"Diadem", &"Shackle"]
var reduced: bool = false
var _loose: Array[MeshInstance3D] = []
var _helmet: Node3D
var _spring := Vector2.ZERO
var _velocity := Vector2.ZERO
var _last_yaw: float
var _target := Vector2.ZERO

@onready var _actor: CharacterBody3D = get_parent()
@onready var _limbs: Node3D = $"../Limbs"


func _ready() -> void:
	_last_yaw = _actor.rotation.y
	for node: Node in _limbs.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node as MeshInstance3D
		if PIVOTS.has(mesh.name) and mesh.visible:
			_loose.append(mesh)
		if mesh.name in HELMETS:
			_helmet = mesh.get_parent_node_3d()


func impact(zone: StringName, heavy: bool) -> void:
	_velocity += Vector2(-1.6, randf_range(-1.4, 1.4)) * (1.0 if heavy else 0.44)
	if not heavy:
		return
	if zone == &"head" and is_instance_valid(_helmet):
		_release.call_deferred(_helmet, Vector3(0.21, 0.23, 0.23), Vector3.ZERO)
		_helmet = null
	if zone in [&"arm_l", &"arm_r"]:
		var joint: Node3D = _limbs.get_node("ArmLeft" if zone == &"arm_l" else "ArmRight")
		for piece: MeshInstance3D in _loose:
			if is_instance_valid(piece) and piece.name == &"Shoulder" and joint.is_ancestor_of(piece):
				_release.call_deferred(piece, Vector3(0.20, 0.27, 0.23), PIVOTS[piece.name])
				break


func _release(piece: Node3D, size: Vector3, pivot: Vector3) -> void:
	if not is_instance_valid(piece) or not _limbs.is_ancestor_of(piece):
		return
	var body: RigidBody3D = SkeletonBoneEffects.scatter_part(_actor.get_parent_node_3d(), piece, _actor.global_position, size, Vector3.UP, pivot)
	SkeletonCombatAudio.watch_landing(body, true)


func _physics_process(delta: float) -> void:
	if reduced and Engine.get_physics_frames() % 3 != 0:
		return
	var turn: float = angle_difference(_last_yaw, _actor.rotation.y)
	_last_yaw = _actor.rotation.y
	var speed: float = minf(_actor.get_real_velocity().length(), 4.0)
	_target = Vector2(-0.095 * speed, clampf(turn * 2.8, -0.32, 0.32))
	var dt: float = minf(delta, 0.033)
	_velocity += ((_target - _spring) * 102.0 - _velocity * 11.5) * dt
	_spring = (_spring + _velocity * dt).limit_length(0.48)
	for piece: MeshInstance3D in _loose:
		if not is_instance_valid(piece) or not _limbs.is_ancestor_of(piece):
			continue
		var sway: Vector2 = _spring
		match piece.name:
			&"Shoulder":
				sway = _spring * 0.28 + _velocity * 0.024
			&"Chain":
				sway = _spring * 1.6
			&"Quiver", &"Scabbard":
				sway *= 0.32
			&"Sash", &"Lappet":
				sway.x = -_spring.x * 0.5
		var pivot: Vector3 = PIVOTS[piece.name]
		piece.rotation = Vector3(sway.x, 0, sway.y)
		piece.position = pivot - piece.basis * pivot
