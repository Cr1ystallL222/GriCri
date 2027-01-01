class_name BaseEnemy
extends CharacterBody3D

enum State { IDLE, CHASE, WINDUP, ATTACK, STUNNED, DEAD, EMERGING }

const Blade := preload("res://scenes/enemies/sword_motion.gd")
const WORLD_MASK: int = 1
const OVERHEAD_CONTACT: float = 0.22
const OVERHEAD_RECOVERY: float = 1.05
const ATTACK_DURATION: float = 0.38
const SWORD_CONTACT_TIME: float = 0.10
const SWORD_ACTIVE_TIME: float = 0.17
const CLAW_REACH: float = 1.24
const BITE_REACH: float = 1.03
const CRAWL_LUNGE_RANGE: float = 1.44
const CRAWL_CONTACT_TIME: float = 0.21
const CRAWL_WINDUP_CUE: float = 0.49
const CRAWL_ATTACK_DURATION: float = 0.64
const DEATH_FALL_TIME: float = 0.46
const DEATH_SCATTER_TIME: float = 0.32
const EMERGE_TIME: float = 1.05
const EMERGE_VOICE_PHASE: float = 0.36
const EMERGE_CLEARANCE_PHASE: float = 0.82
const ACTOR_MASK: int = 2 | 4

@export_file("*.tres") var default_data_path: String
@export var projectile_scene: PackedScene
@export var drags_sword: bool = false

var data: EnemyData
var target: Node3D
var rise_style: int = 0
var grave_origin: Vector3
var _grave_offset: Vector3
var _kneel: bool = false
var _shatter: bool = false
var emerge_on_spawn: bool = false
var move_speed_multiplier: float = 1.0
var damage_multiplier: float = 1.0
var health_multiplier: float = 1.0
var souls_multiplier: float = 1.0
var state: State = State.IDLE

var _missing_left_arm: bool = false
var _missing_right_arm: bool = false
var _crawling: bool = false
var _crawl: float = 0.0
var _terminal: DamageData
var _terminal_delay: float = 0.0
var _leg_pain: float = 0.0
var _evade_time: float = 0.0
var _evade_delay: float = 0.0
var _evade_side: float = 1.0
var _combat_dodge_timer: float = 0.0
var _combat_dodge_cooldown: float = 1.2
var _combat_dodge_dir: Vector3 = Vector3.ZERO
var _combat_dodge_side: float = 0.0
var _guard_parry_cooldown: float = 2.0

# Тактический ИИ против кайта: отслеживание скорости игрока, рывки, прыжковые выпады, фланги и комбо!
var _prev_target_pos: Vector3 = Vector3.ZERO
var _has_prev_target_pos: bool = false
var _target_velocity: Vector3 = Vector3.ZERO
var _flank_side: float = 1.0
var _flank_switch_timer: float = 2.2
var _rush_timer: float = 0.0
var _rush_cooldown: float = 1.6
var _leap_active: bool = false
var _leap_stage: int = 0
var _leap_stage_time: float = 0.0
var _leap_dir: Vector3 = Vector3.ZERO
var _leap_cooldown: float = 2.6
var _leap_hit_fired: bool = false
var _backdash_active: bool = false
var _backdash_elapsed: float = 0.0
var _backdash_duration: float = 0.32
var _backdash_dir: Vector3 = Vector3.ZERO
var _backdash_cooldown: float = 1.4
var _backdash_landed_sfx: bool = false
var _combo_chain: int = 0

var _elapsed: float = 0.0
var _stun_allows_riposte: bool = false
var _stun_duration: float = 0.0
var _attack_committed: bool = false
var _blade_released: bool = false
var _blade_landed: bool = false
var _lunge_direction: Vector3 = Vector3.ZERO
var _windup_cued: bool = false
var _emergence_cued: bool = false
var _death_origin: Vector3
var _death_basis: Basis
var _death_direction: Vector3
var _death_axis: Vector3
var _scattered: bool = false
var _timing: Blade.Timing
var _attack_shape: BoxShape3D
var _standing_marker_height: float
var _body_layer: int = 0
var _body_mask: int = 0

@onready var _health: HealthComponent = $Health
@onready var _agent: NavigationAgent3D = $NavigationAgent3D
@onready var _hitbox: HitboxComponent = $Hitbox
@onready var _limbs: SkeletonAttackPose = $Limbs
@onready var _sounds: SkeletonCombatAudio = $CombatAudio
@onready var _windup_marker: MeshInstance3D = $WindupMarker
@onready var _body_shape: CollisionShape3D = $CollisionShape3D
@onready var _spawn_dust: CPUParticles3D = $SpawnDust


func _ready() -> void:
	if data == null and not default_data_path.is_empty():
		data = load(default_data_path) as EnemyData
	if data == null:
		data = EnemyData.new()
	_flank_side = -1.0 if randf() < 0.5 else 1.0
	_flank_switch_timer = randf_range(1.5, 3.2)
	_rush_cooldown = randf_range(0.8, 1.9)
	_leap_cooldown = randf_range(2.0, 3.8)
	_body_shape.shape = _body_shape.shape.duplicate() as CapsuleShape3D
	_sounds.configure(projectile_scene != null)
	_limbs.foot_planted.connect(_sounds.play_footstep)
	_limbs.crawl_pull_started.connect(_sounds.play_crawl_pull)
	_health.reset_health(data.max_hp * health_multiplier)
	_health.damaged.connect(_on_damaged)
	_health.died.connect(_on_died)

	for child: Node in _limbs.get_children():
		var limb: HurtboxComponent = child as HurtboxComponent
		limb.owner_actor = self
		limb.health_component = _health
		limb.hit_received.connect(_on_limb_hit.bind(limb))

	_hitbox.owner_actor = self
	_hitbox.damage_data = DamageData.new()
	_hitbox.damage_data.amount = data.attack_damage * damage_multiplier
	_hitbox.damage_data.can_dismember = false

	var hit_shape: CollisionShape3D = $Hitbox/CollisionShape3D
	_attack_shape = hit_shape.shape.duplicate() as BoxShape3D
	hit_shape.shape = _attack_shape
	_attack_shape.size.z = data.attack_range
	_hitbox.position.z = -data.attack_range * 0.5
	_standing_marker_height = _windup_marker.position.y
	# Убираем аркадный индикатор атаки над головами мобов — атаки читаются по самой анимации!
	_windup_marker.visible = false
	if emerge_on_spawn:
		_start_emergence()


