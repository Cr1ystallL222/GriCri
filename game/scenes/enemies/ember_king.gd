class_name EmberKing
extends BaseEnemy

## Король Тлеющих Углей — полноценный агрессивный босс, которого невозможно
## бесконечно кайтить назад:
##  1. Прыжковый метеоритный удар (Blazing Leap Slam) с упреждением и AoE-взрывом.
##  2. Веер огненных ударных волн по земле (Molten Ground Wave Slash) на средней/дальней дистанции.
##  3. Мощный AoE-удар булавой о землю (Ember Ground Slam) + выпады вперёд в ближнем бою.
##  4. Переход во 2-ю фазу (<55% HP) с рёвом, огненной вспышкой и ускоренными сериями.

enum BossAction { NONE, LEAP_SLAM, FIRE_WAVE, ENRAGE_ROAR }

const Pose := preload("res://scenes/enemies/ember_king_pose.gd")
const Meter := preload("res://scenes/ui/ember_king_meter.tscn")
const WaveScript := preload("res://scenes/enemies/ember_wave.gd")
const IntroCinematic := preload("res://scenes/player/boss_intro_cinematic.gd")

const RISE_TIME: float = 4.55
const BURST_RADIUS: float = 4.7
const BURST_WINDUP: float = 1.28

const LEAP_TELEGRAPH: float = 0.42
const LEAP_FLIGHT: float = 0.60
const LEAP_RECOVER: float = 0.48
const LEAP_PEAK_HEIGHT: float = 2.85

const WAVE_WINDUP: float = 0.54
const WAVE_DURATION: float = 1.04
const ENRAGE_DURATION: float = 1.18

var _burst: bool = false
var _strikes: int = 0
var _slam_fx_triggered: bool = false

var _boss_action: BossAction = BossAction.NONE
var _action_time: float = 0.0
var _boss_leap_cd: float = 2.2
var _boss_wave_cd: float = 3.8
var _boss_sprint_timer: float = 0.0
var _enraged: bool = false
var _enrage_nova_done: bool = false

var _leap_start: Vector3 = Vector3.ZERO
var _leap_target: Vector3 = Vector3.ZERO
var _leap_impact_done: bool = false
var _wave_fired: bool = false

var _burst_shape := CylinderShape3D.new()
var _ring: MeshInstance3D
var _wave: MeshInstance3D
var _wave_material := StandardMaterial3D.new()
var _ring_material := StandardMaterial3D.new()
var _meter: CanvasLayer
var _intro_cinematic: IntroCinematic
var _preplaced_intro: bool = false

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
	_meter = Meter.instantiate() as CanvasLayer
	add_child(_meter)
	_health.health_changed.connect(_refresh_meter)
	_meter.hide()
	EventBus.player_died.connect(_meter.hide)
	_refresh_meter(_health.current_hp, _health.max_hp)


func wait_on_throne() -> void:
	_preplaced_intro = true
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
	if is_instance_valid(target):
		_face(target.global_position - global_position)
	_king.position.y = 0.0 if _preplaced_intro else -2.45
	_king.rise(0.0)
	_king.appearance.set_heat(0.85)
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
	if not _preplaced_intro:
		var breach: float = smoothstep(0.04, 0.34, progress)
		_king.position.y = lerpf(-2.45, 0.0, breach)
	var rise: float = progress if _preplaced_intro else smoothstep(0.30, 0.96, progress)
	_king.rise(rise)
	_king.appearance.set_heat(0.35 + 0.65 * sin(clampf(progress, 0.0, 1.0) * PI))
	_king.roar_intensity = smoothstep(0.76, 0.88, progress) * (1.0 - smoothstep(0.92, 1.0, progress))
	if not _emergence_cued and progress >= 0.14:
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

	# Выбор спецспособности при погоне: если игрок держит дистанцию или отходит назад — босс ПЕРЕХВАТЫВАЕТ!
	if state == State.CHASE and is_instance_valid(target):
		var to_player: Vector3 = target.global_position - global_position
		to_player.y = 0.0
		var dist: float = to_player.length()
		var kite_speed: float = to_player.normalized().dot(_target_velocity) if dist > 0.01 else 0.0
		var kiting: bool = kite_speed > 1.1
		if dist >= 4.2 and dist <= 16.5 or (kiting and dist >= 3.5):
			if _boss_leap_cd <= 0.0:
				_start_leap_slam()
				return
			elif _boss_wave_cd <= 0.0:
				_start_fire_wave()
				return
			elif _boss_sprint_timer <= 0.0:
				_boss_sprint_timer = 1.65

	# В спринт-режиме босс бежит с горящей булавой и не отстаёт от игрока
	if _boss_sprint_timer > 0.0 and state == State.CHASE:
		_rush_timer = maxf(_rush_timer, 0.25)

	super._physics_process(delta)

	var horiz_spd: float = Vector2(velocity.x, velocity.z).length()
	var twist_imp: float = 1.0 if state == State.ATTACK else 0.0
	_king.update_cloak(delta, clampf(horiz_spd / 4.2, 0.0, 1.0), 0.0, twist_imp)

	if state in [State.WINDUP, State.ATTACK] and _burst:
		var landed: bool = state == State.ATTACK and _elapsed >= _contact_time()
		if landed and not _slam_fx_triggered:
			_slam_fx_triggered = true
			_trigger_slam_shockwave_fx(global_position, BURST_RADIUS)
		var fade: float = 1.0 - smoothstep(0.0, 0.36, _elapsed - _contact_time()) if landed else 1.0
		var charge: float = smoothstep(0.0, BURST_WINDUP, _elapsed) if state == State.WINDUP else 1.0
		_ring.visible = fade > 0.0
		_ring_material.albedo_color.a = (0.36 + charge * 0.48) * fade
		_ring_material.emission_energy_multiplier = 0.8 + charge * 1.6 + (2.5 * fade if landed else 0.0)
		var wave_progress: float = smoothstep(0.0, 0.28, _elapsed - _contact_time()) if landed else 0.0
		_wave.visible = landed and fade > 0.0
		_wave.scale = Vector3(1, 0.75, 1) * lerpf(0.14, 1.08, wave_progress)
		_wave_material.albedo_color.a = 0.92 * fade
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
	move_speed_multiplier *= 1.24
	_king.begin_pose_blend(0.12)
	_sounds.play_emergence()


