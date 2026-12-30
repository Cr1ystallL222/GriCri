class_name SkeletonAttackPose
extends Node3D

signal foot_planted(at: Vector3)
signal crawl_pull_started

const Grip := preload("res://scenes/enemies/sword_grip.gd")
const Leg := preload("res://scenes/enemies/skeleton_leg.gd")
const Blade := preload("res://scenes/enemies/sword_motion.gd")
const SHOULDER_PIVOT: Vector3 = Vector3(0.0, 0.34, 0.0)
const BOW_ARM_ROTATION: Vector3 = Vector3(1.55, -0.16, 0.31)
const BOW_WRIST: Vector3 = Vector3(0.0, -0.335, -0.06)
const BOW_GRIP: Vector3 = Vector3(-0.014, -0.234, -0.276)
const WALK_CYCLE_DISTANCE: float = 1.72
const CRAWL_STRIDE: float = 0.46
const CRAWL_HAND_PLANT: float = 0.34
const WALK_BLEND_TIME: float = 0.23
const HIT_RISE_TIME: float = 0.045
const BOW_DRAW_START: float = 0.36

var _interrupted_bow := Basis.IDENTITY
var _interrupted_draw: float = 0.0
var _transition: Dictionary[int, Transform3D] = {}
var drag_stance: bool = false
var _bracing: bool = false
var _brace_planted: bool = false
var _recovery_planted: bool = false
var _grip: Grip
var _blade := Blade.new()
var reduced: bool = false
var _crawl: float = 0.0
var _crawl_distance: float = 0.0
var _hit_zone: StringName
var _walk_phase: float = 0.0
var _walk_weight: float = 0.0
var _stride: float = 0.0
var _sway: float = 0.0
var _roll: float = 0.0
var _bob: float = 0.0
var _recoil: Vector3 = Vector3.ZERO
var _recoil_start: Vector3 = Vector3.ZERO
var _recoil_target: Vector3 = Vector3.ZERO
var _hit_elapsed: float = 1.0
var _hit_duration: float = 0.20
var _head_recoil_scale: float = 1.0

var _idle_clock: float = randf() * 9.0
var _attention: float = 0.0
var _travel_axis: Vector3 = Vector3.FORWARD
var _turn_step: float = 0.0
var _stride_length: float = 0.86
var _burden: float = 1.0
var _limp: float = 0.0
var _glance: float = 0.0
var _last_heading: float = 0.0
var _idle_strength: float = 0.0
var _floor_tick: int = 0
var roar_intensity: float = 0.0
var _run_blend: float = 0.0
var _target_run_blend: float = 0.0
var _lateral_lean: float = 0.0
var _target_lateral_lean: float = 0.0
var _rush_blend: float = 0.0
var _target_rush_blend: float = 0.0
var _dodge_lean: float = 0.0
var _target_dodge_lean: float = 0.0
var _pose_blend_elapsed: float = 1.0
var _pose_blend_duration: float = 0.14

@onready var _right: Node3D = $ArmRight/Pose
@onready var _left: Node3D = $ArmLeft/Pose
@onready var _torso: Node3D = $Torso/Pose
@onready var _head: Node3D = $Head/Pose
@onready var _left_step: Leg = Leg.new($"../LegLeft")
@onready var _right_step: Leg = Leg.new($"../LegRight")
@onready var bow: ArcherBow = get_node_or_null("ArmLeft/Pose/Bow") as ArcherBow
@onready var _bow_elbow: Node3D = $ArmLeft/Pose/Model/arm/Elbow
@onready var _elbow: Node3D = $ArmRight/Pose/Model/arm/Elbow
@onready var _sword: Node3D = get_node_or_null("ArmRight/Pose/Sword") as Node3D


func _ready() -> void:
	_equip()
	_configure_gait()
	drag_stance = get_parent().get("drags_sword")
	if _sword != null:
		var steel: Node3D = _sword.get_child(0)
		var size: float = Blade.HEAVY_SCALE if drag_stance else 1.0
		steel.scale *= size
		steel.position += Blade.PIVOT * (1.0 - size) - Blade.GRIP_OFFSET * size
		_grip = Grip.new()
		_grip.fit(_elbow, _sword, Blade.hilt_frame(), Blade.PIVOT)
		locomotion()


func _equip() -> void:
	preload("res://scenes/enemies/skeleton_armor.gd").equip(self, bow != null)


func release_grip() -> void:
	if _grip != null:
		_grip.release()
		_grip = null


func _configure_gait() -> void:
	var harness: int = get_meta("harness")
	const Armor := preload("res://scenes/enemies/skeleton_armor.gd")
	if harness == Armor.Harness.PLATE or harness == Armor.Harness.GUARD:
		_burden = 1.22
	elif harness == Armor.Harness.PRISONER or harness == Armor.Harness.RELIC:
		_limp = 0.65 if get_meta("damage_pattern") % 2 == 0 else -0.65
	elif bow != null:
		_burden = 0.77
	_stride_length = WALK_CYCLE_DISTANCE * 0.5 * (0.93 if bow != null else 1.0)
	_last_heading = get_parent().rotation.y


func set_motion_feel(run_ratio: float, lateral_ratio: float, rushing: bool, dodge_side: float = 0.0, roar: float = 0.0) -> void:
	_target_run_blend = clampf(run_ratio, 0.0, 1.0)
	_target_lateral_lean = clampf(lateral_ratio, -1.0, 1.0)
	_target_rush_blend = 1.0 if rushing else 0.0
	_target_dodge_lean = clampf(dodge_side, -1.0, 1.0)
	roar_intensity = clampf(roar, 0.0, 1.0)


func begin_pose_blend(duration: float = 0.14) -> void:
	capture_upper_body()
	_pose_blend_elapsed = 0.0
	_pose_blend_duration = maxf(0.04, duration)


func _apply_pose_blend() -> void:
	if _pose_blend_elapsed < _pose_blend_duration and not _transition.is_empty():
		_blend_upper_body(smoothstep(0.0, _pose_blend_duration, _pose_blend_elapsed))


func steer(delta: float, movement: Vector3, focus: Node3D) -> void:
	var actor: Node3D = get_parent()
	var turn: float = angle_difference(_last_heading, actor.rotation.y)
	_last_heading = actor.rotation.y
	_turn_step = minf(0.055, absf(turn) * 0.23)
	var direction: Vector3 = actor.global_basis.inverse() * movement
	direction.y = 0.0
	if direction.length_squared() < 0.000001 and _turn_step > 0.001:
		_travel_axis = Vector3.RIGHT * signf(turn)
	elif direction.length_squared() > 0.000001:
		_travel_axis = _travel_axis.lerp(direction.normalized(), 1.0 - exp(-16.0 * delta))
	var goal: float = 0.0
	if is_instance_valid(focus):
		var gaze: Vector3 = actor.to_local(focus.global_position)
		goal = clampf(atan2(-gaze.x, -gaze.z), -0.72, 0.72)
	_attention = lerp_angle(_attention, goal, 1.0 - exp(-9.0 * delta))
	_floor_tick += 1
	if not reduced and _floor_tick % 3 == 0:
		_left_step.sample_ground()
		_right_step.sample_ground()


