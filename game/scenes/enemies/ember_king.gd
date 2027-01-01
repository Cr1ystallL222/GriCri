class_name EmberKing
extends BaseEnemy

## Король Тлеющих Углей — полноценный агрессивный босс, которого невозможно
## бесконечно кайтить назад:
##  1. Прыжковый метеоритный удар (Blazing Leap Slam) с упреждением и AoE-взрывом.
##  2. Веер огненных ударных волн по земле (Molten Ground Wave Slash) на средней/дальней дистанции.
##  3. Мощный AoE-удар булавой о землю (Ember Ground Slam) + выпады вперёд в ближнем бою.
##  4. Переход во 2-ю фазу (<55% HP) с рёвом, огненной вспышкой и ускоренными сериями.

enum BossAction { NONE, LEAP_SLAM, FIRE_WAVE, ENRAGE_ROAR, EMBER_PILLARS }

const Pose := preload("res://scenes/enemies/ember_king_pose.gd")
const Meter := preload("res://scenes/ui/ember_king_meter.tscn")
const WaveScript := preload("res://scenes/enemies/ember_wave.gd")
const IntroCinematic := preload("res://scenes/player/boss_intro_cinematic.gd")
const CHALK_SHADER: Shader = preload("res://shaders/chalk_telegraph.gdshader")
const FIRE_SHADER: Shader = preload("res://shaders/ember_fire_wave.gdshader")
const MARK_SHADER: Shader = preload("res://shaders/ground_impact_mark.gdshader")

const RISE_TIME: float = 4.55
const BURST_RADIUS: float = 4.7
const BURST_WINDUP: float = 1.28

const LEAP_AIM_TIME: float = 0.22
const LEAP_TELEGRAPH: float = 0.62
const LEAP_FLIGHT: float = 0.60
const LEAP_RECOVER: float = 0.72
const LEAP_PEAK_HEIGHT: float = 2.85

const WAVE_WINDUP: float = 0.72
const WAVE_DURATION: float = 1.24
const ENRAGE_DURATION: float = 1.42
const PILLARS_CAST_TIME: float = 1.22
const PILLARS_ERUPT_DELAY: float = 0.78

var _burst: bool = false
var _strikes: int = 0
var _slam_fx_triggered: bool = false
var _normal_crater_done: bool = false

var _boss_action: BossAction = BossAction.NONE
var _action_time: float = 0.0
var _boss_leap_cd: float = 2.2
var _boss_wave_cd: float = 3.8
var _boss_pillars_cd: float = 5.4
var _boss_sprint_timer: float = 0.0
var _enraged: bool = false
var _enrage_nova_done: bool = false

var _leap_start: Vector3 = Vector3.ZERO
var _leap_target: Vector3 = Vector3.ZERO
var _leap_impact_done: bool = false
var _leap_takeoff_fx_done: bool = false
var _wave_fired: bool = false
var _wave_heading: Vector3 = Vector3.FORWARD
var _special_recover: float = 0.0
var _pillars_summoned: bool = false

var _burst_shape := CylinderShape3D.new()
var _ring: MeshInstance3D
var _wave: MeshInstance3D
var _wave_material := ShaderMaterial.new()
var _ring_material := ShaderMaterial.new()
var _meter: CanvasLayer
var _intro_cinematic: IntroCinematic
var _preplaced_intro: bool = false
var _throne_seat_pos: Vector3 = Vector3.ZERO
var _throne_stand_pos: Vector3 = Vector3.ZERO

@onready var _king: Pose = $Limbs
@onready var _hit_shape: CollisionShape3D = $Hitbox/CollisionShape3D


func _ready() -> void:
	super._ready()
	var stature: float = scale.y
	var body: CapsuleShape3D = _body_shape.shape as CapsuleShape3D
	body.radius = 0.43
	_body_shape.position.y = body.height * 0.5
	_agent.radius = body.radius * stature
	_agent.height = body.height * stature
	_burst_shape.radius = BURST_RADIUS / stature
	_burst_shape.height = 1.1 / stature
	for part: Node in _limbs.get_children():
		(part as HurtboxComponent).dismemberable = false
		var collider: CollisionShape3D = part.get_node("CollisionShape3D")
		var shape: BoxShape3D = collider.shape.duplicate() as BoxShape3D
		collider.shape = shape
		match (part as HurtboxComponent).limb_zone:
			&"torso":
				shape.size.x = 0.57
				shape.size.z = 0.44
			&"arm_l", &"arm_r":
				shape.size.x = 0.24
			&"leg_l", &"leg_r":
				shape.size.x = 0.23
	_build_ring()
	add_to_group(&"boss")
	_king.foot_planted.connect(_on_boss_foot_planted)
	_meter = Meter.instantiate() as CanvasLayer
	add_child(_meter)
	_health.health_changed.connect(_refresh_meter)
	_meter.hide()
	EventBus.player_died.connect(_meter.hide)
	_refresh_meter(_health.current_hp, _health.max_hp)


func wait_on_throne(stand_distance: float = 2.4) -> void:
	_preplaced_intro = true
	_throne_seat_pos = global_position
	var fwd: Vector3 = -global_basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.01:
		fwd = Vector3.BACK
	_throne_stand_pos = Vector3(_throne_seat_pos.x, 0.04, _throne_seat_pos.z) + fwd.normalized() * stand_distance
	set_physics_process(false)
	_start_emergence()


func awaken_from_throne(challenger: Node3D, health_scale: float, damage_scale: float) -> void:
	target = challenger
	health_multiplier = health_scale
	damage_multiplier = damage_scale
	_health.reset_health(data.max_hp * health_multiplier)
	_hitbox.damage_data.amount = data.attack_damage * damage_multiplier
	_play_intro()
	set_physics_process(true)


