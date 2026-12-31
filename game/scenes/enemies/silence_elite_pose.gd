extends SkeletonAttackPose

const SURFACE := preload("res://scenes/enemies/silence_equipment_surface.gdshader")
const KIT := preload("res://assets/models/enemies/silence/silence_elites.glb")
const HELMS: Array[StringName] = [&"ExecutionerHelm", &"HunterHood", &"WardenHelm"]
const COATS: Array[StringName] = [&"ExecutionerHarness", &"HunterGambeson", &"WardenPlate"]
const FOREARMS: Array[StringName] = [&"ExecutionerVambrace", &"HunterVambrace", &"WardenVambrace"]
const SHIN_ARMOR: Array[StringName] = [&"ExecutionerGreave", &"HunterBootwrap", &"WardenGreave"]
const FRAME_WIDTH: Array[float] = [1.12, 0.76, 1.29]
const AXE_EDGE := Vector3(0.295, -0.824, 0)
const BELL_LIP := Vector3(0, -0.774, 0.035)
const ARMS: Array[StringName] = [&"ExecutionerAxe", &"HunterHook", &"WardenBell"]

static var _kit_meshes: Dictionary[StringName, Mesh] = {}
static var _finishes: Dictionary[Material, ShaderMaterial] = {}
var weapon: MeshInstance3D
var _kind: int


func _equip() -> void:
	_kind = int(get_parent().get("archetype"))
	if _kit_meshes.is_empty():
		var library := KIT.instantiate()
		for piece: MeshInstance3D in library.find_children("*", "MeshInstance3D", true, false):
			_kit_meshes[piece.name] = piece.mesh
		library.free()
	set_meta(&"harness", 0 if _kind != 1 else 5)
	set_meta(&"damage_pattern", 0)
	var ribs: Node3D = _torso.get_node("Model/ribcage")
	for item: String in ["Cuirass", "Brigandine", "Shroud", "BackRag", "Lappet"]:
		(ribs.get_node(item) as Node3D).hide()
	var width: float = FRAME_WIDTH[_kind]
	_fit_frame(width)
	_wear(_head, HELMS[_kind])
	_wear(_torso, COATS[_kind]).scale.x = width
	(ribs.get_parent() as Node3D).scale.x = width
	if _kind != 1:
		var pauldron: MeshInstance3D = _wear(_left if _kind == 0 else _right,
			&"LayeredShoulder" if _kind == 0 else &"WardenShoulder")
		pauldron.position.x = -0.055 if _kind == 0 else 0.055
	for side: int in 2:
		var suffix: String = "Left" if side == 0 else "Right"
		var arm: Node3D = get_node("Arm" + suffix + "/Pose/Model/arm")
		(arm.get_node("Sleeve") as Node3D).visible = _kind != 0 or side == 0
		var elbow: Node3D = arm.get_node("Elbow")
		(elbow.get_node("Vambrace") as Node3D).hide()
		if _kind != 1 or side == 1:
			_wear(elbow, FOREARMS[_kind])
		(arm.get_node("Elbow/Gauntlet") as Node3D).visible = _kind != 1
		var leg: Node3D = get_node("../Leg" + suffix + "/leg")
		(leg.get_node("Tasset") as Node3D).hide()
		match _kind:
			0: _wear(leg, &"ExecutionerFauld")
			1: _wear(leg, &"HunterThigh")
			2: _wear(leg, &"WardenFauld")
		var knee: Node3D = leg.get_node("Knee")
		(knee.get_node("Greave") as Node3D).hide()
		var armored_shin: bool = _kind != 2 or side == 1
		(knee.get_node("Poleyn") as Node3D).visible = not armored_shin or _kind == 1 and side == 0
		if armored_shin:
			_wear(knee, SHIN_ARMOR[_kind])
	weapon = _wear(_elbow, ARMS[_kind])
	weapon.name = "EliteWeapon"
	weapon.position = BOW_WRIST