func _physics_process(delta: float) -> void:
	_elapsed += delta
	_update_target_velocity(delta)
	_evade_delay = maxf(0.0, _evade_delay - delta)
	_evade_time = maxf(0.0, _evade_time - delta)
	_combat_dodge_cooldown = maxf(0.0, _combat_dodge_cooldown - delta)
	_guard_parry_cooldown = maxf(0.0, _guard_parry_cooldown - delta)
	_rush_cooldown = maxf(0.0, _rush_cooldown - delta)
	_leap_cooldown = maxf(0.0, _leap_cooldown - delta)
	_backdash_cooldown = maxf(0.0, _backdash_cooldown - delta)
	_flank_switch_timer -= delta
	if _flank_switch_timer <= 0.0:
		_flank_switch_timer = randf_range(1.6, 3.4)
		_flank_side *= -1.0
	if _rush_timer > 0.0:
		_rush_timer = maxf(0.0, _rush_timer - delta)

	if state == State.EMERGING:
		_advance_emergence()
		return
	if state == State.DEAD:
		_advance_death()
		return

	_advance_injuries(delta)
	if state == State.DEAD:
		return
	_leg_pain = maxf(0.0, _leg_pain - delta)

	# Отдельный 3-фазный цикл прыжкового выпада обычных ближних врагов (присед -> полёт -> приземление!)
	if _leap_active:
		_advance_mob_leap(delta)
		return
	# Резкий отскок назад после удара (удачного или неудачного!)
	if _backdash_active:
		_advance_backdash(delta)
		return

	velocity.x = 0.0
	velocity.z = 0.0
	if not is_on_floor():
		velocity += get_gravity() * delta

	if _combat_dodge_timer > 0.0:
		_combat_dodge_timer = maxf(0.0, _combat_dodge_timer - delta)
		var dodge_spd: float = 8.4 * smoothstep(0.0, 0.24, _combat_dodge_timer)
		velocity.x = _combat_dodge_dir.x * dodge_spd
		velocity.z = _combat_dodge_dir.z * dodge_spd
		if is_instance_valid(target):
			_face(target.global_position - global_position)
	else:
		_combat_dodge_side = 0.0
		match state:
			State.IDLE:
				if is_instance_valid(target):
					_change_state(State.CHASE)
			State.CHASE:
				_chase_target()
			State.WINDUP:
				if not is_instance_valid(target):
					_change_state(State.IDLE)
				else:
					if _tracks_target():
						_face(target.global_position - global_position)
					# Лёгкий подготовительный шаг вперёд во время замаха, чтобы не замирать как манекен
					if not _uses_bow() and not _crawling:
						var to_p: Vector3 = target.global_position - global_position
						to_p.y = 0.0
						if to_p.length() > 1.45:
							var creep: Vector3 = to_p.normalized() * (1.15 if not drags_sword else 0.75)
							velocity.x = creep.x
							velocity.z = creep.z
					_windup_marker.visible = false
					if _elapsed >= _windup_time():
						_change_state(State.ATTACK)
			State.ATTACK:
				var contact: float = _contact_time()
				if _timing != null and not _blade_released and _elapsed >= _timing.release_cue:
					_blade_released = true
					_sounds.play_sword_release(_timing == Blade.THRUST)
				if _overhead_cut() and not _blade_released and _elapsed >= contact * 0.17:
					_blade_released = true
					_sounds.play_release(false)
				if _crawling and _elapsed < contact:
					var surge: float = 2.65 * sin(PI * _elapsed / contact)
					velocity.x = _lunge_direction.x * surge
					velocity.z = _lunge_direction.z * surge
				elif not _uses_bow() and _elapsed < contact + 0.07:
					# Агрессивный выпад корпусом вперёд в момент удара — отход шагом назад не спасёт!
					var lunge_spd: float = (5.2 if data.is_boss else (3.8 if drags_sword else 4.7))
					var pulse: float = sin(PI * clampf(_elapsed / maxf(contact + 0.07, 0.05), 0.0, 1.0))
					velocity.x = _lunge_direction.x * lunge_spd * pulse
					velocity.z = _lunge_direction.z * lunge_spd * pulse
				if not _uses_bow():
					if _timing == Blade.SWEEP:
						_place_sword_hitbox(Blade.sweep_angle(_elapsed))
					if not _attack_committed and _elapsed >= contact:
						_commit_attack()
					var active: float = _timing.active if _timing != null else SWORD_ACTIVE_TIME
					if _elapsed >= contact + active and _hitbox.monitoring:
						_hitbox.set_active(false)
					# Серия из 2 быстрых ударов у скелетов-мечников!
					if not drags_sword and not data.is_boss and not _uses_close_attack() \
							and _combo_chain < 1 and _elapsed >= contact + active + 0.15 \
							and is_instance_valid(target):
						var rem_dist: float = Vector2(target.global_position.x - global_position.x, target.global_position.z - global_position.z).length()
						if rem_dist <= 3.15 and randf() < 0.42:
							_combo_chain += 1
							_change_state(State.WINDUP)
							_elapsed = _windup_time() * 0.34
							return
				if _elapsed >= _attack_duration():
					_combo_chain = 0
					if _try_start_post_attack_backdash():
						return
					_change_state(State.CHASE)
			State.STUNNED:
				if _elapsed >= _stun_duration:
					_change_state(State.CHASE)

	move_and_slide()
	var travel: Vector3 = get_position_delta()
	var planar_distance: float = Vector2(travel.x, travel.z).length() / global_basis.x.length() if (state == State.CHASE or _combat_dodge_timer > 0.0) else 0.0
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	var local_vel: Vector3 = global_basis.inverse() * velocity
	var run_ratio: float = clampf((horiz_speed - 1.9) / 3.0, 0.0, 1.0)
	var lat_ratio: float = clampf(local_vel.x / maxf(horiz_speed, 1.2), -1.0, 1.0)
	var roar_val: float = 0.72 if _rush_timer > 0.0 else (0.55 if state == State.ATTACK else 0.0)
	_limbs.set_motion_feel(run_ratio, lat_ratio, _rush_timer > 0.0, _combat_dodge_side if _combat_dodge_timer > 0.0 else 0.0, roar_val)
	_limbs.steer(delta, travel, target)
	_limbs.advance_motion(delta, planar_distance)
	_update_attack_pose()
	if drags_sword:
		var tip: Vector3 = _limbs.blade_tip()
		var grounded: bool = _overhead_cut() and is_on_floor() and tip.y < global_position.y + 0.04
		var returning: bool = state == State.ATTACK and _elapsed > OVERHEAD_CONTACT + 0.32 and _elapsed < _attack_duration() - 0.07
		if grounded and state == State.ATTACK and _blade_released and not _blade_landed and _attack_committed:
			_blade_landed = true
			_sounds.play_gear(SkeletonCombatAudio.LAND, -11.0)
		_sounds.set_blade_drag(grounded and (planar_distance > 0.001 or returning), tip)


