class_name BaseEnemy
extends CharacterBody3D

enum State { IDLE, CHASE, WINDUP, ATTACK, STUNNED, DEAD, EMERGING }

const Blade := preload("res://scenes/enemies/sword_motion.gd")
const WORLD_MASK: int = 1
const OVERHEAD_CONTACT: float = 0.22
const OVERHEAD_RECOVERY: float = 1.25
const ATTACK_DURATION: float = 0.4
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
var _guard_parry_cooldown: float = 2.0
var _elapsed: float = 0.0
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
	if emerge_on_spawn:
		_start_emergence()


func _physics_process(delta: float) -> void:
	_elapsed += delta
	_evade_delay = maxf(0.0, _evade_delay - delta)
	_evade_time = maxf(0.0, _evade_time - delta)
	_combat_dodge_cooldown = maxf(0.0, _combat_dodge_cooldown - delta)
	_guard_parry_cooldown = maxf(0.0, _guard_parry_cooldown - delta)
	if _combat_dodge_timer > 0.0:
		_combat_dodge_timer = maxf(0.0, _combat_dodge_timer - delta)
		move_and_collide(_combat_dodge_dir * (8.8 * delta))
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
	velocity.x = 0.0
	velocity.z = 0.0
	if not is_on_floor():
		velocity += get_gravity() * delta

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
				_windup_marker.visible = is_parryable()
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
				# The body follows the reach through move_and_slide, so a lunge
				# into a player or wall stops at the collider.
				var surge: float = 2.45 * sin(PI * _elapsed / contact)
				velocity.x = _lunge_direction.x * surge
				velocity.z = _lunge_direction.z * surge
			if not _uses_bow():
				if _timing == Blade.SWEEP:
					_place_sword_hitbox(Blade.sweep_angle(_elapsed))
				if not _attack_committed and _elapsed >= contact:
					_commit_attack()
				var active: float = _timing.active if _timing != null else SWORD_ACTIVE_TIME
				if _elapsed >= contact + active and _hitbox.monitoring:
					_hitbox.set_active(false)
			if _elapsed >= _attack_duration():
				_change_state(State.CHASE)
		State.STUNNED:
			if _elapsed >= _stun_duration:
				_change_state(State.CHASE)
	move_and_slide()
	var travel: Vector3 = get_position_delta()
	var planar_distance: float = Vector2(travel.x, travel.z).length() if state == State.CHASE else 0.0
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


func _tracks_target() -> bool:
	if _timing != null:
		return _elapsed < _timing.windup
	return not _overhead_cut() or _elapsed < data.parryable_window_start


func _windup_time() -> float:
	return _timing.windup + _timing.hold if _timing != null else data.windup_time


func is_parryable() -> bool:
	if _timing != null:
		return state == State.WINDUP and _elapsed >= _timing.windup * 0.72 and _elapsed <= _windup_time()
	return state == State.WINDUP and _elapsed >= data.parryable_window_start \
		and _elapsed <= data.parryable_window_end


func is_parry_stunned() -> bool:
	return state == State.STUNNED


func on_parried(stun_duration: float) -> void:
	if state == State.DEAD or state == State.EMERGING or stun_duration <= 0.0:
		return
	_limbs.capture_upper_body()
	_sounds.parried()
	_stun_duration = stun_duration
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
		# Wait in the braced pose while someone occupies the spawn point.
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
	var planar_distance: float = Vector2(offset.x, offset.z).length()
	if _uses_bow() and planar_distance < 3.2 and _evade_delay <= 0.0:
		_evade_time = 0.44
		_evade_delay = 3.5
		_evade_side *= -1.0
	if _uses_bow() and _evade_time > 0.0 and _retreat(offset):
		return
	if _terminal != null and planar_distance < 1.0:
		_face(offset)
		return
	var height_limit: float = 0.57 if _crawling else 1.5
	var approach_range: float = CRAWL_LUNGE_RANGE if _crawling else _attack_reach()
	if _terminal == null and planar_distance <= approach_range and absf(offset.y) <= height_limit and _has_attack_line():
		_face(offset)
		_change_state(State.WINDUP)
		return

	if NavigationServer3D.map_get_iteration_id(_agent.get_navigation_map()) == 0:
		return
	if _agent.target_position.distance_squared_to(target.global_position) > 0.16 or _agent.is_navigation_finished():
		_agent.target_position = target.global_position
	if _agent.is_navigation_finished():
		return

	var direction: Vector3 = _agent.get_next_path_position() - global_position
	direction.y = 0.0
	var speed: float = 0.23 if _crawling else (0.55 if _leg_pain > 0 else 1.0)
	if _crawling:
		speed *= _limbs.crawl_pull_speed()
	var motion: Vector3 = direction.normalized() * data.move_speed * move_speed_multiplier * speed
	_face(direction)
	velocity.x = motion.x
	velocity.z = motion.z


