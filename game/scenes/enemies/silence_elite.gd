extends BaseEnemy

enum Archetype { EXECUTIONER, HUNTER, WARDEN }
enum Move { CHOP, SWEEP, HOOK, BELL, TOLL }

const Pose := preload("res://scenes/enemies/silence_elite_pose.gd")
const BODY_RADII: Array[float] = [0.37, 0.27, 0.42]
const CHALK := preload("res://shaders/chalk_telegraph.gdshader")
const TOLL_RADIUS: float = 3.25

@export var archetype: Archetype = Archetype.EXECUTIONER

var _move: Move = Move.CHOP
var _axe_swings: int = 0
var _withdraw: float = 0.0
var _toll_cooldown: float = 3.4
var _ring: MeshInstance3D
var _ring_material: ShaderMaterial


func _ready() -> void:
	if archetype == Archetype.WARDEN:
		_build_warning()
	super._ready()
	var capsule := _body_shape.shape as CapsuleShape3D
	capsule.radius = BODY_RADII[archetype]
	_agent.radius = capsule.radius * scale.x
	_agent.height = capsule.height * scale.y


func _physics_process(delta: float) -> void:
	_toll_cooldown = maxf(0.0, _toll_cooldown - delta)
	super._physics_process(delta)
	if _withdraw > 0.0 and state == State.CHASE:
		_withdraw = maxf(0.0, _withdraw - delta)


func _chase_target() -> void:
	if _uses_close_attack() or _terminal != null or not is_instance_valid(target):
		super._chase_target()
		return
	var offset: Vector3 = target.global_position - global_position
	var flat := Vector3(offset.x, 0.0, offset.z)
	var distance: float = flat.length()
	if _withdraw > 0.0 and distance < 3.8 and _retreat(offset):
		return

	var wants_toll: bool = archetype == Archetype.WARDEN and _toll_cooldown <= 0.0
	var reach: float = TOLL_RADIUS - 0.35 if wants_toll else data.attack_range
	if distance <= reach and absf(offset.y) <= 1.45 and _has_attack_line():
		match archetype:
			Archetype.EXECUTIONER:
				_move = Move.CHOP if _axe_swings % 2 == 0 else Move.SWEEP
				_axe_swings += 1
			Archetype.HUNTER:
				_move = Move.HOOK
			Archetype.WARDEN:
				_move = Move.TOLL if wants_toll else Move.BELL
				if wants_toll:
					_toll_cooldown = 6.4
		_face(offset)
		_change_state(State.WINDUP)
		return

	if NavigationServer3D.map_get_iteration_id(_agent.get_navigation_map()) == 0:
		return
	if _agent.target_position.distance_squared_to(target.global_position) > 0.20 or _agent.is_navigation_finished():
		_agent.target_position = target.global_position
	if _agent.is_navigation_finished():
		return
	var step: Vector3 = _agent.get_next_path_position() - global_position
	step.y = 0.0
	step = step.normalized() if step.length_squared() > 0.001 else flat.normalized()
	if archetype == Archetype.HUNTER and distance < 6.0 and _has_attack_line():
		step = (step + step.cross(Vector3.UP) * _flank_side * 0.48).normalized()
	var pace: float = data.move_speed * move_speed_multiplier * (0.58 if _leg_pain > 0.0 else 1.0)
	var motion: Vector3 = (step + _compute_neighbor_separation() * 0.48).normalized() * pace
	_face(flat if distance < 4.5 else step)
	velocity.x = motion.x
	velocity.z = motion.z


func _try_start_post_attack_backdash() -> bool:
	if archetype == Archetype.HUNTER and not _uses_close_attack():
		_evade_side *= -1.0
		_withdraw = 0.43
	return false


func _tracks_target() -> bool:
	if _uses_close_attack():
		return super._tracks_target()
	return _elapsed < _windup_time() * (0.42 if _move == Move.TOLL else 0.69)


func _windup_time() -> float:
	if _uses_close_attack():
		return super._windup_time()
	match _move:
		Move.SWEEP: return 0.78
		Move.TOLL: return 1.16
		_: return data.windup_time


func _contact_time() -> float:
	if _uses_close_attack():
		return super._contact_time()
	match _move:
		Move.CHOP, Move.TOLL: return 0.24
		Move.HOOK: return 0.13
		_: return 0.19


func _attack_duration() -> float:
	if _uses_close_attack():
		return super._attack_duration()
	match _move:
		Move.CHOP: return 1.04
		Move.SWEEP: return 0.78
		Move.HOOK: return 0.57
		Move.TOLL: return 1.15
		_: return 0.81


func is_parryable() -> bool:
	if _uses_close_attack():
		return super.is_parryable()
	return _move != Move.TOLL and state == State.WINDUP \
		and _elapsed >= _windup_time() * 0.70 and _elapsed <= _windup_time()