func _update_target_velocity(delta: float) -> void:
	if not is_instance_valid(target):
		_has_prev_target_pos = false
		_target_velocity = Vector3.ZERO
		return
	if not _has_prev_target_pos:
		_prev_target_pos = target.global_position
		_has_prev_target_pos = true
		return
	var raw: Vector3 = (target.global_position - _prev_target_pos) / maxf(delta, 0.001)
	_prev_target_pos = target.global_position
	raw.y = 0.0
	if raw.length() > 14.0:
		raw = raw.normalized() * 14.0
	_target_velocity = _target_velocity.lerp(raw, 1.0 - exp(-10.0 * delta))


func _start_mob_leap(offset: Vector3) -> void:
	_leap_active = true
	_leap_stage = 0
	_leap_stage_time = 0.0
	_leap_cooldown = randf_range(3.2, 4.8)
	_leap_hit_fired = false
	_rush_timer = 0.0
	var lead: Vector3 = offset + _target_velocity * 0.28
	lead.y = 0.0
	_leap_dir = lead.normalized() if lead.length_squared() > 0.01 else -global_basis.z
	_face(_leap_dir)
	velocity = Vector3.ZERO
	_limbs.begin_pose_blend(0.08)
	_sounds.play_windup(false)


func _advance_mob_leap(delta: float) -> void:
	_leap_stage_time += delta
	const CROUCH_TIME: float = 0.14
	const LAND_TIME: float = 0.36
	const LEAP_GRAVITY: float = 25.0

	if _leap_stage == 0:
		# Стадия 0: короткий упругий присед перед прыжком на земле
		if not is_on_floor():
			velocity += get_gravity() * delta
		velocity.x = 0.0
		velocity.z = 0.0
		if is_instance_valid(target):
			var live_off: Vector3 = (target.global_position + _target_velocity * 0.22) - global_position
			live_off.y = 0.0
			if live_off.length_squared() > 0.01:
				_leap_dir = live_off.normalized()
		_face(_leap_dir)
		move_and_slide()
		var p0: float = clampf(_leap_stage_time / CROUCH_TIME, 0.0, 1.0)
		_limbs.advance_motion(delta, 0.0)
		_limbs.leap_stage_pose(0, p0, drags_sword)
		if _leap_stage_time >= CROUCH_TIME:
			_leap_stage = 1
			_leap_stage_time = 0.0
			velocity.y = 5.6 if drags_sword else 6.1
			_spawn_dust.position = Vector3(0.0, 0.05, 0.0)
			_spawn_dust.restart()
			_sounds.play_footstep(global_position)
	elif _leap_stage == 1:
		# Стадия 1: быстрый атлетичный полёт с усиленной гравитацией — никакого зависания в воздухе!
		velocity.y -= LEAP_GRAVITY * delta
		var air_speed: float = 8.4 if drags_sword else 9.8
		velocity.x = _leap_dir.x * air_speed
		velocity.z = _leap_dir.z * air_speed
		_face(_leap_dir)
		move_and_slide()

		var est_flight: float = 0.45 if drags_sword else 0.49
		var p1: float = clampf(_leap_stage_time / est_flight, 0.0, 1.0)
		_windup_marker.visible = false
		_limbs.set_motion_feel(1.0, 0.0, true, 0.0, 0.95)
		_limbs.advance_motion(delta, 0.0)
		_limbs.leap_stage_pose(1, p1, drags_sword)

		var touched_down: bool = (_leap_stage_time > 0.11 and is_on_floor()) or _leap_stage_time >= 0.78
		if touched_down:
			_leap_stage = 2
			_leap_stage_time = 0.0
			velocity.y = 0.0
			_windup_marker.hide()
			_spawn_dust.position = Vector3(0.0, 0.05, 0.0)
			_spawn_dust.restart()
			_sounds.play_footstep(global_position)
			if not _leap_hit_fired:
				_leap_hit_fired = true
				_attack_shape.size = Vector3(1.30, 1.35, data.attack_range + 0.60)
				_hitbox.rotation.y = 0.0
				_hitbox.position = Vector3(0.0, 0.95, -(data.attack_range + 0.60) * 0.5)
				_hitbox.set_active(true)
				_sounds.play_release(false)
	else:
		# Стадия 2: приземление на ноги, амортизация коленей, пронос удара и плавный выход в стойку!
		if not is_on_floor():
			velocity.y -= LEAP_GRAVITY * delta
		var p2: float = clampf(_leap_stage_time / LAND_TIME, 0.0, 1.0)
		var slide_spd: float = (3.4 if drags_sword else 4.2) * (1.0 - smoothstep(0.0, 0.55, p2))
		velocity.x = _leap_dir.x * slide_spd
		velocity.z = _leap_dir.z * slide_spd
		_face(_leap_dir)
		move_and_slide()

		if p2 >= 0.38 and _hitbox.monitoring:
			_hitbox.set_active(false)
		_limbs.set_motion_feel(0.2 * (1.0 - p2), 0.0, false, 0.0, 0.4 * (1.0 - p2))
		_limbs.advance_motion(delta, 0.0)
		_limbs.leap_stage_pose(2, p2, drags_sword)

		if p2 >= 1.0:
			_leap_active = false
			_hitbox.set_active(false)
			_windup_marker.hide()
			_limbs.begin_pose_blend(0.14)
			if _try_start_post_attack_backdash():
				return
			_change_state(State.CHASE)