func _start_emergence() -> void:
	state = State.EMERGING
	_elapsed = 0.0
	for part: Node in _limbs.get_children():
		(part as HurtboxComponent).monitorable = false
	if is_instance_valid(target) and not _preplaced_intro:
		_face(target.global_position - global_position)
	_king.position.y = 0.0 if _preplaced_intro else -2.45
	if _preplaced_intro:
		_king.throne_awaken(0.0)
	else:
		_king.rise(0.0)
	_king.appearance.set_heat(0.32 if _preplaced_intro else 0.85)
	_play_intro()


func _play_intro() -> void:
	var scene: Node = get_tree().current_scene
	if not is_instance_valid(target) or scene == null or is_instance_valid(_intro_cinematic):
		return
	_intro_cinematic = IntroCinematic.new()
	scene.add_child(_intro_cinematic)
	_intro_cinematic.cinematic_finished.connect(_on_intro_cinematic_finished, CONNECT_ONE_SHOT)
	_intro_cinematic.play(self, target, not _preplaced_intro)


func _on_intro_cinematic_finished() -> void:
	if state != State.EMERGING:
		return
	if _preplaced_intro and _throne_stand_pos != Vector3.ZERO:
		global_position = _throne_stand_pos
	_king.position.y = 0.0
	_king.rise(1.0)
	for part: Node in _limbs.get_children():
		(part as HurtboxComponent).set_deferred(&"monitorable", true)
	_meter.visible = is_instance_valid(target)
	_change_state(State.CHASE if is_instance_valid(target) else State.IDLE)


func _advance_emergence() -> void:
	var progress: float = minf(_elapsed / RISE_TIME, 1.0)
	if is_instance_valid(_intro_cinematic):
		progress = _intro_cinematic.get_emerge_progress()
	if _preplaced_intro:
		var step_fwd: float = smoothstep(0.46, 0.82, progress)
		global_position = _throne_seat_pos.lerp(_throne_stand_pos, step_fwd)
		_king.position.y = 0.0
		_king.throne_awaken(progress)
		_king.appearance.set_heat(0.28 + 0.72 * smoothstep(0.18, 0.85, progress))
		_king.update_cloak(0.016, step_fwd * 0.6, 0.0, 0.0)
	else:
		var breach: float = smoothstep(0.04, 0.34, progress)
		_king.position.y = lerpf(-2.45, 0.0, breach)
		var rise: float = smoothstep(0.30, 0.96, progress)
		_king.rise(rise)
		_king.appearance.set_heat(0.35 + 0.65 * sin(clampf(progress, 0.0, 1.0) * PI))
		_king.roar_intensity = smoothstep(0.76, 0.88, progress) * (1.0 - smoothstep(0.92, 1.0, progress))
	if not _emergence_cued and progress >= 0.20:
		_emergence_cued = true
		_sounds.play_emergence()

	# Если синематик активен — он сам переведёт босса в бой в момент возврата камеры игроку
	if is_instance_valid(_intro_cinematic):
		return
	if progress < 1.0:
		return
	_on_intro_cinematic_finished()


func _physics_process(delta: float) -> void:
	_boss_leap_cd = maxf(0.0, _boss_leap_cd - delta)
	_boss_wave_cd = maxf(0.0, _boss_wave_cd - delta)
	_boss_pillars_cd = maxf(0.0, _boss_pillars_cd - delta)
	_special_recover = maxf(0.0, _special_recover - delta)
	if _boss_sprint_timer > 0.0:
		_boss_sprint_timer = maxf(0.0, _boss_sprint_timer - delta)

	if state == State.DEAD or state == State.EMERGING:
		super._physics_process(delta)
		return

	# Переход во 2-ю фазу (<55% HP) с яростным рёвом и огненной вспышкой!
	if not _enraged and _in_second_phase() and _boss_action == BossAction.NONE and state != State.STUNNED:
		_start_enrage_roar()

	# Специальные киношные действия босса (Прыжок, Веер огненных волн, Рёв 2-й фазы)
	if _boss_action != BossAction.NONE:
		_update_target_velocity(delta)
		_advance_boss_action(delta)
		return

	# Briefly hold position after a special so the player can punish it.
	if state == State.CHASE and _special_recover > 0.55:
		velocity = Vector3.ZERO
		_king.advance_motion(delta, 0.0)
		_king.update_cloak(delta, 0.12, 0.0, 0.0)
		return

	# Выбор спецспособности при погоне: если игрок держит дистанцию или отходит назад — босс ПЕРЕХВАТЫВАЕТ!
	if state == State.CHASE and _special_recover <= 0.0 and is_instance_valid(target):
		var to_player: Vector3 = target.global_position - global_position
		to_player.y = 0.0
		var dist: float = to_player.length()
		var kite_speed: float = to_player.normalized().dot(_target_velocity) if dist > 0.01 else 0.0
		var kiting: bool = kite_speed > 1.1
		if dist >= 4.2 and dist <= 16.5 or (kiting and dist >= 3.5):
			if _boss_leap_cd <= 0.0:
				_start_leap_slam()
				return
			elif _enraged and _boss_pillars_cd <= 0.0:
				_start_ember_pillars()
				return
			elif _boss_wave_cd <= 0.0:
				_start_fire_wave()
				return
			elif _boss_sprint_timer <= 0.0:
				_boss_sprint_timer = 1.65
		elif _enraged and dist < 4.2 and _boss_pillars_cd <= 0.0:
			_start_ember_pillars()
			return

	# В спринт-режиме босс бежит с горящей булавой и не отстаёт от игрока
	if _boss_sprint_timer > 0.0 and state == State.CHASE:
		_rush_timer = maxf(_rush_timer, 0.25)

	super._physics_process(delta)

	var horiz_spd: float = Vector2(velocity.x, velocity.z).length()
	var twist_imp: float = 1.0 if state == State.ATTACK else 0.0
	_king.update_cloak(delta, clampf(horiz_spd / 4.2, 0.0, 1.0), 0.0, twist_imp)

	if state == State.ATTACK and not _burst and not _normal_crater_done and _elapsed >= _contact_time():
		_normal_crater_done = true
		var fwd_hit: Vector3 = -global_basis.z
		fwd_hit.y = 0.0
		var hit_spot: Vector3 = global_position + fwd_hit.normalized() * 2.25
		_spawn_ground_mark(hit_spot, 1.45, 0.0, 10.5)
		_spawn_step_dust(hit_spot, 14, 1.6)

	if state in [State.WINDUP, State.ATTACK] and _burst:
		var landed: bool = state == State.ATTACK and _elapsed >= _contact_time()
		if landed and not _slam_fx_triggered:
			_slam_fx_triggered = true
			_trigger_slam_shockwave_fx(global_position, BURST_RADIUS)
			_spawn_ground_mark(global_position, BURST_RADIUS * 0.85, 0.0, 12.5)
			_spawn_ground_mark(global_position, BURST_RADIUS * 0.65, 1.0, 10.5)
		var fade: float = 1.0 - smoothstep(0.0, 0.36, _elapsed - _contact_time()) if landed else 1.0
		var charge: float = smoothstep(0.0, BURST_WINDUP, _elapsed) if state == State.WINDUP else 1.0
		_ring.visible = fade > 0.0
		_ring_material.set_shader_parameter("fill_progress", clampf(charge * 1.15, 0.05, 1.0))
		_ring_material.set_shader_parameter("heat_mix", 0.20 + charge * 0.45)
		_ring_material.set_shader_parameter("alpha_scale", (0.52 + charge * 0.30) * fade)
		var wave_progress: float = smoothstep(0.0, 0.28, _elapsed - _contact_time()) if landed else 0.0
		_wave.visible = landed and fade > 0.0
		_wave.scale = Vector3.ONE * lerpf(0.18, 1.10, wave_progress)
		_wave_material.set_shader_parameter("alpha_scale", 0.72 * fade)
		_wave_material.set_shader_parameter("heat_mix", 0.85)
		_king.appearance.set_heat(maxf(charge * fade, 0.55))
	else:
		_ring.hide()
		_wave.hide()
		_king.appearance.set_heat(0.85 if _boss_sprint_timer > 0.0 else (0.52 if _enraged else 0.16))


