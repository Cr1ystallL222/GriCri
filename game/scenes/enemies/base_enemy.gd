class_name BaseEnemy
extends CharacterBody3D

enum State { IDLE, CHASE, WINDUP, ATTACK, STUNNED, DEAD }

const WORLD_MASK: int = 1
const ATTACK_DURATION: float = 0.4
const SWORD_CONTACT_TIME: float = 0.10
const SWORD_ACTIVE_TIME: float = 0.17

@export_file("*.tres") var default_data_path: String
@export var projectile_scene: PackedScene

var data: EnemyData
var target: Node3D
var move_speed_multiplier: float = 1.0
var damage_multiplier: float = 1.0
var health_multiplier: float = 1.0
var souls_multiplier: float = 1.0
var state: State = State.IDLE

var _elapsed: float = 0.0
var _stun_duration: float = 0.0
var _attack_committed: bool = false

@onready var _health: HealthComponent = $Health
@onready var _agent: NavigationAgent3D = $NavigationAgent3D
@onready var _hitbox: HitboxComponent = $Hitbox
@onready var _limbs: SkeletonAttackPose = $Limbs
@onready var _windup_marker: MeshInstance3D = $WindupMarker


func _ready() -> void:
	if data == null and not default_data_path.is_empty():
		data = load(default_data_path) as EnemyData
	if data == null:
		data = EnemyData.new()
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

	var shape: BoxShape3D = ($Hitbox/CollisionShape3D as CollisionShape3D).shape as BoxShape3D
	shape = shape.duplicate() as BoxShape3D
	shape.size.z = data.attack_range
	($Hitbox/CollisionShape3D as CollisionShape3D).shape = shape
	_hitbox.position.z = -data.attack_range * 0.5


func _physics_process(delta: float) -> void:
	_elapsed += delta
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
				_face(target.global_position - global_position)
				_windup_marker.visible = is_parryable()
				if _elapsed >= data.windup_time:
					_change_state(State.ATTACK)
		State.ATTACK:
			if projectile_scene == null:
				if not _attack_committed and _elapsed >= SWORD_CONTACT_TIME:
					_commit_attack()
				if _elapsed >= SWORD_CONTACT_TIME + SWORD_ACTIVE_TIME and _hitbox.monitoring:
					_hitbox.set_active(false)
			if _elapsed >= ATTACK_DURATION:
				_change_state(State.CHASE)
		State.STUNNED:
			if _elapsed >= _stun_duration:
				_change_state(State.CHASE)
	move_and_slide()
	var travel: Vector3 = get_position_delta()
	var planar_distance: float = Vector2(travel.x, travel.z).length() if state == State.CHASE else 0.0
	_limbs.advance_motion(delta, planar_distance)
	_update_attack_pose()


func is_parryable() -> bool:
	return state == State.WINDUP and _elapsed >= data.parryable_window_start \
		and _elapsed <= data.parryable_window_end


func is_parry_stunned() -> bool:
	return state == State.STUNNED


func on_parried(stun_duration: float) -> void:
	if state == State.DEAD or stun_duration <= 0.0:
		return
	_stun_duration = stun_duration
	_change_state(State.STUNNED)


func _chase_target() -> void:
	if not is_instance_valid(target):
		_change_state(State.IDLE)
		return

	var offset: Vector3 = target.global_position - global_position
	var planar_distance: float = Vector2(offset.x, offset.z).length()
	if planar_distance <= data.attack_range and absf(offset.y) <= 1.5 and _has_attack_line():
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
	var motion: Vector3 = direction.normalized() * data.move_speed * move_speed_multiplier
	_face(direction)
	velocity.x = motion.x
	velocity.z = motion.z


func _has_attack_line() -> bool:
	var start: Vector3 = global_position + Vector3.UP
	var end: Vector3 = target.global_position + Vector3.UP
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(start, end, WORLD_MASK)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _face(direction: Vector3) -> void:
	if Vector2(direction.x, direction.z).length_squared() > 0.0001:
		rotation.y = atan2(-direction.x, -direction.z)


func _change_state(next_state: State) -> void:
	state = next_state
	_elapsed = 0.0
	_attack_committed = false
	_windup_marker.visible = state == State.ATTACK and projectile_scene == null

	# Damage and parry callbacks can run while physics queries are being flushed.
	_hitbox.set_deferred(&"monitoring", false)
	_update_attack_pose()
	if state == State.ATTACK and projectile_scene != null:
		_commit_attack()


func _update_attack_pose() -> void:
	match state:
		State.WINDUP:
			_limbs.wind_up(clampf(_elapsed / maxf(data.windup_time, 0.001), 0.0, 1.0))
		State.ATTACK:
			_limbs.swing(clampf(_elapsed / ATTACK_DURATION, 0.0, 1.0), SWORD_CONTACT_TIME / ATTACK_DURATION)
		_:
			_limbs.locomotion()


func _commit_attack() -> void:
	_attack_committed = true
	_windup_marker.hide()
	if projectile_scene == null:
		if is_instance_valid(target):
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


func _on_limb_hit(damage: DamageData, zone: StringName, limb: HurtboxComponent) -> void:
	if state == State.DEAD or not limb.dismemberable or damage.amount <= 0.0:
		return
	if not damage.can_dismember or not (damage.is_heavy or damage.is_execution):
		return
	limb.dismemberable = false
	limb.set_deferred(&"monitorable", false)
	limb.hide()
	EventBus.enemy_dismembered.emit(self, zone, damage.hit_point)


func _on_damaged(damage: DamageData) -> void:
	var local_direction: Vector3 = global_basis.inverse() * -damage.hit_normal
	_limbs.react_to_hit(Vector2(local_direction.x, local_direction.z), damage.is_heavy, damage.limb_zone == &"head")


func _on_died(damage: DamageData) -> void:
	_change_state(State.DEAD)
	set_physics_process(false)
	var reward: int = roundi(data.souls_reward * souls_multiplier)
	EventBus.enemy_killed.emit(self, damage.is_execution, reward)
	queue_free()