func _change_state(next_state: State) -> void:
	super._change_state(next_state)
	if _ring != null and next_state != State.WINDUP:
		_ring.hide()
	if _uses_close_attack():
		return
	if next_state == State.WINDUP:
		var width: float = 1.45
		match _move:
			Move.HOOK: width = 0.68
			Move.CHOP: width = 0.88
			Move.SWEEP: width = 2.10
		_attack_shape.size = Vector3(width, 1.35, data.attack_range / scale.z)
		_hitbox.position.z = -_attack_shape.size.z * 0.5
		_hitbox.position.y = 0.86
		_hitbox.damage_data.is_heavy = archetype == Archetype.EXECUTIONER
		_hitbox.damage_data.amount = data.attack_damage * damage_multiplier * (0.80 if _move == Move.SWEEP else 1.0)
		_hitbox.damage_data.knockback_force = 3.0 if _move == Move.HOOK else 6.0
	if next_state == State.ATTACK:
		_combo_chain = 1
		_lunge_direction = Vector3.ZERO if _move == Move.TOLL else -global_basis.z


func _update_attack_pose() -> void:
	if _uses_close_attack() or state not in [State.WINDUP, State.ATTACK]:
		super._update_attack_pose()
		return
	var pose := _limbs as Pose
	if state == State.WINDUP:
		var progress: float = clampf(_elapsed / _windup_time(), 0.0, 1.0)
		var lifting: float = smoothstep(0.06, 0.76 if _move == Move.CHOP else 0.94, progress)
		pose.elite_pose(_move, lifting, 0.0, 0.0)
		if _move == Move.TOLL:
			_ring.show()
			_ring.global_position = global_position + Vector3.UP * 0.036
			_ring_material.set_shader_parameter("fill_progress", progress)
			_ring_material.set_shader_parameter("heat_mix", progress * 0.55)
		if not _windup_cued and progress >= 0.22:
			_windup_cued = true
			_sounds.play_windup(false)
	else:
		var contact: float = _contact_time()
		var impact: float = pow(clampf(_elapsed / contact, 0.0, 1.0), 1.8)
		var recovery: float = smoothstep(contact + 0.09, _attack_duration(), _elapsed)
		pose.elite_pose(_move, 1.0, impact, recovery)


func _commit_attack() -> void:
	if _move != Move.TOLL or _uses_close_attack():
		super._commit_attack()
		return
	_attack_committed = true
	_sounds.play_gear(SkeletonCombatAudio.LAND, -4.5)
	_spawn_dust.restart()
	_spawn_dust.emitting = true
	if not is_instance_valid(target):
		return
	var offset: Vector3 = target.global_position - global_position
	if Vector2(offset.x, offset.z).length() > TOLL_RADIUS or absf(offset.y) > 0.72 or not _has_attack_line():
		return
	var receiver := target.get_node_or_null("PlayerHurtbox") as HurtboxComponent
	if receiver == null:
		return
	var pulse := DamageData.new()
	pulse.amount = data.attack_damage * damage_multiplier * 0.85
	pulse.source = self
	pulse.knockback_force = 9.0
	pulse.hit_point = receiver.global_position
	pulse.hit_normal = -offset.normalized()
	receiver.receive_hit(pulse)


func _configure_close_attack() -> void:
	super._configure_close_attack()
	_attack_shape.size.z /= scale.z
	_hitbox.position.z = -_attack_shape.size.z * 0.5
	_hitbox.damage_data.is_heavy = false


func _advance_injuries(delta: float) -> void:
	if _crawling and archetype == Archetype.WARDEN:
		(_body_shape.shape as CapsuleShape3D).radius = 0.40
	super._advance_injuries(delta)


func _drop_weapon() -> void:
	var tool: MeshInstance3D = (_limbs as Pose).weapon
	if not is_instance_valid(tool) or not is_ancestor_of(tool):
		return
	var bounds: AABB = tool.get_aabb()
	var body: RigidBody3D = SkeletonBoneEffects.scatter_part(get_parent_node_3d(), tool, global_position,
		bounds.size.max(Vector3.ONE * 0.10), -global_basis.z, bounds.get_center())
	SkeletonCombatAudio.watch_landing(body, true)


func _build_warning() -> void:
	_ring = MeshInstance3D.new()
	_ring.name = "BellWarning"
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * TOLL_RADIUS * 2.03
	_ring.mesh = plane
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_material = ShaderMaterial.new()
	_ring_material.shader = CHALK
	_ring_material.set_shader_parameter("chalk_color", Color("#d8c6a9"))
	_ring_material.set_shader_parameter("ember_tint", Color("#ae7a52"))
	_ring_material.set_shader_parameter("alpha_scale", 0.9)
	_ring.material_override = _ring_material
	add_child(_ring)
	_ring.top_level = true
	_ring.global_basis = Basis.IDENTITY
	_ring.hide()