func _try_start_post_attack_backdash() -> bool:
	if data.is_boss or _crawling or _uses_bow() or _terminal != null:
		return false
	if _backdash_cooldown > 0.0 or not is_instance_valid(target) or randf() > 0.42:
		return false
	var away: Vector3 = global_position - target.global_position
	away.y = 0.0
	if away.length_squared() < 0.01:
		away = global_basis.z
	away = away.normalized().rotated(Vector3.UP, randf_range(-0.34, 0.34))
	# Проверяем, что позади есть пол и нет стены, чтобы не врезаться спиной в парапет
	if test_move(global_transform, away * 1.15):
		return false
	var floor_probe: Vector3 = global_position + away * 1.35
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		floor_probe + Vector3.UP * 0.35, floor_probe + Vector3.DOWN * 0.55, WORLD_MASK
	)
	if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return false

	_backdash_active = true
	_backdash_elapsed = 0.0
	_backdash_duration = 0.32 if not drags_sword else 0.36
	_backdash_cooldown = randf_range(2.2, 3.6)
	_backdash_dir = away
	_backdash_landed_sfx = false
	_hitbox.set_active(false)
	_windup_marker.hide()
	velocity.y = 2.65
	_limbs.begin_pose_blend(0.08)
	_sounds.play_footstep(global_position)
	return true


func _advance_backdash(delta: float) -> void:
	_backdash_elapsed += delta
	var p: float = clampf(_backdash_elapsed / _backdash_duration, 0.0, 1.0)
	if not is_on_floor():
		velocity.y -= 22.0 * delta
	var dash_spd: float = (7.4 if drags_sword else 8.8) * (1.0 - smoothstep(0.45, 1.0, p))
	velocity.x = _backdash_dir.x * dash_spd
	velocity.z = _backdash_dir.z * dash_spd
	if is_instance_valid(target):
		_face(target.global_position - global_position)
	move_and_slide()

	if not _backdash_landed_sfx and p >= 0.65 and is_on_floor():
		_backdash_landed_sfx = true
		_sounds.play_footstep(global_position)

	_limbs.set_motion_feel(0.6 * (1.0 - p), 0.0, false, 0.0, 0.0)
	_limbs.advance_motion(delta, 0.0)
	_limbs.backdash_pose(p)

	if p >= 1.0:
		_backdash_active = false
		_limbs.begin_pose_blend(0.14)
		_change_state(State.CHASE)


func _tracks_target() -> bool:
	if _timing != null:
		return _elapsed < _timing.windup
	return not _overhead_cut() or _elapsed < data.parryable_window_start


func _windup_time() -> float:
	return _timing.windup + _timing.hold if _timing != null else data.windup_time


func is_parryable() -> bool:
	if _leap_active:
		return _leap_stage == 1 and _leap_stage_time >= 0.10
	if _timing != null:
		return state == State.WINDUP and _elapsed >= _timing.windup * 0.70 and _elapsed <= _windup_time()
	return state == State.WINDUP and _elapsed >= data.parryable_window_start \
		and _elapsed <= data.parryable_window_end


func is_parry_stunned() -> bool:
	return state == State.STUNNED and _stun_allows_riposte


func on_parried(stun_duration: float) -> void:
	stagger(stun_duration, true)


func stagger(stun_duration: float, allows_riposte: bool = false) -> void:
	if state == State.DEAD or state == State.EMERGING or stun_duration <= 0.0:
		return
	_leap_active = false
	_backdash_active = false
	_rush_timer = 0.0
	_combo_chain = 0
	_limbs.capture_upper_body()
	_sounds.parried()
	_stun_duration = stun_duration
	_stun_allows_riposte = allows_riposte
	_change_state(State.STUNNED)


func _start_emergence() -> void:
	state = State.EMERGING
	_elapsed = 0.0
	_body_layer = collision_layer
	_body_mask = collision_mask
	collision_layer = 0
	collision_mask = 0
	for limb: Node in _limbs.get_children():
		(limb as HurtboxComponent).monitorable = false
	if is_instance_valid(target):
		_face(target.global_position - global_position)
	_grave_offset = to_local(grave_origin) if rise_style == 4 else Vector3.ZERO
	_limbs.emerge(0.0, rise_style, _grave_offset)
	_spawn_dust.position = _grave_offset + Vector3.UP * 0.04
	_spawn_dust.restart()
	_emergence_cued = false
	if rise_style != 4:
		_spawn_ground_fracture()


func _advance_emergence() -> void:
	var progress: float = minf(_elapsed / EMERGE_TIME, 1.0)
	if progress >= EMERGE_CLEARANCE_PHASE and not _has_standing_room():
		progress = EMERGE_CLEARANCE_PHASE
		_elapsed = EMERGE_CLEARANCE_PHASE * EMERGE_TIME
	_limbs.emerge(progress, rise_style, _grave_offset)
	if not _emergence_cued and progress >= EMERGE_VOICE_PHASE:
		_emergence_cued = true
		_sounds.play_emergence()
	if progress < 1.0:
		return

	collision_layer = _body_layer
	collision_mask = _body_mask
	for limb: Node in _limbs.get_children():
		(limb as HurtboxComponent).monitorable = true
	_change_state(State.CHASE if is_instance_valid(target) else State.IDLE)