func _start_enrage_roar() -> void:
	_enraged = true
	_enrage_nova_done = false
	_boss_action = BossAction.ENRAGE_ROAR
	_action_time = 0.0
	_burst = false
	_hitbox.set_active(false)
	_windup_marker.hide()
	move_speed_multiplier *= 1.16
	_king.begin_pose_blend(0.12)
	_sounds.play_emergence()


func _start_leap_slam() -> void:
	_boss_action = BossAction.LEAP_SLAM
	_action_time = 0.0
	_leap_impact_done = false
	_leap_takeoff_fx_done = false
	_boss_leap_cd = 3.8 if _enraged else 5.2
	_boss_sprint_timer = 0.0
	_burst = false
	_hitbox.set_active(false)
	_windup_marker.hide()
	_leap_start = global_position
	_leap_target = _compute_safe_leap_target()
	_king.begin_pose_blend(0.12)
	_sounds.play_windup(false)


func _start_ember_pillars() -> void:
	_boss_action = BossAction.EMBER_PILLARS
	_action_time = 0.0
	_pillars_summoned = false
	_boss_pillars_cd = 5.5 if _enraged else 7.6
	_boss_sprint_timer = 0.0
	_burst = false
	_hitbox.set_active(false)
	_windup_marker.hide()
	_king.begin_pose_blend(0.12)
	_sounds.play_emergence()


func _start_fire_wave() -> void:
	_boss_action = BossAction.FIRE_WAVE
	_action_time = 0.0
	_wave_fired = false
	var direction: Vector3 = target.global_position - global_position
	direction.y = 0.0
	_wave_heading = direction.normalized() if direction.length_squared() > 0.01 else -global_basis.z
	_face(_wave_heading)
	_mark_wave_lanes()
	_boss_wave_cd = 3.2 if _enraged else 4.5
	_boss_sprint_timer = 0.0
	_burst = false
	_hitbox.set_active(false)
	_windup_marker.hide()
	_king.begin_pose_blend(0.12)
	_sounds.play_windup(false)


func _compute_safe_leap_target() -> Vector3:
	if not is_instance_valid(target):
		return global_position
	var predicted: Vector3 = target.global_position + _target_velocity * 0.42
	predicted.y = global_position.y
	var delta_vec: Vector3 = predicted - global_position
	delta_vec.y = 0.0
	if delta_vec.length() > 11.5:
		delta_vec = delta_vec.normalized() * 11.5
	var desired: Vector3 = global_position + delta_vec
	# Проверяем стены лучами, чтобы босс НИКОГДА не выпрыгнул за парапет!
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 1.1,
		desired + Vector3.UP * 1.1,
		WORLD_MASK
	)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		var hit_pos: Vector3 = hit["position"] as Vector3
		var back_dir: Vector3 = (global_position - hit_pos)
		back_dir.y = 0.0
		if back_dir.length_squared() > 0.01:
			desired = hit_pos + back_dir.normalized() * 1.15
		desired.y = global_position.y
	return desired