func _retreat(offset: Vector3) -> bool:
	var away := Vector3(-offset.x, 0.0, -offset.z).normalized()
	var direction: Vector3 = (away + away.cross(Vector3.UP) * _evade_side * 0.6).normalized()
	if direction.is_zero_approx() or test_move(global_transform, direction * 0.52):
		return false
	var floor_test: Vector3 = global_position + direction * 0.48
	var ray := PhysicsRayQueryParameters3D.create(floor_test + Vector3.UP * 0.22, floor_test + Vector3.DOWN * 0.32, WORLD_MASK)
	if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return false
	_face(offset)
	velocity.x = direction.x * data.move_speed * move_speed_multiplier
	velocity.z = direction.z * data.move_speed * move_speed_multiplier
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
		rotation.y = desired if state == State.EMERGING else rotate_toward(rotation.y, desired, get_physics_process_delta_time() * 5.2)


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
	state = next_state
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
			_attack_shape.size = Vector3(1.05, 1.35, data.attack_range)
			_hitbox.rotation.y = 0.0
			_hitbox.position = Vector3(0, 0.95, -data.attack_range * 0.5)
	_elapsed = 0.0
	_attack_committed = false
	_blade_released = false
	_blade_landed = false
	_windup_cued = false
	if state != State.WINDUP and state != State.ATTACK:
		_sounds.cancel_attack()
	_windup_marker.visible = state == State.ATTACK and not _uses_bow()

	# Damage and parry callbacks can run while physics queries are being flushed.
	_hitbox.set_deferred(&"monitoring", false)
	if state != State.DEAD:
		_update_attack_pose()
	if state == State.ATTACK:
		if _crawling:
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
	var aim_point: Vector3 = target.global_position + Vector3.UP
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
	# Lethal hits leave the remaining model intact until it collapses.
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
	# Тяжёлые удары и пинки (is_heavy = true) всегда пробивают блок.
	if not damage.is_heavy and not damage.is_execution and not _missing_right_arm and not _crawling \
			and projectile_scene == null and state in [State.IDLE, State.CHASE] \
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
		_elapsed = data.windup_time * 0.42
		return

	# Хардкор: после попадания скелет может резко уклониться в сторону/назад
	if not _crawling and not data.is_boss and _combat_dodge_cooldown <= 0.0 and state != State.STUNNED and randf() < 0.30:
		_combat_dodge_cooldown = 3.2
		_combat_dodge_timer = 0.24
		var side: float = -1.0 if randf() < 0.5 else 1.0
		_combat_dodge_dir = (global_basis.x * side * 0.85 + global_basis.z * 0.55).normalized()

	$Equipment.impact(damage.limb_zone, damage.is_heavy)
	var point: Vector3 = damage.hit_point if not damage.hit_point.is_zero_approx() else global_position + Vector3.UP
	_emit_bone_chips.call_deferred(point, damage.hit_normal, 16 if damage.is_heavy else 9)
	var local_direction: Vector3 = global_basis.inverse() * -damage.hit_normal
	_limbs.react_to_hit(Vector2(local_direction.x, local_direction.z), damage.is_heavy, damage.limb_zone == &"head", damage.limb_zone)
	if damage.limb_zone in [&"leg_l", &"leg_r"]:
		_leg_pain = 1.35


func _on_died(damage: DamageData) -> void:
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
		# Prefer the direction of the blow, with room for the body to fall.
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