func _spawn_ground_fracture() -> void:
	var parent: Node3D = get_parent_node_3d()
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 0.18, global_position - Vector3.UP * 0.40, WORLD_MASK
	)
	var surface: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	var floor_point: Vector3 = surface.get("position", global_position - Vector3.UP * 0.04)
	var fracture: SkeletonFloorFracture = SkeletonFloorFracture.new()
	fracture.name = "GroundFracture"
	fracture.position = parent.to_local(floor_point + Vector3.UP * 0.022)
	fracture.rotation.y = randf_range(0.0, TAU)
	parent.add_child(fracture, true)


func _has_standing_room() -> bool:
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = _body_shape.shape
	query.transform = _body_shape.global_transform
	query.collision_mask = ACTOR_MASK
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _chase_target() -> void:
	if not is_instance_valid(target):
		_change_state(State.IDLE)
		return

	var offset: Vector3 = target.global_position - global_position
	var planar_vec := Vector3(offset.x, 0.0, offset.z)
	var planar_distance: float = planar_vec.length()
	var to_dir: Vector3 = planar_vec / maxf(planar_distance, 0.001)
	var kite_speed: float = to_dir.dot(_target_velocity)

	# Лучник: резво отпрыгивает и держит дистанцию вбок
	if _uses_bow() and planar_distance < 4.2 and _evade_delay <= 0.0:
		_evade_time = 0.52
		_evade_delay = 2.6
		_evade_side *= -1.0
	if _uses_bow() and _evade_time > 0.0 and _retreat(offset):
		return
	if _terminal != null and planar_distance < 1.0:
		_face(offset)
		return

	var height_limit: float = 0.57 if _crawling else 1.65
	var approach_range: float = CRAWL_LUNGE_RANGE if _crawling else _attack_reach()
	if _terminal == null and planar_distance <= approach_range and absf(offset.y) <= height_limit and _has_attack_line():
		_rush_timer = 0.0
		_face(offset)
		if _melee_slot_available():
			_change_state(State.WINDUP)
		return

	# Анти-кайт для обычных ближних мобов: прыжковый выпад или агрессивный спринт-рывок!
	if not _uses_bow() and not _crawling and not data.is_boss and _terminal == null and is_on_floor():
		if _leap_cooldown <= 0.0 and planar_distance >= 3.3 and planar_distance <= 7.6 \
				and (kite_speed > 1.2 or randf() < 0.03) and _has_attack_line() and _melee_slot_available():
			_start_mob_leap(offset)
			return
		if _rush_timer <= 0.0 and _rush_cooldown <= 0.0 and planar_distance >= 3.2 and planar_distance <= 12.5 \
				and (kite_speed > 1.0 or planar_distance >= 5.0):
			_rush_timer = randf_range(1.35, 1.95)
			_rush_cooldown = randf_range(2.8, 4.2)

	if NavigationServer3D.map_get_iteration_id(_agent.get_navigation_map()) == 0:
		return

	# Во время спринт-рывка целимся с упреждением на перехват отступающего игрока!
	var goal_pos: Vector3 = target.global_position
	if _rush_timer > 0.0:
		goal_pos += _target_velocity * 0.36
	if _agent.target_position.distance_squared_to(goal_pos) > 0.20 or _agent.is_navigation_finished():
		_agent.target_position = goal_pos
	if _agent.is_navigation_finished():
		return

	var direction: Vector3 = _agent.get_next_path_position() - global_position
	direction.y = 0.0
	if direction.length_squared() < 0.0004:
		direction = planar_vec
	direction = direction.normalized()

	# Живое фланговое обхождение и расталкивание толпы (чтобы не шли вереницей по прямой!)
	if not _crawling and not data.is_boss and _rush_timer <= 0.0 and planar_distance > 2.4 and planar_distance < 7.2:
		var side_vec: Vector3 = direction.cross(Vector3.UP) * _flank_side
		direction = (direction + side_vec * 0.36).normalized()
	if not _crawling:
		var sep: Vector3 = _compute_neighbor_separation()
		if not sep.is_zero_approx():
			direction = (direction + sep * 0.65).normalized()

	var speed: float = 0.25 if _crawling else (0.58 if _leg_pain > 0.0 else 1.0)
	if _crawling:
		speed *= _limbs.crawl_pull_speed()
	elif _rush_timer > 0.0:
		speed *= (1.92 if drags_sword else 1.98)
	var motion: Vector3 = direction * data.move_speed * move_speed_multiplier * speed
	_face(planar_vec if planar_distance < 4.5 else direction)
	velocity.x = motion.x
	velocity.z = motion.z


func _melee_slot_available() -> bool:
	var parent: Node = get_parent()
	if data.is_boss or _uses_bow() or parent == null or not parent.has_meta(&"stagger_melee") or not is_instance_valid(target):
		return true
	for actor: Node in parent.get_children():
		var ally := actor as BaseEnemy
		if ally == null or ally == self or ally.target != target or ally._uses_bow():
			continue
		if ally.state in [State.WINDUP, State.ATTACK] or ally._leap_active:
			if ally.global_position.distance_squared_to(target.global_position) < 6.0 * 6.0:
				return false
	return true


func _compute_neighbor_separation() -> Vector3:
	var parent: Node = get_parent()
	if parent == null:
		return Vector3.ZERO
	var push := Vector3.ZERO
	for node: Node in parent.get_children():
		if node == self or not (node is BaseEnemy):
			continue
		var other: BaseEnemy = node as BaseEnemy
		if other.state == State.DEAD:
			continue
		var diff: Vector3 = global_position - other.global_position
		diff.y = 0.0
		var d2: float = diff.length_squared()
		if d2 > 0.001 and d2 < 2.89:
			push += diff.normalized() * (1.7 - sqrt(d2))
	return push.limit_length(1.2)