func _start_leap_slam() -> void:
	_boss_action = BossAction.LEAP_SLAM
	_action_time = 0.0
	_leap_impact_done = false
	_boss_leap_cd = 3.5 if _enraged else 4.9
	_boss_sprint_timer = 0.0
	_burst = false
	_hitbox.set_active(false)
	_windup_marker.hide()
	_leap_start = global_position
	_leap_target = _compute_safe_leap_target()
	_king.begin_pose_blend(0.12)
	_sounds.play_windup(false)


func _start_fire_wave() -> void:
	_boss_action = BossAction.FIRE_WAVE
	_action_time = 0.0
	_wave_fired = false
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
			if p >= 0.36 and not _enrage_nova_done:
				_enrage_nova_done = true
				_trigger_slam_shockwave_fx(global_position, BURST_RADIUS * 1.15)
				_deal_aoe_slam_damage(global_position, BURST_RADIUS * 0.85, data.attack_damage * 0.55)
			_ring.visible = p >= 0.25 and p < 0.92
			_ring_material.albedo_color.a = (1.0 - smoothstep(0.45, 0.92, p)) * 0.85
			_wave.visible = p >= 0.36 and p < 0.85
			_wave.scale = Vector3(1, 0.85, 1) * lerpf(0.15, 1.25, smoothstep(0.36, 0.85, p))
			_wave_material.albedo_color.a = (1.0 - smoothstep(0.36, 0.85, p)) * 0.95
			if p >= 1.0:
				_finish_boss_action()

		BossAction.LEAP_SLAM:
			var total: float = LEAP_TELEGRAPH + LEAP_FLIGHT + LEAP_RECOVER
			if _action_time < LEAP_TELEGRAPH:
				var p0: float = _action_time / LEAP_TELEGRAPH
				if is_instance_valid(target):
					_face(target.global_position - global_position)
					_leap_target = _compute_safe_leap_target()
				_king.advance_motion(delta, 0.0)
				_king.boss_leap_slam(0, p0)
				_king.appearance.set_heat(0.55 + 0.45 * p0)
				_king.update_cloak(delta, 0.35, 0.0, 0.0)
				_ring.visible = true
				_ring.global_position = Vector3(_leap_target.x, _leap_start.y + 0.05, _leap_target.z)
				_ring_material.albedo_color.a = 0.25 + 0.55 * p0
				_ring_material.emission_energy_multiplier = 1.1 + 1.4 * p0
				_wave.hide()
			elif _action_time < LEAP_TELEGRAPH + LEAP_FLIGHT:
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
				_ring.global_position = Vector3(_leap_target.x, _leap_start.y + 0.05, _leap_target.z)
				_ring_material.albedo_color.a = 0.85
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
					_deal_aoe_slam_damage(global_position, BURST_RADIUS, data.attack_damage * damage_multiplier * 1.15)
				_king.advance_motion(delta, 0.0)
				_king.boss_leap_slam(2, p2)
				_king.appearance.set_heat(1.0 - p2 * 0.55)
				_king.update_cloak(delta, 0.2, 0.0, 0.0)
				var fade: float = 1.0 - smoothstep(0.0, 0.72, p2)
				_ring.visible = fade > 0.0
				_ring_material.albedo_color.a = 0.85 * fade
				_wave.visible = fade > 0.0
				_wave.scale = Vector3(1, 0.85, 1) * lerpf(0.16, 1.15, smoothstep(0.0, 0.60, p2))
				_wave_material.albedo_color.a = 0.95 * fade
				if _action_time >= total:
					_finish_boss_action()

		BossAction.FIRE_WAVE:
			var p: float = clampf(_action_time / WAVE_DURATION, 0.0, 1.0)
			if p < 0.48 and is_instance_valid(target):
				_face(target.global_position - global_position)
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