func emerge(progress: float, mode: int = 0, origin: Vector3 = Vector3.ZERO) -> void:
	var rise: float = smoothstep(0.0, 0.96, progress)
	var brace: float = 1.0 - smoothstep(0.46, 1.0, progress)
	var loose: float = 1.0 - smoothstep(0.04, 0.88, progress)
	var left_pitch: float = lerpf(2.62, 0.82, smoothstep(0.22, 0.62, progress))
	var reach: float = smoothstep(0.06, 0.33, progress)
	var right_pitch: float = lerpf(lerpf(1.38, 2.45, reach), 0.97, smoothstep(0.35, 0.74, progress))
	var tilt: float = -0.53 * brace
	position = Vector3.UP * lerpf(-1.96, 0.0, rise)
	match mode:
		1: # Kneel with one foot ahead, the other trailing behind the pelvis.
			position.y = -0.45 * brace
			left_pitch = 0.74
			right_pitch = 0.17
			_left_step.step(0.0, brace, 0.53, position.y, Vector3.FORWARD, 0.0, 1.0)
			_right_step.step(0.0, brace, 0.73, position.y, Vector3.BACK, 0.0, 1.0)
		2, 3: # A heap of loose bones, or an intact prone body.
			position.y = -0.74 * loose
			tilt = -1.49 * loose
			left_pitch = lerpf(0.74, -1.43, loose)
			right_pitch = lerpf(0.96, -1.52, loose)
			_left_step.step(0.0, loose, 1.59, position.y, Vector3.BACK, 0.0, 1.0)
			_right_step.step(0.0, loose, 1.51, position.y, Vector3.BACK, 0.0, 1.0)
		4: # Haul over the sarcophagus rim, then drop to the free floor marker.
			var slide: float = smoothstep(0.32, 0.84, progress)
			position = origin * (1.0 - slide)
			position.y += lerpf(-1.47, 0.14, smoothstep(0.0, 0.54, progress)) * (1.0 - slide)
			position.y -= 0.13 * sin(PI * smoothstep(0.76, 1.0, progress))
	if mode == 0 or mode == 4:
		_left_step.emerge(position, -0.54 * brace)
		_right_step.emerge(position, 0.28 * brace)
	_rotate_arm(_left, _walk_arm(false).lerp(Vector3(left_pitch, -0.12, -0.20), brace), 1.0 - brace)
	_rotate_arm(_right, _walk_arm(true).lerp(Vector3(right_pitch, 0.16, 0.18), brace), 1.0 - brace)
	_pose_body(0.0)
	_fold_spine(tilt)
	if mode == 2:
		_left.position += Vector3(-0.43, 0.02, 0.19) * loose
		_right.position += Vector3(0.37, 0.0, -0.21) * loose
		_head.position += Vector3(0.26, 0.0, -0.16) * loose
	if bow != null:
		_align_bow(0.0)
		bow.visible = progress >= 0.64
	elif _sword != null:
		_sword.visible = progress >= 0.64


func _fold_spine(tilt: float) -> void:
	# Solve all upper-body pivots around the same hip instead of offsetting
	# meshes independently. Arm rotations remain relative to each shoulder.
	var fold := Basis(Vector3.RIGHT, tilt)
	var hip := Vector3(0, lerpf(0.96, 0.21, _crawl), 0)
	for part: Node3D in [_torso, _head, _left, _right]:
		var anchor: Vector3 = part.get_parent().position
		if part == _left or part == _right:
			anchor += SHOULDER_PIVOT
		part.position += hip + fold * (anchor - hip) - anchor
	_torso.rotation.x += tilt
	_head.rotation.x += tilt * 0.78


func buckle(amount: float) -> void:
	position.y = -0.45 * amount
	_left_step.step(0.0, amount, 0.72, position.y, Vector3.BACK, 0.0, 1.0)
	_right_step.step(0.0, amount, 0.76, position.y, Vector3.BACK, 0.0, 1.0)
	_pose_body(0.0)
	_rotate_arm(_left, Vector3(0.11, 0.0, -0.10))
	_rotate_arm(_right, Vector3(0.15, 0.0, 0.10))
	_fold_spine(-0.29 * amount)
	if bow != null:
		_align_bow(0.0)
	_blend_upper_body(smoothstep(0.0, 0.56, amount))


func advance_motion(delta: float, planar_distance: float) -> void:
	_idle_clock += delta
	_pose_blend_elapsed = minf(_pose_blend_elapsed + delta, _pose_blend_duration + 0.01)
	var smooth_k: float = 1.0 - exp(-11.0 * delta)
	_run_blend = lerpf(_run_blend, _target_run_blend, smooth_k)
	_lateral_lean = lerpf(_lateral_lean, _target_lateral_lean, smooth_k)
	_rush_blend = lerpf(_rush_blend, _target_rush_blend, 1.0 - exp(-9.5 * delta))
	_dodge_lean = lerpf(_dodge_lean, _target_dodge_lean, 1.0 - exp(-16.0 * delta))
	if _crawl > 0.0:
		# Use travel after collision, so turning or pushing against a wall
		# cannot trigger a new scrape.
		var old_distance: float = _crawl_distance
		var distance: float = old_distance + planar_distance
		var plant: float = CRAWL_STRIDE * CRAWL_HAND_PLANT
		_crawl_distance = fposmod(distance, CRAWL_STRIDE)
		if _crawl >= 0.75 and floori((distance - plant) / CRAWL_STRIDE) > floori((old_distance - plant) / CRAWL_STRIDE):
			crawl_pull_started.emit()
	planar_distance += maxf(0.0, _turn_step - planar_distance)
	_turn_step = 0.0
	var speed: float = planar_distance / maxf(delta, 0.001)
	var gait: float = clampf(speed / 1.35, 0.0, 1.0)
	_walk_weight = move_toward(_walk_weight, gait, delta / WALK_BLEND_TIME)
	var effective_stride: float = _stride_length * lerpf(1.0, 1.46, _run_blend)
	var advance: float = planar_distance * PI / effective_stride
	if speed < 0.05 and _walk_weight > 0.0:
		# Finish the airborne foot on stopping, without starting another step.
		var remaining: float = fposmod(PI * 0.5 - _walk_phase, PI)
		if remaining < PI - 0.001:
			advance = minf(remaining, delta * 15.0)
	var next_phase: float = _walk_phase + advance
	# The advancing foot plants at each extremum of the same leg swing.
	var previous_plant: int = floori((_walk_phase + PI * 0.5) / PI)
	var next_plant: int = floori((next_phase + PI * 0.5) / PI)
	_walk_phase = fposmod(next_phase, TAU)
	var plant_phase: float = fposmod(_walk_phase - PI * 0.5, TAU)
	_stride = sin(_walk_phase) * _walk_weight
	var stagger_wave: float = sin(_idle_clock * 1.95) * 0.65 + sin(_idle_clock * 3.15) * 0.35
	_sway = -sin(plant_phase) * (0.068 + 0.042 * _run_blend) * _walk_weight + stagger_wave * 0.028
	_roll = (-sin(plant_phase - 0.34) * (0.12 + 0.08 * _run_blend) * _walk_weight + 0.052 * stagger_wave) * _burden
	_roll += -_lateral_lean * 0.22 - _dodge_lean * 0.32
	# Weight settles just after contact. The unloaded shoulder trails the hip.
	var impact: float = pow(absf(cos(plant_phase - 0.36)), 2.6)
	var breath: float = sin(_idle_clock * 2.4) * 0.014 * (0.35 + 0.65 * _idle_strength)
	_bob = -(0.026 + (0.075 + 0.052 * _run_blend) * impact * _burden + 0.026 * _limp * _stride + 0.085 * absf(_dodge_lean)) * _walk_weight + breath
	_idle_strength = 1.0 - _walk_weight
	_glance = sin(_idle_clock * 1.18) * pow(maxf(0.0, sin(_idle_clock * 0.87)), 3.0) * _idle_strength
	if _crawl < 1.0 and (not reduced or _floor_tick % 2 == 0):
		_left_step.step(plant_phase, _walk_weight, effective_stride, _bob, _travel_axis, delta, 1.0 + _limp * 0.48, 0.0, _run_blend)
		_right_step.step(fposmod(plant_phase + PI, TAU), _walk_weight, effective_stride, _bob, _travel_axis, delta, 1.0 - _limp * 0.48, 0.0, _run_blend)
	if _crawl > 0.0:
		_left_step.drag(_crawl, sin(TAU * _crawl_distance / CRAWL_STRIDE))
		_right_step.drag(_crawl, -sin(TAU * _crawl_distance / CRAWL_STRIDE))
	if not _bracing and _crawl == 0.0 and next_plant != previous_plant and _walk_weight > 0.12:
		var foot: Leg = _left_step if next_plant % 2 == 1 else _right_step
		foot_planted.emit(foot.contact_point())

	if _hit_elapsed < _hit_duration:
		_hit_elapsed = minf(_hit_elapsed + delta, _hit_duration)
		if _hit_elapsed < HIT_RISE_TIME:
			_recoil = _recoil_start.lerp(_recoil_target, smoothstep(0.0, HIT_RISE_TIME, _hit_elapsed))
		else:
			_recoil = _recoil_target * (1.0 - smoothstep(HIT_RISE_TIME, _hit_duration, _hit_elapsed))