func _advance_boss_action(delta: float) -> void:
	_action_time += delta
	match _boss_action:
		BossAction.ENRAGE_ROAR:
			var p: float = clampf(_action_time / ENRAGE_DURATION, 0.0, 1.0)
			if is_instance_valid(target):
				_face(target.global_position - global_position)
			_king.advance_motion(delta, 0.0)
			_king.boss_enrage_roar(p)
			_king.appearance.set_heat(1.0)
			_king.update_cloak(delta, 0.85, 0.4, sin(p * PI * 4.0))
			if p >= 0.62 and not _enrage_nova_done:
				_enrage_nova_done = true
				_trigger_slam_shockwave_fx(global_position, BURST_RADIUS * 1.15)
				_spawn_ground_mark(global_position, BURST_RADIUS * 1.05, 1.0, 12.0)
				_deal_aoe_slam_damage(global_position, BURST_RADIUS * 0.85, data.attack_damage * 0.55)
			_ring.visible = p >= 0.12 and p < 0.92
			_ring_material.set_shader_parameter("fill_progress", smoothstep(0.12, 0.59, p))
			_ring_material.set_shader_parameter("heat_mix", 0.55)
			_ring_material.set_shader_parameter("alpha_scale", (1.0 - smoothstep(0.45, 0.92, p)) * 0.74)
			_wave.visible = p >= 0.62 and p < 0.96
			_wave.scale = Vector3.ONE * lerpf(0.16, 1.25, smoothstep(0.62, 0.96, p))
			_wave_material.set_shader_parameter("alpha_scale", (1.0 - smoothstep(0.56, 0.94, p)) * 0.76)
			_wave_material.set_shader_parameter("heat_mix", 0.85)
			if p >= 1.0:
				_finish_boss_action()

		BossAction.LEAP_SLAM:
			var total: float = LEAP_TELEGRAPH + LEAP_FLIGHT + LEAP_RECOVER
			if _action_time < LEAP_TELEGRAPH:
				var p0: float = _action_time / LEAP_TELEGRAPH
				if _action_time <= LEAP_AIM_TIME and is_instance_valid(target):
					_leap_target = _compute_safe_leap_target()
				_face(_leap_target - global_position)
				_king.advance_motion(delta, 0.0)
				_king.boss_leap_slam(0, p0)
				_king.appearance.set_heat(0.55 + 0.45 * p0)
				_king.update_cloak(delta, 0.35, 0.0, 0.0)
				_ring.visible = true
				_ring.global_position = Vector3(_leap_target.x, _leap_start.y + 0.04, _leap_target.z)
				_ring_material.set_shader_parameter("fill_progress", smoothstep(0.0, 0.95, p0))
				_ring_material.set_shader_parameter("heat_mix", 0.15 + 0.25 * p0)
				_ring_material.set_shader_parameter("alpha_scale", 0.42 + 0.32 * p0)
				_wave.hide()
			elif _action_time < LEAP_TELEGRAPH + LEAP_FLIGHT:
				if not _leap_takeoff_fx_done:
					_leap_takeoff_fx_done = true
					_spawn_step_dust(_leap_start, 24, 2.6)
					_spawn_ground_mark(_leap_start, 1.65, 0.0, 9.0)
				var p1: float = (_action_time - LEAP_TELEGRAPH) / LEAP_FLIGHT
				var xz: Vector3 = _leap_start.lerp(_leap_target, smoothstep(0.0, 1.0, p1))
				var arc_y: float = sin(PI * pow(p1, 0.82)) * LEAP_PEAK_HEIGHT
				global_position = Vector3(xz.x, _leap_start.y + arc_y, xz.z)
				_face(_leap_target - _leap_start)
				_king.advance_motion(delta, 0.0)
				_king.boss_leap_slam(1, p1)
				_king.appearance.set_heat(1.0)
				_king.update_cloak(delta, 1.0, 1.0, 0.0)
				_ring.visible = true
				_ring.global_position = Vector3(_leap_target.x, _leap_start.y + 0.04, _leap_target.z)
				_ring_material.set_shader_parameter("fill_progress", 1.0)
				_ring_material.set_shader_parameter("heat_mix", 0.45 + 0.35 * p1)
				_ring_material.set_shader_parameter("alpha_scale", 0.78)
			else:
				var p2: float = clampf((_action_time - LEAP_TELEGRAPH - LEAP_FLIGHT) / LEAP_RECOVER, 0.0, 1.0)
				global_position = Vector3(_leap_target.x, _leap_start.y, _leap_target.z)
				if not _leap_impact_done:
					_leap_impact_done = true
					_ring.position = Vector3(0.0, 0.038, 0.0)
					_spawn_dust.position = Vector3(0.0, 0.06, 0.0)
					_spawn_dust.restart()
					_sounds.play_footstep(global_position)
					_sounds.play_release(false)
					_sounds.play_gear(SkeletonCombatAudio.LAND, -4.0)
					_trigger_slam_shockwave_fx(global_position, BURST_RADIUS)
					_spawn_ground_mark(global_position, BURST_RADIUS * 0.92, 0.0, 14.0)
					_spawn_ground_mark(global_position, BURST_RADIUS * 0.72, 1.0, 11.0)
					_deal_aoe_slam_damage(global_position, BURST_RADIUS, data.attack_damage * damage_multiplier * 1.15)
				_king.advance_motion(delta, 0.0)
				_king.boss_leap_slam(2, p2)
				_king.appearance.set_heat(1.0 - p2 * 0.55)
				_king.update_cloak(delta, 0.2, 0.0, 0.0)
				var fade: float = 1.0 - smoothstep(0.0, 0.72, p2)
				_ring.visible = fade > 0.0
				_ring_material.set_shader_parameter("alpha_scale", 0.74 * fade)
				_wave.visible = fade > 0.0
				_wave.scale = Vector3.ONE * lerpf(0.18, 1.18, smoothstep(0.0, 0.60, p2))
				_wave_material.set_shader_parameter("alpha_scale", 0.76 * fade)
				_wave_material.set_shader_parameter("heat_mix", 0.85)
				if _action_time >= total:
					_finish_boss_action()

		BossAction.FIRE_WAVE:
			var p: float = clampf(_action_time / WAVE_DURATION, 0.0, 1.0)
			var swing_t: float = smoothstep(0.45, 0.74, p)
			_king.advance_motion(delta, 0.0)
			_king.boss_wave_slash(p, swing_t)
			_king.appearance.set_heat(0.65 + 0.35 * sin(PI * p))
			_king.update_cloak(delta, 0.55, 0.0, (swing_t - 0.5) * 2.2)
			if _action_time >= WAVE_WINDUP and not _wave_fired:
				_wave_fired = true
				_sounds.play_release(false)
				_spawn_fire_waves()
			if p >= 1.0:
				_finish_boss_action()

		BossAction.EMBER_PILLARS:
			var p: float = clampf(_action_time / PILLARS_CAST_TIME, 0.0, 1.0)
			if p < 0.38 and is_instance_valid(target):
				_face(target.global_position - global_position)
			_king.advance_motion(delta, 0.0)
			_king.boss_pillar_cast(p)
			_king.appearance.set_heat(0.60 + 0.40 * sin(PI * p))
			_king.update_cloak(delta, 0.65, 0.15, sin(p * PI * 3.0))
			if p >= 0.46 and not _pillars_summoned:
				_pillars_summoned = true
				_sounds.play_gear(SkeletonCombatAudio.LAND, -2.5)
				_spawn_ground_mark(global_position - global_basis.z * 1.2, 1.85, 0.0, 11.0)
				_spawn_step_dust(global_position, 22, 2.4)
				_summon_ember_pillars()
			if p >= 1.0:
				_finish_boss_action()