func _fit_frame(width: float) -> void:
	for name_part: String in ["Torso", "ArmLeft", "ArmRight", "LegLeft", "LegRight"]:
		var joint: HurtboxComponent = get_node(name_part)
		joint.position.x *= width
		var collider: CollisionShape3D = joint.get_node("CollisionShape3D")
		var box := collider.shape.duplicate() as BoxShape3D
		box.size.x *= width
		collider.shape = box
	for leg in [_left_step, _right_step]:
		leg.thigh.position.x *= width
		leg.rest = leg.thigh.position


func _wear(parent: Node3D, piece: StringName) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = piece
	mesh.mesh = _kit_meshes[piece]
	for i: int in mesh.mesh.get_surface_count():
		var base := mesh.mesh.surface_get_material(i) as StandardMaterial3D
		if base == null:
			continue
		if not _finishes.has(base):
			var finish := ShaderMaterial.new()
			finish.shader = SURFACE
			finish.set_shader_parameter("pigment", base.albedo_color)
			finish.set_shader_parameter("metalness", base.metallic)
			finish.set_shader_parameter("base_roughness", base.roughness)
			_finishes[base] = finish
		mesh.set_surface_override_material(i, _finishes[base])
	parent.add_child(mesh)
	return mesh


func _configure_gait() -> void:
	super._configure_gait()
	match _kind:
		0:
			_burden = 1.40
			_stride_length *= 1.05
		1:
			_burden = 0.74
		2:
			_burden = 1.73
			_stride_length *= 1.17


func locomotion() -> void:
	super.locomotion()
	if _crawl > 0.0:
		return
	match _kind:
		0:
			_rotate_arm(_right, Vector3(-0.15 - _stride * 0.10, -0.12, 0.23))
			_torso.rotation.x -= _walk_weight * 0.12
			_torso.rotation.y -= _walk_weight * 0.16
			_aim_weapon(Vector3(-0.45 + _stride * 0.10, -0.23, 0.22))
		1:
			var sidestep: float = absf(_dodge_lean)
			_torso.rotation.z -= _dodge_lean * 0.18
			_torso.position.y -= sidestep * 0.065
			_rotate_arm(_right, _walk_arm(true).lerp(Vector3(0.68, 0.13, 0.45), sidestep))
			_aim_weapon(Vector3(0.94 + _stride * 0.10 + sidestep * 0.46, -0.24 - _dodge_lean * 0.86, 0.32))
		2:
			_torso.rotation.y += _stride * 0.18
			_rotate_arm(_right, Vector3(0.16 + _stride * 0.24, -0.04, 0.27))
			_rotate_arm(_left, _walk_arm(false) * 0.72 + Vector3(0.08, 0, -0.12))
			_aim_weapon(Vector3(0.15 + _stride * 0.19, 0.05, 0.30 + _roll * 0.20))


func fit_floor_contact(edge: Vector3, direction: Vector3) -> bool:
	if not is_instance_valid(weapon) or not is_ancestor_of(weapon):
		return false
	var grip: Vector3 = weapon.global_position
	var point: Vector3 = grip + direction * 0.38
	var space := get_world_3d().direct_space_state
	var sample := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.15, point + Vector3.DOWN * 1.55, 1)
	var floor_hit: Dictionary = space.intersect_ray(sample)
	if floor_hit.is_empty() or (floor_hit.normal as Vector3).y < 0.65:
		return false
	var h: float = grip.y - (floor_hit.position as Vector3).y - 0.026
	var reach: float = (weapon.global_basis * edge).length()
	if h <= 0.0 or h > reach + 0.035:
		return false
	var horizontal: float = sqrt(maxf(reach * reach - h * h, 0.0))
	var along: Vector3 = direction * horizontal - Vector3.UP * minf(h, reach)
	var obstruction := PhysicsRayQueryParameters3D.create(grip, grip + along, 1)
	if not space.intersect_ray(obstruction).is_empty():
		return false
	var aim := Quaternion((weapon.global_basis * edge).normalized(), along.normalized())
	weapon.global_basis = Basis(aim) * weapon.global_basis
	var tip: Vector3 = weapon.to_global(edge)
	var confirm := PhysicsRayQueryParameters3D.create(tip + Vector3.UP * 0.075, tip + Vector3.DOWN * 0.07, 1)
	var below: Dictionary = space.intersect_ray(confirm)
	return not below.is_empty() and (below.normal as Vector3).y > 0.65 \
		and absf(tip.y - (below.position as Vector3).y) <= 0.055