func lower_body(amount: float) -> void:
	_crawl = amount
	$Torso.position.y = 1.29 - amount * 0.86
	$Head.position.y = 1.78 - amount * 1.08
	$Head.position.z = -0.035 - amount * 0.34
	for side: String in ["Left", "Right"]:
		var shoulder: Node3D = get_node("Arm" + side)
		shoulder.position.y = 1.21 - amount * 0.94
		shoulder.position.z = -amount * 0.21
		var leg_zone: Node3D = get_node("Leg" + side)
		leg_zone.position.y = 0.52 - amount * 0.39
		leg_zone.position.z = 0.45 * amount
		leg_zone.rotation.x = -1.32 * amount


func _attached_parts() -> Array[Node3D]:
	var parts: Array[Node3D] = [_torso, _head, _left, _right]
	if is_instance_valid(_bow_elbow) and is_ancestor_of(_bow_elbow):
		parts.append(_bow_elbow)
	if is_instance_valid(_elbow) and is_ancestor_of(_elbow):
		parts.append(_elbow)
	if is_instance_valid(_sword) and is_ancestor_of(_sword):
		parts.append(_sword)
	return parts


func capture_upper_body() -> void:
	# A parry can interrupt any cut, including the instant before contact.
	# Snapshot local poses only. A severed arm may be freed during the blend.
	_transition.clear()
	if bow != null:
		_interrupted_bow = (_left.basis * bow.basis).orthonormalized()
		_interrupted_draw = bow.draw_amount
	for part: Node3D in _attached_parts():
		_transition[part.get_instance_id()] = part.transform


func _blend_upper_body(weight: float) -> void:
	if _transition.is_empty():
		return
	if weight >= 1.0:
		if bow != null:
			_align_bow(0.0)
			bow.set_draw(0.0, false)
		_transition.clear()
		return
	for part: Node3D in _attached_parts():
		var key: int = part.get_instance_id()
		if not _transition.has(key):
			continue
		var pivot := Vector3.ZERO
		if part == _left or part == _right:
			pivot = SHOULDER_PIVOT
		elif part == _sword:
			pivot = Blade.PIVOT
		var start: Transform3D = _transition[key]
		var anchor: Vector3 = (start * pivot).lerp(part.transform * pivot, weight)
		part.basis = start.basis.orthonormalized().slerp(part.basis.orthonormalized(), weight).orthonormalized()
		part.position = anchor - part.basis * pivot
	_seat_hilt()
	if bow != null:
		_align_bow(0.0, weight)
		bow.set_draw(_interrupted_draw * (1.0 - weight), false)


func stagger(progress: float) -> void:
	locomotion()
	var weight: float = 1.0 - smoothstep(0.55, 1.0, progress)
	var kick: float = sin(PI * smoothstep(0.0, 0.39, progress))
	_rotate_arm(_right, _walk_arm(true).lerp(Vector3(0.34 + 0.86 * kick, -0.61, 0.45), weight), 1.0 - weight)
	_fold_spine(-0.43 * weight + 0.54 * kick)
	_blend_upper_body(smoothstep(0.0, 0.20, progress))


func react_to_hit(direction: Vector2, heavy: bool, headshot: bool, zone: StringName = &"torso") -> void:
	_hit_zone = zone
	var push: Vector2 = direction.normalized() if not direction.is_zero_approx() else Vector2.DOWN
	var strength: float = 1.0 if heavy else 0.60
	_recoil_start = _recoil
	_recoil_target = Vector3(push.y * 0.34, -push.x * 0.17, -push.x * 0.32) * strength
	if zone == &"torso":
		_recoil_target.x -= 0.19 * strength
	elif zone in [&"leg_l", &"leg_r"]:
		_recoil_target.z += (0.25 if zone == &"leg_l" else -0.25) * strength
	_hit_elapsed = 0.0
	_hit_duration = 0.29 if heavy else 0.20
	_head_recoil_scale = 1.53 if headshot else 1.05


func locomotion() -> void:
	_bracing = false
	_rotate_arm(_right, _walk_arm(true), 1.0)
	_rotate_arm(_left, _walk_arm(false), 1.0)
	_pose_body(0.0)
	var settle: float = sin(_idle_clock * 1.03) * _idle_strength
	_torso.rotation.z += settle * 0.028
	_torso.position.x += settle * 0.014
	if drag_stance:
		_heavy_pose(0.0, 0.0, 0.0, 0.0)
	if _crawl > 0.0:
		_torso.rotation.x -= _crawl * 0.91
		var both_hands: bool = _left.get_parent().visible and _right.get_parent().visible
		var cycle: float = _crawl_distance / CRAWL_STRIDE
		var roll: float = sin(TAU * cycle) * _crawl
		_torso.rotation.z += 0.13 * roll
		_torso.position.y += 0.028 * absf(roll)
		_head.position.y += 0.035 * absf(roll)
		_pull_hand(_left, cycle)
		_pull_hand(_right, fposmod(cycle + (0.5 if both_hands else 0.0), 1.0))
	_head.rotation.y += _attention + _glance * 0.28
	_head.rotation.x -= _idle_strength * 0.10 + _glance * 0.065 - _rush_blend * 0.22
	_head.rotation.z += sin(_idle_clock * 1.7) * 0.055 * (0.4 + 0.6 * _idle_strength) - _lateral_lean * 0.14
	_head.position.x += settle * 0.018
	if bow != null:
		_align_bow(0.0)
		bow.set_draw(0.0, false)
	_apply_pose_blend()