func _retreat(offset: Vector3) -> bool:
	var away := Vector3(-offset.x, 0.0, -offset.z).normalized()
	var direction: Vector3 = (away + away.cross(Vector3.UP) * _evade_side * 0.72).normalized()
	if direction.is_zero_approx() or test_move(global_transform, direction * 0.56):
		return false
	var floor_test: Vector3 = global_position + direction * 0.52
	var ray := PhysicsRayQueryParameters3D.create(floor_test + Vector3.UP * 0.22, floor_test + Vector3.DOWN * 0.34, WORLD_MASK)
	if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return false
	_face(offset)
	var spd: float = data.move_speed * move_speed_multiplier * 1.48
	velocity.x = direction.x * spd
	velocity.z = direction.z * spd
	return true


func _has_attack_line() -> bool:
	var height: float = 0.42 if _crawling else 1.0
	var start: Vector3 = global_position + Vector3.UP * height
	var end: Vector3 = target.global_position + Vector3.UP * height
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(start, end, WORLD_MASK)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _face(direction: Vector3) -> void:
	if Vector2(direction.x, direction.z).length_squared() > 0.0001:
		var desired: float = atan2(-direction.x, -direction.z)
		var turn_rate: float = 8.8 if (_rush_timer > 0.0 or _leap_active) else 6.8
		rotation.y = desired if state == State.EMERGING else rotate_toward(rotation.y, desired, get_physics_process_delta_time() * turn_rate)


func _overhead_cut() -> bool:
	return drags_sword and not _uses_close_attack()


func _contact_time() -> float:
	if _timing != null:
		return _timing.contact
	if _overhead_cut():
		return OVERHEAD_CONTACT
	return CRAWL_CONTACT_TIME if _crawling else SWORD_CONTACT_TIME


func _attack_duration() -> float:
	if _timing != null:
		return _timing.contact + _timing.recovery
	if _overhead_cut():
		return OVERHEAD_CONTACT + OVERHEAD_RECOVERY
	return CRAWL_ATTACK_DURATION if _crawling else ATTACK_DURATION


func _uses_close_attack() -> bool:
	return _crawling or _missing_right_arm or (projectile_scene != null and _missing_left_arm)


func _uses_bow() -> bool:
	return projectile_scene != null and not _uses_close_attack()


func _attack_reach() -> float:
	if not _uses_close_attack():
		return data.attack_range
	return BITE_REACH if _missing_right_arm and _missing_left_arm else CLAW_REACH


func _place_sword_hitbox(yaw: float) -> void:
	_hitbox.rotation.y = yaw
	_hitbox.position = Vector3.UP * 1.24 - _hitbox.basis.z * (_attack_shape.size.z * 0.5)


func _change_state(next_state: State) -> void:
	var prev_state: State = state
	state = next_state
	if prev_state != State.EMERGING and prev_state != State.DEAD and next_state != State.DEAD and next_state != State.EMERGING:
		_limbs.begin_pose_blend(0.11 if next_state == State.ATTACK else 0.15)
	if drags_sword and state != State.CHASE:
		_sounds.set_blade_drag(false, Vector3.ZERO)
	if state != State.ATTACK:
		_timing = null
	if state == State.WINDUP and not _uses_close_attack() and is_instance_valid(target):
		var offset: Vector3 = to_local(target.global_position)
		offset.y = 0.0
		_timing = _limbs.begin_attack(offset.length(), offset.normalized().x)
		if _timing != null:
			_attack_shape.size = Vector3(_timing.width, 0.76, _timing.reach)
			_place_sword_hitbox(0.0)
		elif not _uses_bow():
			_attack_shape.size = Vector3(1.15, 1.38, data.attack_range)
			_hitbox.rotation.y = 0.0
			_hitbox.position = Vector3(0, 0.95, -data.attack_range * 0.5)
	_elapsed = 0.0
	_attack_committed = false
	_blade_released = false
	_blade_landed = false
	_windup_cued = false
	if state != State.WINDUP and state != State.ATTACK:
		_sounds.cancel_attack()
	_windup_marker.visible = false

	_hitbox.set_deferred(&"monitoring", false)
	if state != State.DEAD:
		_update_attack_pose()
	if state == State.ATTACK:
		if is_instance_valid(target):
			var to_t: Vector3 = target.global_position - global_position
			to_t.y = 0.0
			_lunge_direction = to_t.normalized() if to_t.length_squared() > 0.01 else -global_basis.z
		else:
			_lunge_direction = -global_basis.z
		if _uses_bow():
			_commit_attack()
		elif _timing == null and not _uses_close_attack() and not _overhead_cut():
			_sounds.play_release(false)


func _update_attack_pose() -> void:
	match state:
		State.STUNNED:
			_limbs.stagger(_elapsed / maxf(0.01, _stun_duration))
		State.WINDUP:
			var progress: float = clampf(_elapsed / maxf(_windup_time(), 0.001), 0.0, 1.0)
			if _timing != null:
				_limbs.sword_pose(_timing, _elapsed - _windup_time())
			elif _overhead_cut():
				_limbs.brace_sword(clampf(_elapsed / data.parryable_window_start, 0.0, 1.0))
			elif _uses_close_attack():
				_limbs.close_attack_pose(smoothstep(0.0, 0.82, progress), 0.0, _missing_left_arm, _missing_right_arm)
			else:
				_limbs.wind_up(progress)
			var is_archer: bool = _uses_bow()
			var cue_progress: float = SkeletonAttackPose.BOW_DRAW_START if is_archer else 0.0
			if _timing != null:
				cue_progress = 0.21 if _timing == Blade.THRUST else 0.31
			elif _overhead_cut():
				cue_progress = 0.19
			elif _crawling:
				cue_progress = CRAWL_WINDUP_CUE
			if not _windup_cued and progress >= cue_progress:
				_windup_cued = true
				if _timing != null:
					_sounds.play_sword_prep(_timing == Blade.THRUST)
				elif _crawling:
					_sounds.play_crawl_windup()
				elif _uses_close_attack():
					_sounds.play_unarmed_windup()
				else:
					_sounds.play_windup(is_archer)
		State.ATTACK:
			var duration: float = _attack_duration()
			var progress: float = clampf(_elapsed / duration, 0.0, 1.0)
			var contact: float = _contact_time() / duration
			if _timing != null:
				_limbs.sword_pose(_timing, _elapsed)
			elif _overhead_cut():
				_limbs.overhead_cut(progress, contact)
			elif _uses_close_attack():
				var thrust: float = smoothstep(0.0, contact, progress)
				var recover: float = 1.0 - smoothstep(contact, 1.0, progress)
				_limbs.close_attack_pose(1.0 - thrust, thrust * recover, _missing_left_arm, _missing_right_arm)
			else:
				_limbs.swing(progress, contact)
		_:
			_limbs.locomotion()


