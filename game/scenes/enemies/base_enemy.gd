class_name BaseEnemy
extends CharacterBody3D

enum State { IDLE, CHASE, WINDUP, ATTACK, STUNNED, DEAD }

const WORLD_MASK: int = 1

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
var _attack_duration: float = 0.4

@onready var _health: HealthComponent = $Health
@onready var _agent: NavigationAgent3D = $NavigationAgent3D
@onready var _hitbox: HitboxComponent = $Hitbox
@onready var _limbs: Node3D = $Limbs
@onready var _windup_marker: MeshInstance3D = $WindupMarker


func _ready() -> void:
	if data == null and not default_data_path.is_empty():
		data = load(default_data_path) as EnemyData
	if data == null:
		data = EnemyData.new()
	_health.reset_health(data.max_hp * health_multiplier)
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
			if projectile_scene == null and _elapsed >= 0.17 and _hitbox.monitoring:
				_hitbox.set_active(false)
			if _elapsed >= _attack_duration:
				_change_state(State.CHASE)
		State.STUNNED:
			if _elapsed >= _stun_duration:
				_change_state(State.CHASE)
	move_and_slide()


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
	_windup_marker.hide()

	# Damage and parry callbacks can run while physics queries are being flushed.
	_hitbox.set_deferred(&"monitoring", false)
	if state != State.ATTACK:
		return
	if projectile_scene == null:
		_hitbox.call_deferred(&"set_active", true)
	else:
		_shoot()


func _shoot() -> void:
	if not is_instance_valid(target):
		return
	var launch: Vector3 = global_position + Vector3.UP * 1.15
	var aim: Vector3 = (target.global_position + Vector3.UP - launch).normalized()
	var projectile: EnemyProjectile = projectile_scene.instantiate() as EnemyProjectile
	projectile.position = get_parent_node_3d().to_local(launch + aim * 0.6)
	projectile.direction = aim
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


func _on_died(damage: DamageData) -> void:
	_change_state(State.DEAD)
	set_physics_process(false)
	var reward: int = roundi(data.souls_reward * souls_multiplier)
	EventBus.enemy_killed.emit(self, damage.is_execution, reward)
	queue_free()