func leap_stage_pose(stage: int, t: float, is_heavy: bool = false) -> void:
	_bracing = true
	var p: float = clampf(t, 0.0, 1.0)
	if stage == 0:
		# Стадия 0: глубокий присед-толчок на земле перед прыжком
		var c: float = smoothstep(0.0, 1.0, p)
		roar_intensity = 0.55 * c
		var sink: float = -0.32 * c
		_left_step.step(0.0, c, 0.52, sink, Vector3.FORWARD, 0.0, 1.0)
		_right_step.step(0.0, c, 0.44, sink, Vector3.BACK, 0.0, 1.0)
		_pose_body(-0.38 * c)
		var shift := Vector3(0.0, sink, 0.12 * c)
		_torso.position += shift
		_torso.rotation.x -= 0.42 * c
		_head.position += shift + Vector3(0.0, -0.04 * c, -0.07 * c)
		_head.rotation.x += 0.28 * c
		_rotate_arm(_left, Vector3(0.72 * c, -0.26 * c, -0.38 * c), 0.0)
		_rotate_arm(_right, Vector3(-0.35 * c, -0.38 * c, 0.34 * c), 0.0)
		_left.position += shift
		_right.position += shift
		if is_heavy:
			_blade.drag_arc(_sword, _right, self, 0.30 * c, 0.0, 0.0, 0.0)
		else:
			_blade.aim(_sword, _right, c, 0.0, 0.0)
			_seat_hilt()
	elif stage == 1:
		# Стадия 1: непрерывная фаза полёта — разгон вверх -> замах над головой -> резкое пикирование к земле!
		roar_intensity = 0.95
		_left_step.airborne(p, true)
		_right_step.airborne(p, false)
		var rise: float = smoothstep(0.0, 0.55, p)
		var plunge: float = smoothstep(0.58, 1.0, p)
		var twist: float = lerpf(-0.46, 0.48, plunge)
		_pose_body(twist)
		var shift := Vector3(0.0, 0.06 * sin(PI * p), -0.10 * rise - 0.18 * plunge)
		_torso.position += shift
		_torso.rotation.x += 0.24 * rise - 0.58 * plunge
		_head.position += shift
		_head.rotation.x += -0.18 * rise + 0.24 * plunge
		var r_arm: Vector3 = Vector3(lerpf(2.85, 1.15, plunge), lerpf(-0.24, 0.34, plunge), lerpf(0.32, 0.12, plunge))
		var l_arm: Vector3 = Vector3(lerpf(1.20, -0.45, plunge), -0.32, lerpf(-0.55, -0.38, plunge))
		_rotate_arm(_right, r_arm, 0.0)
		_rotate_arm(_left, l_arm, 0.0)
		_right.position += shift
		_left.position += shift
		if is_heavy:
			_blade.drag_arc(_sword, _right, self, 1.0, plunge * 0.85, 0.0, 0.0)
		else:
			_blade.aim(_sword, _right, 1.0, plunge * 0.85, plunge * 0.25)
			_seat_hilt()
	else:
		# Стадия 2: сочное приземление на ноги — глубокая амортизация коленей, пронос удара и упругий подъём в стойку!
		var absorb: float = smoothstep(0.0, 0.22, p)
		var stand_up: float = smoothstep(0.24, 1.0, p)
		var squash: float = (0.65 + 0.35 * absorb) * (1.0 - stand_up)
		roar_intensity = (1.0 - stand_up) * 0.45
		var sink: float = -0.34 * squash
		_left_step.step(0.0, squash, 0.60, sink, Vector3.FORWARD, 0.0, 1.0, 0.0, 0.0)
		_right_step.step(0.0, squash, 0.42, sink, Vector3.BACK, 0.0, 1.0, 0.0, 0.0)
		_pose_body(0.56 * squash)
		var shift := Vector3(0.04 * squash, sink, -0.24 * squash)
		_torso.position += shift
		_torso.rotation.x -= 0.50 * squash
		_head.position += shift + Vector3(0.0, -0.05 * squash, -0.10 * squash)
		_head.rotation.x += 0.14 * squash
		var r_arm: Vector3 = Vector3(lerpf(0.22, 0.26, stand_up), lerpf(0.52, 0.18, stand_up), lerpf(0.14, 0.10, stand_up))
		var l_arm: Vector3 = Vector3(lerpf(-0.42, 0.12, stand_up), -0.28, lerpf(-0.46, -0.18, stand_up))
		_rotate_arm(_right, r_arm, stand_up)
		_rotate_arm(_left, l_arm, stand_up)
		_right.position += shift
		_left.position += shift
		if is_heavy:
			_blade.drag_arc(_sword, _right, self, 1.0, 1.0, 1.0 - stand_up * 0.85, stand_up)
		else:
			_blade.aim(_sword, _right, 1.0 - stand_up, 1.0, 0.85 * (1.0 - stand_up))
			_seat_hilt()
	_apply_pose_blend()


func backdash_pose(t: float) -> void:
	# Резкий отскок назад после удара: оборонительный присед, клинок поперёк груди, амортизация приземления!
	_bracing = true
	var p: float = clampf(t, 0.0, 1.0)
	var hop: float = sin(PI * clampf(p * 1.15, 0.0, 1.0)) * (1.0 - smoothstep(0.66, 0.84, p))
	var land: float = smoothstep(0.64, 0.82, p) * (1.0 - smoothstep(0.84, 1.0, p))
	var guard_w: float = 1.0 - smoothstep(0.78, 1.0, p)
	roar_intensity = 0.0
	var sink: float = -0.16 * guard_w - 0.18 * land + 0.06 * hop
	if hop > 0.22:
		_left_step.step(PI * 1.35, 0.85, 0.65, sink, Vector3.BACK, 0.0, 1.2, 0.14 * hop, 0.8)
		_right_step.step(PI * 0.35, 0.85, 0.55, sink, Vector3.FORWARD, 0.0, 1.1, 0.10 * hop, 0.8)
	else:
		_left_step.step(0.0, maxf(0.4, land), 0.48, sink, Vector3.FORWARD, 0.0, 1.0)
		_right_step.step(0.0, maxf(0.4, land), 0.42, sink, Vector3.BACK, 0.0, 1.0)
	_pose_body(-0.22 * guard_w)
	var shift := Vector3(0.0, sink, 0.10 * hop - 0.08 * land)
	_torso.position += shift
	_torso.rotation.x -= 0.26 * guard_w + 0.18 * land
	_head.position += shift
	_head.rotation.x += 0.18 * guard_w
	_head.rotation.y += _attention
	_rotate_arm(_left, Vector3(0.85 * guard_w, -0.42 * guard_w, -0.35 * guard_w), 1.0 - guard_w)
	_rotate_arm(_right, Vector3(0.78 * guard_w, -0.58 * guard_w, 0.32 * guard_w), 1.0 - guard_w)
	_left.position += shift
	_right.position += shift
	if not drag_stance:
		_blade.direct_blade(_sword, _right, -0.62, guard_w, 0.42, false)
		_seat_hilt()
	_apply_pose_blend()