func _finish_boss_action() -> void:
	_boss_action = BossAction.NONE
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
	var base_dir: Vector3 = (target.global_position + _target_velocity * 0.25) - global_position
	base_dir.y = 0.0
	if base_dir.length_squared() < 0.01:
		base_dir = -global_basis.z
	base_dir = base_dir.normalized()

	var spread: float = 20.0 if _enraged else 14.0
	var angles: Array[float] = [-spread, 0.0, spread]
	var spd: float = 17.2 if _enraged else 14.8
	var dmg: float = data.attack_damage * damage_multiplier * 0.72
	for deg: float in angles:
		var dir: Vector3 = base_dir.rotated(Vector3.UP, deg_to_rad(deg))
		var wave_node: EmberWave = WaveScript.new() as EmberWave
		wave_node.owner_actor = self
		wave_node.direction = dir
		wave_node.speed = spd
		wave_node.damage_amount = dmg
		root.add_child(wave_node)
		wave_node.global_position = Vector3(global_position.x, global_position.y + 0.04, global_position.z) + dir * 1.45

	if target.has_method("add_camera_shake"):
		target.call("add_camera_shake", 0.30)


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


func _trigger_slam_shockwave_fx(center: Vector3, _radius: float = BURST_RADIUS) -> void:
	if is_instance_valid(target) and target.has_method("add_camera_shake"):
		var dist: float = center.distance_to(target.global_position)
		if dist < 16.0:
			target.call("add_camera_shake", clampf(0.75 - dist * 0.035, 0.18, 0.75))
	var root: Node = get_tree().current_scene
	if root == null:
		return
	var sparks: CPUParticles3D = CPUParticles3D.new()
	var ember_mesh: BoxMesh = BoxMesh.new()
	ember_mesh.size = Vector3(0.15, 0.15, 0.15)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.45, 0.08)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.34, 0.04)
	mat.emission_energy_multiplier = 2.8
	ember_mesh.material = mat
	sparks.mesh = ember_mesh
	sparks.amount = 44
	sparks.one_shot = true
	sparks.explosiveness = 0.96
	sparks.lifetime = 0.72
	sparks.direction = Vector3.UP
	sparks.spread = 86.0
	sparks.initial_velocity_min = 4.8
	sparks.initial_velocity_max = 11.8
	sparks.gravity = Vector3(0.0, -14.5, 0.0)
	sparks.emitting = true
	root.add_child(sparks)
	sparks.global_position = center + Vector3(0.0, 0.25, 0.0)
	get_tree().create_timer(1.25).timeout.connect(sparks.queue_free)


func _change_state(next_state: State) -> void:
	if next_state == State.WINDUP:
		_strikes += 1
		_slam_fx_triggered = false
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
	super.on_parried(stun_duration * 0.78)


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
	var geometry := TorusMesh.new()
	geometry.inner_radius = (BURST_RADIUS - 0.07) / scale.y
	geometry.outer_radius = BURST_RADIUS / scale.y
	geometry.rings = 64
	geometry.ring_segments = 8
	_ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_material.albedo_color = Color(1.0, 0.29, 0.065, 0.45)
	_ring_material.emission_enabled = true
	_ring_material.emission = Color(1.0, 0.26, 0.036)
	_ring = MeshInstance3D.new()
	_ring.mesh = geometry
	_ring.material_override = _ring_material
	_ring.position.y = 0.038
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	_ring.hide()

	var pulse := TorusMesh.new()
	pulse.inner_radius = (BURST_RADIUS - 0.27) / scale.y
	pulse.outer_radius = BURST_RADIUS / scale.y
	pulse.rings = 64
	pulse.ring_segments = 8
	_wave_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wave_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wave_material.albedo_color = Color(1.0, 0.47, 0.12, 0.86)
	_wave_material.emission_enabled = true
	_wave_material.emission = Color(1.0, 0.28, 0.015)
	_wave_material.emission_energy_multiplier = 1.85
	_wave = MeshInstance3D.new()
	_wave.mesh = pulse
	_wave.material_override = _wave_material
	_wave.position.y = 0.095
	_wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wave)
	_wave.hide()