func _finish_boss_action() -> void:
	_boss_action = BossAction.NONE
	_special_recover = 1.05 if _enraged else 1.30
	_action_time = 0.0
	_ring.position = Vector3(0.0, 0.038, 0.0)
	_ring.hide()
	_wave.hide()
	_king.roar_intensity = 0.0
	_king.begin_pose_blend(0.16)
	_change_state(State.CHASE if is_instance_valid(target) else State.IDLE)


func _spawn_fire_waves() -> void:
	var root: Node = get_tree().current_scene
	if root == null or not is_instance_valid(target):
		return
	var spd: float = 17.2 if _enraged else 14.8
	var dmg: float = data.attack_damage * damage_multiplier * 0.72
	for deg: float in _wave_angles():
		var dir: Vector3 = _wave_heading.rotated(Vector3.UP, deg_to_rad(deg))
		var wave_node: EmberWave = WaveScript.new() as EmberWave
		wave_node.owner_actor = self
		wave_node.direction = dir
		wave_node.speed = spd
		wave_node.damage_amount = dmg
		root.add_child(wave_node)
		wave_node.global_position = Vector3(global_position.x, global_position.y + 0.04, global_position.z) + dir * 1.45

	if target.has_method("add_camera_shake"):
		target.call("add_camera_shake", 0.30)


func _wave_angles() -> Array[float]:
	return [-20.0, 0.0, 20.0] if _enraged else [0.0]


func _mark_wave_lanes() -> void:
	var root: Node = get_tree().current_scene
	if root == null:
		return
	var surface := StandardMaterial3D.new()
	surface.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	surface.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	surface.albedo_color = Color(0.91, 0.37, 0.18, 0.60)
	for degrees: float in _wave_angles():
		var direction: Vector3 = _wave_heading.rotated(Vector3.UP, deg_to_rad(degrees))
		var from: Vector3 = global_position + direction * 1.45
		var to: Vector3 = from + direction * 15.0
		var query := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.32, to + Vector3.UP * 0.32, WORLD_MASK)
		var collision: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
		if not collision.is_empty():
			to = collision["position"] - Vector3.UP * 0.32
		var length: float = from.distance_to(to)
		if length < 0.2:
			continue
		var line := MeshInstance3D.new()
		var shape := BoxMesh.new()
		shape.size = Vector3(0.07, 0.015, length)
		line.mesh = shape
		line.material_override = surface
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(line)
		line.global_position = (from + to) * 0.5 + Vector3.UP * 0.05
		line.look_at(line.global_position + direction)
		var fade := line.create_tween()
		fade.tween_property(line, "transparency", 1.0, WAVE_WINDUP)
		fade.tween_callback(line.queue_free)


func _deal_aoe_slam_damage(center: Vector3, radius: float, amount: float) -> void:
	if not is_instance_valid(target):
		return
	var diff: Vector3 = target.global_position - center
	var flat_dist: float = Vector2(diff.x, diff.z).length()
	if flat_dist > radius or absf(diff.y) > 2.1:
		return
	# The same arena walls that stop the projectile also provide cover from a slam.
	var cover := PhysicsRayQueryParameters3D.create(center + Vector3.UP * 0.65,
			target.global_position + Vector3.UP * 0.65, WORLD_MASK)
	if not get_world_3d().direct_space_state.intersect_ray(cover).is_empty():
		return
	var hurtbox: HurtboxComponent = target.get_node_or_null("PlayerHurtbox") as HurtboxComponent
	if hurtbox == null:
		return
	var dmg: DamageData = DamageData.new()
	dmg.amount = amount
	dmg.knockback_force = 11.0
	dmg.hit_point = target.global_position + Vector3.UP * 0.8
	dmg.hit_normal = -diff.normalized() if flat_dist > 0.01 else Vector3.BACK
	dmg.is_heavy = true
	dmg.can_dismember = false
	dmg.source = self
	hurtbox.receive_hit(dmg)