func crawl_pull_speed() -> float:
	var cycle: float = _crawl_distance / CRAWL_STRIDE
	return lerpf(1.0, 0.62 + 0.78 * smoothstep(0.16, 0.42, cycle) * (1.0 - smoothstep(0.82, 1.0, cycle)), _crawl)


func _pull_hand(arm: Node3D, cycle: float) -> void:
	var elbow: Node3D = _elbow if arm == _right else _bow_elbow
	if not arm.get_parent().visible or not is_instance_valid(elbow):
		return
	var recovery: float = smoothstep(0.0, CRAWL_HAND_PLANT, cycle)
	var pull: float = clampf((cycle - CRAWL_HAND_PLANT) / (1.0 - CRAWL_HAND_PLANT), 0.0, 1.0)
	var reach: float = recovery * (1.0 - pull)
	var lift: float = sin(PI * recovery) * 0.15
	var side: float = 1.0 if arm == _right else -1.0
	var shoulder: Vector3 = arm.transform * SHOULDER_PIVOT
	# Recover above the floor, then sweep back at ground height as the
	# actor advances. The two arm segments keep their original lengths.
	var wrist: Vector3 = shoulder + Vector3(0.10 * side, -0.51 + lift, -0.13 - 0.34 * reach)
	var offset: Vector3 = wrist - shoulder
	var direction: Vector3 = offset.normalized()
	var upper: float = SHOULDER_PIVOT.length()
	var lower: float = BOW_WRIST.length()
	var length: float = minf(offset.length(), upper + lower - 0.001)
	wrist = shoulder + direction * length
	var along: float = (upper * upper - lower * lower + length * length) / (2.0 * length)
	var pole: Vector3 = Vector3(side, 0.55, 0.5).slide(direction).normalized()
	var joint: Vector3 = shoulder + direction * along + pole * sqrt(maxf(0.0, upper * upper - along * along))
	var upper_basis := Basis(Quaternion(Vector3.DOWN, (joint - shoulder).normalized()))
	var lower_basis := Basis(Quaternion(BOW_WRIST.normalized(), (wrist - joint).normalized()))
	arm.basis = arm.basis.orthonormalized().slerp(upper_basis, _crawl).orthonormalized()
	arm.position = shoulder - arm.basis * SHOULDER_PIVOT
	elbow.basis = elbow.basis.orthonormalized().slerp(upper_basis.inverse() * lower_basis, _crawl).orthonormalized()


func close_attack_pose(wind: float, thrust: float, missing_left: bool, missing_right: bool) -> void:
	locomotion()
	# The intact arm pulls back before swiping. The other arm stays low to
	# brace the chest during a crawl. With both arms gone, lead with the jaw.
	var use_left: bool = missing_right and not missing_left
	var side: float = -1.0 if use_left else 1.0
	var arm: Node3D = _left if use_left else _right
	if not (missing_left and missing_right):
		var reach_pose := Vector3(1.53 + 0.61 * _crawl, 0.31 * side, -0.12 * side)
		var coil_pose := Vector3(0.45 + 0.32 * _crawl, -0.48 * side, 0.52 * side)
		if wind + thrust > 0.0:
			_rotate_arm(arm, arm.rotation.lerp(coil_pose, wind).lerp(reach_pose, thrust))
	var lunge: float = 0.32 if (missing_left and missing_right) or _crawl > 0.0 else 0.15
	var lean: float = lunge * thrust - (0.055 + _crawl * 0.085) * wind
	_torso.rotation.x += _crawl * (0.47 * wind - 0.22 * thrust)
	_head.position.y += _crawl * (0.17 * wind - 0.09 * thrust)
	_torso.position.z -= lean
	_head.position.z -= 1.35 * lean
	_head.rotation.x -= 0.27 * thrust
	_left.position.z -= lean
	_right.position.z -= lean


var _attack_variant: int = 0

func begin_attack(distance: float, lateral: float = 0.0) -> Blade.Timing:
	_brace_planted = false
	_recovery_planted = false
	_attack_variant = (_attack_variant + 1) % 3
	if not drag_stance and bow == null:
		return _blade.select_next(distance, lateral)
	return null


func sword_pose(timing: Blade.Timing, elapsed: float) -> void:
	# Полная кинетическая цепь удара всем телом: шаг-выпад -> контр-разворот корпуса ->
	# глубокое сгибание локтя за спину -> взрывной разгиб плеча+локтя по рубящей диагонали -> довод!
	var coil: float = smoothstep(-timing.windup - timing.hold, -timing.hold, elapsed)
	var hold_tremor: float = sin(_idle_clock * 32.0) * 0.024 * coil if (elapsed < 0.0 and elapsed > -timing.hold) else 0.0
	var recovery: float = smoothstep(timing.contact + timing.active, timing.contact + timing.recovery, elapsed)
	var weight: float = coil * (1.0 - recovery)
	var jab: bool = timing == Blade.THRUST
	var raw_strike: float = clampf(elapsed / maxf(timing.contact, 0.02), 0.0, 1.0)
	var strike: float = pow(raw_strike, 2.35)
	var extension: float = strike * (1.0 - smoothstep(timing.contact + timing.active, timing.contact + 0.44, elapsed))
	var follow: float = smoothstep(timing.contact * 0.85, timing.contact + timing.active, elapsed) * (1.0 - recovery)
	var angle: float = Blade.sweep_angle(elapsed)
	_sword_footwork(timing, elapsed, weight, extension)

	# 3 живых стиля удара: 0 = диагональ справа-сверху, 1 = обратная диагональ снизу-слева, 2 = мощный рубящий сверху!
	var v: int = _attack_variant
	var dir_sign: float = -1.0 if v == 1 else 1.0
	var twist: float
	if jab:
		twist = lerpf(-0.58, 0.62, extension)
	elif v == 2:
		twist = lerpf(-0.34, 0.42, extension)
	else:
		twist = lerpf(-0.92 * dir_sign, 0.96 * dir_sign, strike) * (1.0 - recovery * 0.3)

	_pose_body(twist * weight + hold_tremor)
	var reach: float = (0.34 * extension - 0.18) if jab else (0.24 * strike - 0.12 * (1.0 - strike))
	var drop_y: float = -0.14 - 0.14 * extension
	var shift := Vector3(0.09 * twist, drop_y, -reach) * weight
	_torso.position += shift
	# Глубокий прогиб спины в замахе и жёсткий наклон-вложение веса в момент удара!
	_torso.rotation.x += weight * (0.24 * (1.0 - strike) - 0.42 * extension)
	_torso.rotation.z += weight * (-0.22 * dir_sign * (1.0 - strike) + 0.24 * dir_sign * extension)
	_head.position += shift + Vector3(0.0, -0.03 * extension, -0.08 * extension) * weight
	_head.rotation.y -= twist * weight * 0.48
	_head.rotation.x += weight * (0.14 * (1.0 - strike) - 0.20 * extension)

	# Свободная левая рука сгибается в локте и работает мощным противовесом!
	var off_arm := Vector3(0.88 - 1.38 * extension, -0.35 + 0.55 * extension, -0.45 - 0.32 * extension)
	_rotate_arm(_left, _walk_arm(false).lerp(off_arm, weight), 1.0 - weight)
	_left.position += shift
	if is_instance_valid(_bow_elbow):
		_bow_elbow.rotation.x = lerpf(_bow_elbow.rotation.x, lerpf(1.25, 0.45, extension), weight)

	# Правое плечо + динамическое сгибание/разгиб локтя по настоящей дуге!
	var shoulder: Vector3
	var elbow_bend: float
	if jab:
		shoulder = Vector3(lerpf(-0.98, 1.36, extension) + hold_tremor, lerpf(-0.22, 0.34, extension), lerpf(0.28, 0.06, extension))
		elbow_bend = lerpf(2.35, 0.16, extension)
	elif v == 2:
		# Рубящий сверху из-за головы с резким выпрямлением локтя
		shoulder = Vector3(lerpf(2.65, 0.32, strike) + hold_tremor, lerpf(-0.28, 0.38, strike), lerpf(0.32, -0.14, strike))
		elbow_bend = lerpf(1.48, 0.12, strike) + follow * 0.38
	elif v == 1:
		# Обратный диагональный разрез снизу-слева вверх-направо
		shoulder = Vector3(lerpf(0.38, 1.72, strike) + hold_tremor, lerpf(0.95, -0.82, strike), lerpf(-0.34, 0.42, strike))
		elbow_bend = lerpf(1.55, 0.18, strike) + follow * 0.32
	else:
		# Классическая тяжёлая диагональ справа-сверху налево-вниз
		shoulder = Vector3(lerpf(2.05, 0.48, strike) + hold_tremor, lerpf(-0.96, 0.88, strike), lerpf(0.46, -0.28, strike))
		elbow_bend = lerpf(1.52, 0.15, strike) + follow * 0.35

	_rotate_arm(_right, _walk_arm(true).lerp(shoulder, weight), 1.0 - weight)
	_right.position += shift
	if is_instance_valid(_elbow):
		_elbow.rotation.x = lerpf(_elbow.rotation.x, elbow_bend, weight)

	var blade_yaw: float = 0.08 if jab else (lerpf(-0.95 * dir_sign, 1.15 * dir_sign, strike))
	var pitch: float = lerpf(0.36, 0.02, extension) if jab else lerpf(-0.28, 0.16, strike)
	_blade.direct_blade(_sword, _right, blade_yaw, weight, pitch, not jab)
	_seat_hilt()
	_apply_pose_blend()