func _commit_attack() -> void:
	_attack_committed = true
	_windup_marker.hide()
	if not _uses_bow():
		if is_instance_valid(target) and _has_attack_line():
			_hitbox.set_active(true)
	else:
		_shoot()


func _shoot() -> void:
	if not is_instance_valid(target):
		return
	var bow: ArcherBow = _limbs.bow
	var launch: Vector3 = bow.arrow_tip.global_position if bow != null else global_position + Vector3.UP * 1.15
	# Упреждение стрельбы по движущемуся игроку (кайт вбок не даёт 100% бесплатного уворота!)
	var dist: float = launch.distance_to(target.global_position)
	var flight_t: float = clampf(dist / EnemyProjectile.HORIZONTAL_SPEED, 0.08, 1.15)
	var aim_point: Vector3 = target.global_position + Vector3.UP + _target_velocity * (flight_t * 0.68)
	if bow == null:
		launch += (aim_point - launch).normalized() * 0.6
	var projectile: EnemyProjectile = projectile_scene.instantiate() as EnemyProjectile
	projectile.position = get_parent_node_3d().to_local(launch)
	projectile.velocity = EnemyProjectile.launch_velocity(launch, aim_point)
	projectile.owner_actor = self
	projectile.damage_data = _hitbox.damage_data
	get_parent().add_child(projectile)
	_sounds.play_release(true)


func _on_limb_hit(damage: DamageData, zone: StringName, limb: HurtboxComponent) -> void:
	if state == State.DEAD or not limb.dismemberable or damage.amount <= 0.0:
		return
	if damage.amount >= _health.current_hp:
		return
	if not damage.can_dismember or not (damage.is_heavy or damage.is_execution):
		return
	limb.dismemberable = false
	limb.set_deferred(&"monitorable", false)
	limb.hide()
	_injure(zone, damage)
	_scatter_limb.call_deferred(limb, global_position, Vector3.ZERO)
	EventBus.enemy_dismembered.emit(self, zone, damage.hit_point)


func _injure(zone: StringName, damage: DamageData) -> void:
	match zone:
		&"arm_r":
			_missing_right_arm = true
		&"arm_l":
			_missing_left_arm = true
		&"leg_l", &"leg_r":
			_crawling = true
		&"head", &"torso":
			_terminal = damage.duplicate() as DamageData
			_terminal_delay = 0.48 if zone == &"head" else 0.04
	if _uses_close_attack():
		_leap_active = false
		_backdash_active = false
		_rush_timer = 0.0
		_limbs.drag_stance = false
		_sounds.set_blade_drag(false, Vector3.ZERO)
		_drop_weapon.call_deferred()
		_configure_close_attack.call_deferred()
	if state in [State.ATTACK, State.WINDUP]:
		_change_state(State.CHASE)


func _configure_close_attack() -> void:
	_hitbox.rotation.y = 0.0
	var reach: float = _attack_reach()
	_attack_shape.size = Vector3(0.88, 0.80, reach)
	_hitbox.position = Vector3(0, lerpf(0.99, 0.44, _crawl), -reach * 0.5)
	var damage_scale: float = 0.48 if _missing_left_arm and _missing_right_arm else 0.65
	_hitbox.damage_data.amount = data.attack_damage * damage_multiplier * damage_scale


func _drop_weapon() -> void:
	var weapon: Node3D = _limbs.bow if projectile_scene != null else _limbs.get_node_or_null("ArmRight/Pose/Sword")
	if weapon == null or not _limbs.is_ancestor_of(weapon):
		return
	if weapon is ArcherBow:
		(weapon as ArcherBow).set_draw(0.0, false)
		_limbs.bow = null
	else:
		_limbs.release_grip()
	weapon.show()
	var center := Vector3(-0.19, -0.234, -0.22) if weapon is ArcherBow else Vector3(0.29, -0.18, -0.24)
	var size := Vector3(0.1, 1.30, 0.14) if weapon is ArcherBow else Vector3(0.74, 0.17, 0.20)
	var body: RigidBody3D = SkeletonBoneEffects.scatter_part(get_parent_node_3d(), weapon, global_position, size, -global_basis.z, center)
	# Only actual skeletal blades are trophies. The king drops a mace.
	if not weapon is ArcherBow and not data.is_boss and not get_parent().has_meta(&"corpse_loot"):
		body.add_to_group(&"fallen_skeleton_blade")
	SkeletonCombatAudio.watch_landing(body, not weapon is ArcherBow)


func _advance_injuries(delta: float) -> void:
	if _terminal != null:
		_terminal_delay -= delta
		if _terminal_delay <= 0.0:
			_terminal.amount = _health.current_hp
			_health.apply_damage(_terminal)
	if _crawling:
		_crawl = move_toward(_crawl, 1.0, delta * 3.2)
		_limbs.lower_body(_crawl)
		_hitbox.position.y = lerpf(0.99, 0.44, _crawl)
		_windup_marker.position.y = lerpf(_standing_marker_height, 0.91, _crawl)
		_body_shape.position.y = lerpf(0.95, 0.42, _crawl)
		(_body_shape.shape as CapsuleShape3D).height = _body_shape.position.y * 2.0