func _trigger_slam_shockwave_fx(center: Vector3, radius: float = BURST_RADIUS) -> void:
	if is_instance_valid(target) and target.has_method("add_camera_shake"):
		var dist: float = center.distance_to(target.global_position)
		if dist < 16.0:
			target.call("add_camera_shake", clampf(0.75 - dist * 0.035, 0.18, 0.75))
	var root: Node = get_tree().current_scene
	if root == null:
		return

	# 1. Вспышка жара на камне
	var flash: OmniLight3D = OmniLight3D.new()
	flash.light_color = Color(1.0, 0.44, 0.12)
	flash.light_energy = 7.5
	flash.omni_range = radius * 2.4
	root.add_child(flash)
	flash.global_position = center + Vector3(0.0, 0.7, 0.0)
	var tw: Tween = root.create_tween()
	tw.tween_property(flash, "light_energy", 0.0, 0.48)
	tw.tween_callback(flash.queue_free)

	# 2. Обломки камня от удара о пол
	var rocks: CPUParticles3D = CPUParticles3D.new()
	var rock_mesh: BoxMesh = BoxMesh.new()
	rock_mesh.size = Vector3(0.20, 0.14, 0.18)
	var rock_mat: StandardMaterial3D = StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.28, 0.25, 0.26)
	rock_mat.roughness = 0.95
	rock_mesh.material = rock_mat
	rocks.mesh = rock_mesh
	rocks.amount = 26
	rocks.one_shot = true
	rocks.explosiveness = 0.95
	rocks.lifetime = 0.95
	rocks.direction = Vector3.UP
	rocks.spread = 76.0
	rocks.initial_velocity_min = 3.8
	rocks.initial_velocity_max = 8.6
	rocks.angular_velocity_min = -240.0
	rocks.angular_velocity_max = 240.0
	rocks.gravity = Vector3(0.0, -16.5, 0.0)
	rocks.emitting = true
	root.add_child(rocks)
	rocks.global_position = center + Vector3(0.0, 0.18, 0.0)
	get_tree().create_timer(1.4).timeout.connect(rocks.queue_free)

	# 3. Кольцо густой пыли и пепла, расходящееся от удара булавы
	var dust: CPUParticles3D = CPUParticles3D.new()
	var dust_mesh: SphereMesh = SphereMesh.new()
	dust_mesh.radius = 0.24
	dust_mesh.height = 0.34
	dust_mesh.radial_segments = 6
	dust_mesh.rings = 4
	var dust_mat: StandardMaterial3D = StandardMaterial3D.new()
	dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dust_mat.albedo_color = Color(0.24, 0.21, 0.20, 0.56)
	dust_mat.roughness = 1.0
	dust_mesh.material = dust_mat
	dust.mesh = dust_mesh
	dust.amount = 28
	dust.one_shot = true
	dust.explosiveness = 0.92
	dust.lifetime = 0.85
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	dust.emission_ring_radius = 0.85
	dust.emission_ring_inner_radius = 0.55
	dust.emission_ring_height = 0.15
	dust.direction = Vector3.UP
	dust.spread = 88.0
	dust.initial_velocity_min = 2.8
	dust.initial_velocity_max = 6.2
	dust.gravity = Vector3(0.0, -2.2, 0.0)
	dust.scale_amount_min = 0.7
	dust.scale_amount_max = 2.2
	dust.emitting = true
	root.add_child(dust)
	dust.global_position = center + Vector3(0.0, 0.15, 0.0)
	get_tree().create_timer(1.4).timeout.connect(dust.queue_free)

	# 4. Раскалённые тонкие искры и тлеющие угли
	var sparks: CPUParticles3D = CPUParticles3D.new()
	var ember_mesh: BoxMesh = BoxMesh.new()
	ember_mesh.size = Vector3(0.06, 0.06, 0.12)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.62, 0.18)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.42, 0.06)
	mat.emission_energy_multiplier = 3.2
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember_mesh.material = mat
	sparks.mesh = ember_mesh
	sparks.amount = 52
	sparks.one_shot = true
	sparks.explosiveness = 0.96
	sparks.lifetime = 0.78
	sparks.direction = Vector3.UP
	sparks.spread = 84.0
	sparks.initial_velocity_min = 4.6
	sparks.initial_velocity_max = 11.4
	sparks.gravity = Vector3(0.0, -13.5, 0.0)
	sparks.emitting = true
	root.add_child(sparks)
	sparks.global_position = center + Vector3(0.0, 0.22, 0.0)
	get_tree().create_timer(1.4).timeout.connect(sparks.queue_free)

	# 5. Венец коротких языков шейдерного пламени в точке удара
	var flare_root: Node3D = Node3D.new()
	root.add_child(flare_root)
	flare_root.global_position = center + Vector3(0.0, 0.04, 0.0)
	var fmat: ShaderMaterial = ShaderMaterial.new()
	fmat.shader = FIRE_SHADER
	fmat.set_shader_parameter("intensity", 1.85)
	fmat.set_shader_parameter("fade_alpha", 1.0)
	for fi: int in 4:
		var qm: QuadMesh = QuadMesh.new()
		qm.size = Vector2(radius * 1.15, 1.35)
		var fmi: MeshInstance3D = MeshInstance3D.new()
		fmi.mesh = qm
		fmi.material_override = fmat
		fmi.position.y = 0.58
		fmi.rotation.y = float(fi) * PI * 0.25
		fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flare_root.add_child(fmi)
	var ftw: Tween = root.create_tween()
	ftw.tween_method(func(v: float) -> void:
		if is_instance_valid(flare_root):
			fmat.set_shader_parameter("fade_alpha", v)
			flare_root.scale = Vector3(1.0 + (1.0 - v) * 0.45, 0.65 + v * 0.45, 1.0 + (1.0 - v) * 0.45)
	, 1.0, 0.0, 0.44)
	ftw.tween_callback(flare_root.queue_free)


func _change_state(next_state: State) -> void:
	if next_state == State.WINDUP:
		_strikes += 1
		_slam_fx_triggered = false
		_normal_crater_done = false
		_burst = (_strikes % 2 == 0) if _in_second_phase() else (_strikes % 3 == 0)
	elif next_state != State.ATTACK:
		_burst = false
	super._change_state(next_state)
	if next_state == State.WINDUP:
		var shape: Shape3D = (_burst_shape as Shape3D) if _burst else (_attack_shape as Shape3D)
		_hit_shape.set_deferred(&"shape", shape)
		if _burst:
			_hitbox.position = Vector3.UP * (0.57 / scale.y)
		else:
			# EnemyData expresses reach in world metres. The strike transform
			# lives under the uniformly scaled boss alongside the mace.
			_attack_shape.size = Vector3(1.95, 1.9, data.attack_range) / scale.y
			_hitbox.position = Vector3(0, 1.09, -data.attack_range * 0.5) / scale.y


func _in_second_phase() -> bool:
	return _health.current_hp <= data.max_hp * health_multiplier * 0.55