func _sword_footwork(timing: Blade.Timing, elapsed: float, weight: float, extension: float) -> void:
	_bracing = true
	var jab: bool = timing == Blade.THRUST
	var plant_time: float = timing.contact if jab else -timing.hold
	var plant: float = smoothstep(plant_time - 0.23, plant_time, elapsed)
	var settle: float = smoothstep(timing.contact + 0.24, timing.contact + timing.recovery, elapsed)
	var lift: float = 0.11 * sin(PI * plant) + 0.065 * sin(PI * settle)
	var drop: float = -0.12 * weight - 0.11 * extension
	var stepping_in: bool = elapsed + timing.windup + timing.hold < 0.14
	var lead: Leg = _right_step if jab else _left_step
	var rear: Leg = _left_step if jab else _right_step
	var stride: float = 0.72 if jab else 0.56
	if stepping_in:
		return
	lead.step(0.0, plant * (1.0 - settle), stride, drop, Vector3.FORWARD, 0.0, 1.0, lift)
	rear.step(0.0, weight, 0.36, drop, Vector3.BACK, 0.0, 1.0)
	if elapsed >= plant_time and not _brace_planted:
		_brace_planted = true
		foot_planted.emit(lead.contact_point())


func blade_tip() -> Vector3:
	if not is_instance_valid(_sword) or not is_ancestor_of(_sword):
		return global_position
	return _sword.to_global(Blade.TIP)


func brace_sword(progress: float) -> void:
	_bracing = true
	var lift: float = smoothstep(0.17, 1.0, progress)
	_heavy_pose(lift, 0.0, 0.0, 0.0)
	_brace_step(progress, 0.0)
	if progress >= 0.43 and not _brace_planted:
		_brace_planted = true
		foot_planted.emit(_left_step.contact_point())
	_apply_pose_blend()


func overhead_cut(progress: float, contact: float) -> void:
	# Сокрушительное гравитационное падение массивного клинка/булавы + тяжёлый подъём!
	var strike: float = pow(clampf(progress / contact, 0.0, 1.0), 2.45)
	var follow: float = 1.0 - pow(1.0 - smoothstep(contact, contact + 0.14, progress), 2.2)
	var recovery: float = smoothstep(contact + 0.22, 1.0, progress)
	_heavy_pose(1.0, strike, follow, recovery)
	_brace_step(1.0, recovery)
	if recovery >= 0.56 and not _recovery_planted:
		_recovery_planted = true
		foot_planted.emit(_right_step.contact_point())
	_apply_pose_blend()


func _brace_step(load_weight: float, recovery: float) -> void:
	var plant: float = smoothstep(0.0, 0.43, load_weight)
	var catch_up: float = smoothstep(0.0, 0.56, recovery)
	var drop: float = -0.17 * plant * (1.0 - recovery)
	_left_step.step(0.0, plant * (1.0 - recovery), 0.68, drop, Vector3.FORWARD, 0.0, 1.0, sin(PI * plant) * 0.12)
	_right_step.step(0.0, plant * (1.0 - catch_up), 0.42, drop, Vector3.BACK, 0.0, 1.0, sin(PI * catch_up) * 0.09)


func _heavy_pose(lift: float, strike: float, follow: float, recovery: float) -> void:
	var raised: float = lift * (1.0 - strike)
	var weight: float = 1.0 - recovery
	var drive: float = strike * weight
	var drop: float = follow * weight
	var effort: float = sin(PI * lift)
	# Напряжённая дрожь от веса огромного оружия в верхней точке замаха + рывок при подъёме с камня!
	var strain: float = sin(_idle_clock * 34.0) * 0.028 * raised * smoothstep(0.55, 1.0, lift)
	var haul_dip: float = sin(PI * recovery) * 0.11
	_pose_body(-0.22 - 0.52 * raised + 0.72 * drive + strain)
	var sink: float = 0.11 + 0.15 * effort - 0.07 * raised + 0.22 * drop + haul_dip
	var shift := Vector3(0.06 * raised - 0.04 * drop, -sink, -0.06 + 0.16 * raised - 0.32 * drive)
	_torso.position += shift
	_torso.rotation.x += -0.22 + 0.46 * raised - 0.52 * drop - haul_dip * 0.8
	_torso.rotation.z += 0.16 * raised - 0.18 * drop + strain
	_head.position += shift + Vector3.FORWARD * (0.10 + 0.14 * drop)
	_head.rotation.x += 0.22 * raised - 0.24 * drop
	_rotate_arm(_left, Vector3(0.45 + 0.92 * raised - 0.88 * drive, -0.18 * raised, -0.28 - 0.36 * drive))
	_left.position += shift
	var pitch: float = -0.51 + 3.48 * raised + 2.02 * drive - 0.68 * drop + strain
	var spread: float = 0.19 + 0.44 * sin(PI * recovery)
	_rotate_arm(_right, Vector3(pitch, 0.28 * drive, spread))
	if lift > 0.0 and strike < 1.0:
		var anchor: Vector3 = _right.transform * SHOULDER_PIVOT
		var backswing := Basis.from_euler(Vector3(-0.51 - 2.88 * lift, 0, 0.17 + 0.38 * effort))
		_right.basis = backswing.slerp(_right.basis, maxf(smoothstep(0.74, 1.0, lift), strike)).orthonormalized()
		_right.position = anchor - _right.basis * SHOULDER_PIVOT
	_right.position += shift
	_blade.drag_arc(_sword, _right, self, lift, strike, follow, recovery)