func _on_damaged(damage: DamageData) -> void:
	# Хардкор: вооружённый мечник может спарировать лёгкий удар игрока и пойти в быструю контратаку!
	if not damage.is_heavy and not damage.is_execution and not _missing_right_arm and not _crawling \
			and not _leap_active and projectile_scene == null and state in [State.IDLE, State.CHASE] \
			and _guard_parry_cooldown <= 0.0 and randf() < 0.26:
		_guard_parry_cooldown = 4.2
		_health.heal(damage.amount)
		_sounds.parried()
		if is_instance_valid(damage.source) and damage.source.has_method("add_camera_shake"):
			damage.source.call("add_camera_shake", 0.24)
			var c: Variant = damage.source.get("combat")
			if c != null and c.has_method("add_movement_impulse"):
				c.call("add_movement_impulse", Vector3(0.06, 0.05, 0.14), Vector3(0.32, -0.22, 0.22))
		_change_state(State.WINDUP)
		_elapsed = _windup_time() * 0.42
		return

	# Хардкор: резкий живой отскок вбок с наклоном корпуса после попадания
	if not _crawling and not data.is_boss and not _leap_active and _combat_dodge_cooldown <= 0.0 \
			and state != State.STUNNED and randf() < 0.30:
		_combat_dodge_cooldown = 3.0
		_combat_dodge_timer = 0.26
		_combat_dodge_side = -1.0 if randf() < 0.5 else 1.0
		_combat_dodge_dir = (global_basis.x * _combat_dodge_side * 0.88 + global_basis.z * 0.48).normalized()

	$Equipment.impact(damage.limb_zone, damage.is_heavy)
	var point: Vector3 = damage.hit_point if not damage.hit_point.is_zero_approx() else global_position + Vector3.UP
	_emit_bone_chips.call_deferred(point, damage.hit_normal, 16 if damage.is_heavy else 9)
	var local_direction: Vector3 = global_basis.inverse() * -damage.hit_normal
	_limbs.react_to_hit(Vector2(local_direction.x, local_direction.z), damage.is_heavy, damage.limb_zone == &"head", damage.limb_zone)
	if damage.limb_zone in [&"leg_l", &"leg_r"]:
		_leg_pain = 1.35


func _on_died(damage: DamageData) -> void:
	_leap_active = false
	_backdash_active = false
	_rush_timer = 0.0
	_change_state(State.DEAD)
	$ContactShadow.hide()
	velocity = Vector3.ZERO
	set_deferred(&"collision_layer", 0)
	set_deferred(&"collision_mask", 0)
	for limb: Node in _limbs.get_children():
		limb.set_deferred(&"monitorable", false)

	_kneel = not damage.is_heavy and not _crawling and damage.limb_zone != &"head"
	if _kneel:
		_limbs.capture_upper_body()
	_shatter = damage.is_execution or _terminal != null
	_death_origin = global_position
	_death_basis = global_basis
	_death_direction = Vector3(-damage.hit_normal.x, 0.0, -damage.hit_normal.z)
	if _kneel:
		_death_direction = -global_basis.z
	if _death_direction.length_squared() < 0.01:
		_death_direction = global_basis.z
	_death_direction = _death_direction.normalized()

	var reward: int = roundi(data.souls_reward * souls_multiplier)
	EventBus.enemy_killed.emit(self, damage.is_execution, reward)


func _advance_death() -> void:
	if _scattered:
		if _elapsed >= DEATH_FALL_TIME + DEATH_SCATTER_TIME:
			queue_free()
		return

	if _death_axis.is_zero_approx():
		var start: Vector3 = _death_origin + Vector3.UP * 0.55
		var clearance: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(start, start + _death_direction * 1.9, WORLD_MASK)
		if not get_world_3d().direct_space_state.intersect_ray(clearance).is_empty():
			_death_direction = -_death_direction
		var local_direction: Vector3 = _death_basis.inverse() * _death_direction
		_death_axis = Vector3(local_direction.z, 0.0, -local_direction.x).normalized()

	var progress: float = clampf(_elapsed / DEATH_FALL_TIME, 0.0, 1.0)
	if _kneel:
		_limbs.buckle(smoothstep(0.0, 0.82, progress))
	var tilt: float = 72.0 if _shatter else (32.0 if _kneel else 53.0)
	global_basis = _death_basis * Basis(_death_axis, deg_to_rad(tilt) * pow(progress, 1.65))
	global_position = _death_origin + Vector3.UP * (0.25 * sin(progress * PI * 0.5))
	if progress >= 1.0:
		_scatter_corpse()


func _scatter_corpse() -> void:
	_scattered = true
	var parent: Node3D = get_parent_node_3d()
	_drop_weapon()
	var kick: Vector3 = _death_direction * (1.6 if _shatter else 0.75)
	var parts: Dictionary[StringName, RigidBody3D] = {}
	for child: Node in _limbs.get_children():
		var limb: HurtboxComponent = child as HurtboxComponent
		if limb.visible:
			var body: RigidBody3D = _scatter_limb(limb, _death_origin, kick)
			if body != null:
				parts[limb.limb_zone] = body
	if not _shatter:
		SkeletonBoneEffects.link_fall(parts, DEATH_SCATTER_TIME * 0.88)
	var scatter_point: Vector3 = _death_origin + _death_direction * 0.95 + Vector3.UP * 0.25
	_emit_bone_chips(scatter_point, Vector3.UP, 24)
	_sounds.play_scatter(parent, scatter_point)
	hide()


func _scatter_limb(limb: HurtboxComponent, pivot: Vector3, kick: Vector3) -> RigidBody3D:
	var part: Node3D = limb.get_node_or_null("Pose/Model") as Node3D
	if limb.limb_zone in [&"leg_l", &"leg_r"]:
		var leg: Node3D = $LegLeft if limb.limb_zone == &"leg_l" else $LegRight
		part = leg.get_node_or_null("leg")
	if part == null:
		return null
	var collider: CollisionShape3D = limb.get_node("CollisionShape3D") as CollisionShape3D
	var size: Vector3 = (collider.shape as BoxShape3D).size
	return SkeletonBoneEffects.scatter_part(get_parent_node_3d(), part, pivot, size, kick)


func _emit_bone_chips(point: Vector3, direction: Vector3, count: int) -> void:
	SkeletonBoneEffects.spray(get_parent_node_3d(), point, direction, count)