func _windup_time() -> float:
	var base_w: float = BURST_WINDUP if _burst else super._windup_time()
	return base_w * (0.86 if _enraged else 1.0)


func is_parryable() -> bool:
	if _boss_action == BossAction.LEAP_SLAM:
		return _action_time >= LEAP_TELEGRAPH + LEAP_FLIGHT * 0.55 and _action_time <= LEAP_TELEGRAPH + LEAP_FLIGHT
	if _boss_action == BossAction.FIRE_WAVE:
		return _action_time >= WAVE_WINDUP - 0.26 and _action_time <= WAVE_WINDUP
	if _burst:
		return state == State.WINDUP and _elapsed >= _windup_time() - 0.36
	return super.is_parryable()


func on_parried(stun_duration: float) -> void:
	if _boss_action == BossAction.ENRAGE_ROAR:
		return
	if _boss_action != BossAction.NONE:
		_finish_boss_action()
	super.on_parried(stun_duration * 0.72)


func finish_parry_stun() -> void:
	if state == State.STUNNED:
		_stun_duration = 0.0
		_change_state(State.CHASE if is_instance_valid(target) else State.IDLE)


func _on_boss_foot_planted(at: Vector3) -> void:
	_spawn_step_dust(at, 8, 0.95)


func _spawn_step_dust(at: Vector3, count: int = 10, spread_r: float = 1.0) -> void:
	var root: Node = get_tree().current_scene
	if root == null:
		return
	var dust: CPUParticles3D = CPUParticles3D.new()
	var dm: SphereMesh = SphereMesh.new()
	dm.radius = 0.14
	dm.height = 0.18
	dm.radial_segments = 5
	dm.rings = 3
	var dmat: StandardMaterial3D = StandardMaterial3D.new()
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.albedo_color = Color(0.32, 0.28, 0.26, 0.44)
	dmat.roughness = 1.0
	dm.material = dmat
	dust.mesh = dm
	dust.amount = count
	dust.one_shot = true
	dust.explosiveness = 0.92
	dust.lifetime = 0.62
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	dust.emission_ring_radius = spread_r * 0.45
	dust.emission_ring_inner_radius = 0.15
	dust.emission_ring_height = 0.08
	dust.direction = Vector3.UP
	dust.spread = 82.0
	dust.initial_velocity_min = 0.75 * spread_r
	dust.initial_velocity_max = 2.0 * spread_r
	dust.gravity = Vector3(0.0, -1.2, 0.0)
	dust.scale_amount_min = 0.65
	dust.scale_amount_max = 1.65
	dust.emitting = true
	root.add_child(dust)
	dust.global_position = Vector3(at.x, global_position.y + 0.08, at.z)
	get_tree().create_timer(1.05).timeout.connect(dust.queue_free)


func _spawn_ground_mark(pos: Vector3, radius: float, mark_type: float, duration: float = 11.0) -> void:
	var root: Node = get_tree().current_scene
	if root == null:
		return
	var mi: MeshInstance3D = MeshInstance3D.new()
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(radius * 2.0, radius * 2.0)
	var smat: ShaderMaterial = ShaderMaterial.new()
	smat.shader = MARK_SHADER
	smat.set_shader_parameter("mark_type", mark_type)
	smat.set_shader_parameter("fade_alpha", 1.0)
	smat.set_shader_parameter("heat", 0.95 if mark_type > 0.5 else 0.40)
	smat.set_shader_parameter("seed_val", randf() * 20.0)
	mi.mesh = pm
	mi.material_override = smat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.global_position = Vector3(pos.x, global_position.y + 0.024 + mark_type * 0.008, pos.z)
	mi.rotation.y = randf() * TAU
	var tw: Tween = root.create_tween()
	tw.tween_method(func(h: float) -> void:
		if is_instance_valid(mi):
			smat.set_shader_parameter("heat", h)
	, 0.95 if mark_type > 0.5 else 0.40, 0.0, duration * 0.65)
	tw.tween_method(func(a: float) -> void:
		if is_instance_valid(mi):
			smat.set_shader_parameter("fade_alpha", a)
	, 1.0, 0.0, duration * 0.35)
	tw.tween_callback(mi.queue_free)


func _summon_ember_pillars() -> void:
	var root: Node = get_tree().current_scene
	if root == null or not is_instance_valid(target):
		return
	var p_pos: Vector3 = target.global_position
	var count: int = 5 if _enraged else 4
	var spots: Array[Vector3] = [Vector3(p_pos.x + _target_velocity.x * 0.42, global_position.y, p_pos.z + _target_velocity.z * 0.42)]
	for i: int in range(1, count):
		var ang: float = float(i - 1) * (TAU / float(count - 1)) + randf_range(-0.35, 0.35)
		var rad: float = randf_range(3.2, 5.4)
		var candidate: Vector3 = Vector3(p_pos.x + cos(ang) * rad, global_position.y, p_pos.z + sin(ang) * rad)
		# Проверка стен, чтобы столбы не появлялись за пределами комнаты
		var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.8, candidate + Vector3.UP * 0.8, WORLD_MASK)
		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty():
			var hp: Vector3 = hit["position"] as Vector3
			candidate = hp + (global_position - hp).normalized() * 1.4
			candidate.y = global_position.y
		spots.append(candidate)

	for spot: Vector3 in spots:
		_spawn_single_ember_pillar(root, spot, 1.95)