func wind_up(progress: float) -> void:
	if bow == null:
		_bracing = true
		var coil: float = _blade.wind_weight(progress)
		var strain: float = sin(_idle_clock * 30.0) * 0.020 * smoothstep(0.60, 1.0, progress)
		var is_high: bool = _blade.cut in [Blade.Cut.OVERHEAD, Blade.Cut.CLEAVE, Blade.Cut.DIAGONAL]
		# Полная работа ног и корпуса при замахе (больше никаких деревянных прямых ног!)
		var sink: float = -0.15 * coil
		_left_step.step(0.0, coil, 0.48, sink, Vector3.FORWARD, 0.0, 1.0, sin(PI * coil) * 0.07)
		_right_step.step(0.0, coil, 0.32, sink, Vector3.BACK, 0.0, 1.0)
		_pose_body(_blade.twist() * 1.25 * coil + strain)
		var shift := Vector3(0.05 * _blade.twist() * coil, sink, 0.11 * coil)
		_torso.position += shift
		_torso.rotation.x += (0.24 if is_high else 0.10) * coil
		_torso.rotation.z += -0.16 * signf(_blade.twist()) * coil
		_head.position += shift
		_head.rotation.y -= _blade.twist() * 0.55 * coil
		_rotate_arm(_right, _walk_arm(true).lerp(Blade.WIND[_blade.cut] + Vector3(strain, 0.0, 0.14), coil), 1.0 - coil)
		_rotate_arm(_left, _walk_arm(false).lerp(Vector3(0.72, -0.25, -0.32), coil), 1.0 - coil)
		_right.position += shift
		_left.position += shift
		_blade.aim(_sword, _right, coil, 0.0, 0.0)
		_seat_hilt()
		_apply_pose_blend()
	else:
		var lift: float = smoothstep(0.0, BOW_DRAW_START, progress)
		var draw: float = smoothstep(BOW_DRAW_START, 1.0, progress)
		var reach: float = smoothstep(0.0, 0.18, progress)
		var transfer: float = smoothstep(0.18, BOW_DRAW_START, progress)
		_pose_archer(lift, draw, reach, transfer)
		bow.set_draw(draw, progress >= 0.18)
		if progress >= 0.18 and progress < BOW_DRAW_START and is_instance_valid(_elbow):
			var hand: Vector3 = _elbow.to_global(BOW_WRIST)
			var direction: Vector3 = Vector3.DOWN.slerp(bow.global_basis * Vector3.FORWARD, transfer)
			bow.arrow_tip.global_position = hand + direction * ArcherBow.ARROW_LENGTH
			bow.arrow_tip.global_basis = Basis(Quaternion(bow.global_basis * Vector3.FORWARD, direction)) * bow.global_basis


func swing(progress: float, contact_progress: float) -> void:
	if bow != null:
		var settle: float = 1.0 - smoothstep(0.10, 0.92, progress)
		var loose: float = 1.0 - smoothstep(0.0, 0.17, progress)
		var kick: float = sin(PI * clampf(progress / 0.22, 0.0, 1.0)) * 0.16
		_pose_archer(settle, 1.0, settle, 1.0)
		_torso.rotation.x += kick
		_left.rotation.x += kick * 1.4
		bow.set_draw(loose, false)
		return

	_bracing = true
	# Взрывной хлыст-ускорение к моменту удара + глубокий пронос и тяжёлый возврат!
	var raw_imp: float = clampf(progress / maxf(contact_progress, 0.02), 0.0, 1.0)
	var impact: float = pow(raw_imp, 2.35)
	var carry: float = smoothstep(contact_progress, 0.64, progress)
	var recover: float = smoothstep(0.62 if _blade.cut == Blade.Cut.CLEAVE else 0.50, 1.0, progress)
	var active_w: float = 1.0 - recover
	var sink: float = -(0.14 + 0.10 * impact) * active_w
	_left_step.step(0.0, active_w, 0.64, sink, Vector3.FORWARD, 0.0, 1.0)
	_right_step.step(0.0, active_w, 0.38, sink, Vector3.BACK, 0.0, 1.0)
	var angle: Vector3 = Blade.WIND[_blade.cut].lerp(Blade.STRIKE[_blade.cut], impact)
	angle = angle.lerp(Blade.FINISH[_blade.cut], carry).lerp(_walk_arm(true), recover)
	var twist_now: float = _blade.twist() * (1.25 - 2.35 * impact - 0.28 * carry) * active_w
	_pose_body(twist_now)
	var lean: float = (0.24 if _blade.cut == Blade.Cut.THRUST else 0.18) * impact * active_w - 0.08 * (1.0 - impact) * active_w
	var shift := Vector3(0.06 * twist_now, sink, -lean)
	_torso.position += shift
	_torso.rotation.x += (0.20 * (1.0 - impact) - 0.38 * impact - 0.10 * carry) * active_w
	_torso.rotation.z += 0.18 * signf(_blade.twist()) * (impact - 0.5) * active_w
	_head.position += shift + Vector3(0.0, -0.02 * impact * active_w, -0.05 * impact * active_w)
	_head.rotation.y -= twist_now * 0.45
	_rotate_arm(_right, angle, recover)
	var off_strike := Vector3(0.72 - 1.38 * impact, -0.22, -0.34 - 0.32 * impact)
	_rotate_arm(_left, off_strike.lerp(_walk_arm(false), recover), recover)
	_right.position += shift
	_left.position += shift
	_blade.aim(_sword, _right, active_w, impact, carry)
	_seat_hilt()
	_apply_pose_blend()


func _pose_archer(lift: float, draw: float, reach: float, transfer: float) -> void:
	var tension_shake: float = sin(_idle_clock * 28.0) * 0.014 * draw
	_rotate_arm(_left, _walk_arm(false).lerp(BOW_ARM_ROTATION + Vector3(tension_shake, 0.0, 0.0), lift))
	_left.position += Vector3(0.0, -0.048, -0.056) * lift
	_rotate_arm(_right, _walk_arm(true))
	_align_bow(lift)
	_pose_body(-0.28 * lift - 0.10 * draw)
	_torso.rotation.x += 0.12 * draw
	if is_instance_valid(_elbow) and _right.get_parent().visible:
		_draw_string(reach, draw, transfer)