func elite_pose(move_id: int, lift: float, impact: float, settle: float) -> void:
	_bracing = true
	var load: float = lift * (1.0 - impact) * (1.0 - settle)
	var strike: float = impact * (1.0 - settle)
	var lean := Vector3.ZERO
	var hand := Vector3.ZERO
	var off := Vector3(0.35, -0.08, -0.31)
	var tool := Vector3.ZERO
	var twist: float
	match move_id:
		0: # Axe above the shoulder, then down into the floor.
			twist = -0.68 * load + 0.48 * strike
			lean = Vector3(0.056 * load, -0.09 * load - 0.19 * strike, 0.09 * load - 0.21 * strike)
			hand = Vector3(2.34 * load + 0.78 * strike, -0.30 * load, 0.31 + 0.17 * load)
			off.x += 0.59 * load
			tool = Vector3(-0.48 - 2.39 * load + 1.33 * strike, -0.37 * load, 0.21)
		1: # Low recovery sweep.
			twist = -0.92 * load + 0.97 * strike
			lean = Vector3(0.08 * (load - strike), -0.11 * load - 0.16 * strike, -0.12 * strike)
			hand = Vector3(0.88 * load + 1.02 * strike, -0.92 * load + 0.96 * strike, 0.38 + 0.36 * load)
			tool = Vector3(1.13, -1.32 * load + 1.27 * strike, 0.26)
		2: # Hunter draws the hook back and shoots the shaft along the floor line.
			twist = 0.52 * load - 0.31 * strike
			lean = Vector3(0.08 * load, -0.10 * (load + strike), 0.10 * load - 0.23 * strike)
			hand = Vector3(0.46 * load + 1.44 * strike, 0.04, 0.34 - 0.22 * strike)
			off = Vector3(0.46 + 0.59 * strike, -0.18, -0.18 - 0.17 * load)
			tool = Vector3(1.19 + 0.33 * strike, -0.38 * load + 0.10 * strike, 0.22)
		3: # Warden swings the bell from the hip.
			twist = 0.56 * load - 0.85 * strike
			lean = Vector3(0.06 * (strike - load), -0.10 * (load + strike), -0.16 * strike)
			hand = Vector3(0.62 * load + 1.52 * strike, -0.69 * load + 0.89 * strike, 0.42)
			tool = Vector3(0.67 + 0.66 * strike, -0.95 * load + 0.76 * strike, 0.26)
		4: # Bell planted vertically before the shockwave.
			twist = -0.19 * load + 0.16 * strike
			lean = Vector3(0.02, -0.09 * load - 0.24 * strike, -0.15 * strike)
			hand = Vector3(2.49 * load + 0.82 * strike, -0.14, 0.36 + 0.18 * load)
			off.x += 0.82 * load
			tool = Vector3(-2.39 * load + 0.16 * strike, 0.13, 0.12)
	_pose_body(twist)
	_torso.position += lean
	_torso.rotation.x += 0.19 * load - 0.28 * strike
	_head.position += lean
	_head.rotation.y -= twist * 0.43
	_rotate_arm(_right, hand.lerp(_walk_arm(true), settle))
	_rotate_arm(_left, off.lerp(_walk_arm(false), settle))
	_right.position += lean
	_left.position += lean
	_left_step.step(0.0, strike, 0.49, lean.y, Vector3.FORWARD, 0.0, 1.0)
	_right_step.step(0.0, load, 0.32, lean.y, Vector3.BACK, 0.0, 1.0)
	_aim_weapon(tool.lerp(Vector3(0.17, 0.0, 0.27), settle))
	_apply_pose_blend()


func _aim_weapon(angle: Vector3) -> void:
	if is_instance_valid(weapon) and is_ancestor_of(weapon):
		weapon.global_basis = (get_parent() as Node3D).global_basis * Basis.from_euler(angle)