func _spawn_single_ember_pillar(root: Node, spot: Vector3, radius: float) -> void:
	# 1. Зернистый меловой круг-предупреждение, прочерчивающийся на полу
	var ring_mi: MeshInstance3D = MeshInstance3D.new()
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(radius * 2.05, radius * 2.05)
	var rmat: ShaderMaterial = ShaderMaterial.new()
	rmat.shader = CHALK_SHADER
	rmat.set_shader_parameter("chalk_color", Color(0.76, 0.64, 0.50, 0.72))
	rmat.set_shader_parameter("ember_tint", Color(0.84, 0.36, 0.14, 0.75))
	rmat.set_shader_parameter("fill_progress", 0.05)
	rmat.set_shader_parameter("heat_mix", 0.25)
	rmat.set_shader_parameter("alpha_scale", 0.76)
	rmat.set_shader_parameter("seed_val", randf() * 10.0)
	ring_mi.mesh = pm
	ring_mi.material_override = rmat
	ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring_mi)
	ring_mi.global_position = Vector3(spot.x, spot.y + 0.03, spot.z)

	var tw: Tween = root.create_tween()
	tw.tween_method(func(t: float) -> void:
		if is_instance_valid(ring_mi):
			rmat.set_shader_parameter("fill_progress", t)
			rmat.set_shader_parameter("heat_mix", 0.22 + t * 0.68)
	, 0.05, 1.0, PILLARS_ERUPT_DELAY)
	tw.tween_callback(func() -> void:
		if is_instance_valid(ring_mi):
			ring_mi.queue_free()
		if not is_instance_valid(self) or state == State.DEAD:
			return
		_erupt_ember_pillar(root, spot, radius)
	)


func _erupt_ember_pillar(root: Node, spot: Vector3, radius: float) -> void:
	_deal_aoe_slam_damage(spot, radius, data.attack_damage * damage_multiplier * 0.85)
	_spawn_ground_mark(spot, radius * 1.15, 1.0, 11.5)
	_spawn_ground_mark(spot, radius * 0.85, 0.0, 11.5)
	_spawn_step_dust(spot, 18, radius)

	# 4-метровый столб объёмного шейдерного пламени + свет + камни!
	var col_root: Node3D = Node3D.new()
	root.add_child(col_root)
	col_root.global_position = spot

	var fmat: ShaderMaterial = ShaderMaterial.new()
	fmat.shader = FIRE_SHADER
	fmat.set_shader_parameter("intensity", 2.35)
	fmat.set_shader_parameter("fade_alpha", 1.0)
	fmat.set_shader_parameter("time_offset", randf() * 6.0)
	for fi: int in 4:
		var qm: QuadMesh = QuadMesh.new()
		qm.size = Vector2(radius * 1.45, 4.2)
		var fmi: MeshInstance3D = MeshInstance3D.new()
		fmi.mesh = qm
		fmi.material_override = fmat
		fmi.position.y = 2.0
		fmi.rotation.y = float(fi) * PI * 0.25
		fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		col_root.add_child(fmi)

	var light: OmniLight3D = OmniLight3D.new()
	light.light_color = Color(1.0, 0.42, 0.10)
	light.light_energy = 6.5
	light.omni_range = 8.5
	light.position.y = 1.8
	col_root.add_child(light)

	var ftw: Tween = root.create_tween()
	ftw.tween_method(func(v: float) -> void:
		if is_instance_valid(col_root):
			fmat.set_shader_parameter("fade_alpha", v)
			light.light_energy = 6.5 * v
			col_root.scale = Vector3(0.85 + (1.0 - v) * 0.32, 0.45 + v * 0.72, 0.85 + (1.0 - v) * 0.32)
	, 1.0, 0.0, 0.78)
	ftw.tween_callback(col_root.queue_free)


func _update_attack_pose() -> void:
	if _burst and state == State.WINDUP:
		_king.brace_sword(clampf(_elapsed / maxf(_windup_time() - 0.32, 0.2), 0.0, 1.0))
		if not _windup_cued:
			_windup_cued = true
			_sounds.play_windup(false)
		return
	super._update_attack_pose()


func _on_died(damage: DamageData) -> void:
	_boss_action = BossAction.NONE
	if is_instance_valid(target) and target.has_method("stop_boss_music"):
		target.call("stop_boss_music", 1.8)
	super._on_died(damage)
	_ring.hide()
	_wave.hide()
	_meter.hide()


func _refresh_meter(current: float, maximum: float) -> void:
	var health: ProgressBar = _meter.get_node("Margin/VBox/Health")
	health.max_value = maximum
	health.value = current


func _build_ring() -> void:
	# Зернистый «меловой» круг-телеграф на полу (приглушённый, как начерченный мелом по камню!)
	var diam: float = (BURST_RADIUS * 2.08) / scale.y
	var disc := PlaneMesh.new()
	disc.size = Vector2(diam, diam)
	_ring_material.shader = CHALK_SHADER
	_ring_material.set_shader_parameter("chalk_color", Color(0.74, 0.65, 0.54, 0.72))
	_ring_material.set_shader_parameter("ember_tint", Color(0.72, 0.34, 0.16, 0.65))
	_ring_material.set_shader_parameter("fill_progress", 1.0)
	_ring_material.set_shader_parameter("heat_mix", 0.22)
	_ring_material.set_shader_parameter("alpha_scale", 0.72)
	_ring_material.set_shader_parameter("seed_offset", 0.17)
	_ring = MeshInstance3D.new()
	_ring.mesh = disc
	_ring.material_override = _ring_material
	_ring.position.y = 0.032
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	_ring.hide()

	var wave_disc := PlaneMesh.new()
	wave_disc.size = Vector2(diam, diam)
	_wave_material.shader = CHALK_SHADER
	_wave_material.set_shader_parameter("chalk_color", Color(0.80, 0.56, 0.38, 0.75))
	_wave_material.set_shader_parameter("ember_tint", Color(0.82, 0.38, 0.14, 0.75))
	_wave_material.set_shader_parameter("fill_progress", 1.0)
	_wave_material.set_shader_parameter("heat_mix", 0.85)
	_wave_material.set_shader_parameter("alpha_scale", 0.76)
	_wave_material.set_shader_parameter("seed_offset", 0.63)
	_wave = MeshInstance3D.new()
	_wave.mesh = wave_disc
	_wave.material_override = _wave_material
	_wave.position.y = 0.052
	_wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wave)
	_wave.hide()