func _draw_string(lift: float, draw: float, transfer: float) -> void:
	# Solve the drawing arm in shoulder space, keeping the elbow out to the side.
	var grip: Vector3 = _right.get_parent().to_local(bow.to_global(bow.nock_position(draw)))
	if transfer < 1.0:
		var quiver: Vector3 = _torso.to_global(Vector3(0.25, 0.626, 0.18))
		grip = _right.get_parent().to_local(quiver).lerp(grip, transfer)
		grip.y += sin(transfer * PI) * 0.15
	var shoulder: Vector3 = _right.transform * SHOULDER_PIVOT
	var reach: Vector3 = grip - shoulder
	var axis: Vector3 = reach.normalized()
	var upper: float = SHOULDER_PIVOT.length()
	var lower: float = BOW_WRIST.length()
	var distance: float = minf(reach.length(), upper + lower)
	var along: float = (upper * upper - lower * lower + distance * distance) / (2.0 * maxf(distance, 0.001))
	var bend: Vector3 = Vector3(0.8, -0.23, 0.7).slide(axis).normalized()
	var joint: Vector3 = grip - axis * (distance - along) + bend * sqrt(maxf(0.0, upper * upper - along * along))
	var root: Vector3 = grip - axis * distance
	var upper_basis := Basis(Quaternion(Vector3.DOWN, (joint - root).normalized()))
	var lower_basis := Basis(Quaternion(BOW_WRIST.normalized(), (grip - joint).normalized()))
	_right.basis = _right.basis.orthonormalized().slerp(upper_basis, lift).orthonormalized()
	_right.position = shoulder.lerp(root, lift) - _right.basis * SHOULDER_PIVOT
	_elbow.basis = _elbow.basis.orthonormalized().slerp(upper_basis.inverse() * lower_basis, lift).orthonormalized()


func _walk_arm(right: bool) -> Vector3:
	if _grip != null and not drag_stance:
		# Живой боевой хват: на шаге клинок дышит и пружинит, на рывке уходит в хищный замах-бросок!
		var breathe: float = sin(_idle_clock * 2.35) * 0.045
		if right:
			var rush_pitch: float = lerpf(0.24 + (0.14 + 0.18 * _run_blend) * _stride, -0.34 + 0.24 * _stride, _rush_blend)
			var rush_yaw: float = lerpf(0.20 + 0.08 * _lateral_lean, -0.42, _rush_blend)
			var rush_roll: float = lerpf(0.11 + _roll * 0.34, 0.36 + _roll * 0.25, _rush_blend)
			return Vector3(rush_pitch + breathe, rush_yaw, rush_roll)
		var off_swing: float = -(0.24 + 0.46 * _run_blend) * _stride + _rush_blend * 0.48
		return Vector3(0.12 + off_swing - breathe, -0.34 - 0.14 * _rush_blend, -0.18 - 0.20 * _rush_blend + _roll * 0.42)
	var side: float = 1.0 if right else -1.0
	var amplitude: float = (0.18 if bow != null else 0.32) + 0.36 * _run_blend
	var carry: float = (0.04 if right or bow != null else -0.06) + 0.22 * _rush_blend * (0.0 if right else 1.0)
	return Vector3(carry + _stride * amplitude * side + _idle_strength * sin(_idle_clock * 1.9 + side) * 0.065, -0.12 * side * _rush_blend, side * (0.085 + 0.14 * _rush_blend) + _roll * 0.52)


func _pose_body(yaw: float) -> void:
	var breath_x: float = sin(_idle_clock * 2.4) * 0.032 * (0.35 + 0.65 * _idle_strength)
	var forward_lean: float = -0.06 - _walk_weight * (0.16 + 0.14 * _run_blend) - _rush_blend * 0.24 - absf(_dodge_lean) * 0.18
	var shift: Vector3 = Vector3(
		_sway - _recoil.z * 0.22 + _dodge_lean * 0.12,
		_bob - _rush_blend * 0.075,
		_recoil.x * 0.22 - (0.045 + 0.065 * _run_blend + 0.06 * _rush_blend) * _walk_weight
	)
	_torso.position = shift
	_torso.rotation = Vector3(forward_lean + breath_x, yaw - _stride * (0.18 + 0.16 * _run_blend) + _lateral_lean * 0.14, _roll) + _recoil
	_head.position = shift + Vector3(-_roll * 0.24, -0.016 * _walk_weight + breath_x * 0.25, -0.015 - (0.055 + 0.065 * _rush_blend) * _walk_weight)
	_head.rotation = Vector3(-0.04 + _bob * 0.72 - forward_lean * 0.45, _stride * 0.075, _roll * 0.48) + _recoil * _head_recoil_scale


func _rotate_arm(arm: Node3D, angle: Vector3, guard: float = 0.0) -> void:
	var struck: bool = (_hit_zone == &"arm_l" and arm == _left) or (_hit_zone == &"arm_r" and arm == _right)
	arm.rotation = angle + _recoil * (2.1 if struck else 0.50)
	arm.position = SHOULDER_PIVOT - arm.basis * SHOULDER_PIVOT
	var side: float = 1.0 if arm == _right else -1.0
	arm.position += Vector3(_sway, _bob + side * _roll * 0.26, -0.065 * _walk_weight)
	# Relax the forearm between attacks. Keep weapons aligned with their grips.
	var elbow: Node3D = _elbow if arm == _right else _bow_elbow
	if not is_instance_valid(elbow) or not arm.get_parent().visible:
		return
	var bend: float = (0.28 + side * _stride * 0.085) * (1.0 - smoothstep(0.27, 1.15, angle.x))
	if _grip != null and not drag_stance:
		bend = lerpf(bend, 1.13 - _stride * 0.05 if arm == _right else 1.02, guard)
	elbow.rotation = Vector3(bend, 0.0, 0.0)
	if arm == _right and is_instance_valid(_sword) and _right.is_ancestor_of(_sword):
		_sword.position = Vector3.ZERO
		_sword.rotation = Vector3(bend, 0.0, 0.0)
		if not drag_stance:
			_point_guard()
		_seat_hilt()


func _point_guard() -> void:
	var pitch: float = lerpf(0.64 + 0.08 * _stride + 0.045 * sin(_idle_clock * 2.1), -0.32 + 0.12 * _stride, _rush_blend)
	var yaw: float = lerpf(0.245 + 0.065 * _roll, -0.68, _rush_blend)
	_blade.direct_blade(_sword, _right, yaw, 1.0, pitch)


func _seat_hilt() -> void:
	if _grip == null or not is_instance_valid(_elbow):
		return
	# Seat the heel of the palm at the wrist, leaving the pommel clear
	# of the forearm even when the point extends straight into a thrust.
	var wrist: Vector3 = _elbow.transform * Vector3(0, -0.285, -0.055)
	var heel: Vector3 = _grip.transform * Vector3(0, -0.022, 0.054)
	_sword.position = wrist - _sword.basis * heel


func _align_bow(lift: float, blend: float = 1.0) -> void:
	# Keep the bow in the hand as the arm rotates, with a slight cant while aiming.
	var cant := Basis(Vector3.BACK, lerpf(-0.85, -0.29, lift))
	var turn := Basis(Vector3.UP, 1.17 * (1.0 - lift))
	var target: Basis = cant * turn
	if blend < 1.0:
		target = _interrupted_bow.slerp(target, blend)
	bow.basis = _left.basis.inverse() * target
	var wrist: Vector3 = BOW_WRIST
	if is_instance_valid(_bow_elbow) and _left.get_parent().visible:
		wrist = _bow_elbow.transform * BOW_WRIST
	bow.position = wrist - bow.basis * BOW_GRIP
