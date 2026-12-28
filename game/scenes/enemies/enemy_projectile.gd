class_name EnemyProjectile
extends HitboxComponent

const WORLD_MASK: int = 1
const HORIZONTAL_SPEED: float = 15.0
const FALL_ACCELERATION: Vector3 = Vector3(0.0, -11.0, 0.0)
const MAX_FLIGHT_TIME: float = 3.0
const STUCK_LIFETIME: float = 8.0
const TIP_PENETRATION: float = 0.04

var velocity: Vector3 = Vector3.ZERO
var _age: float = 0.0
var _lodged: bool = false


static func launch_velocity(origin: Vector3, aim_point: Vector3) -> Vector3:
	var offset: Vector3 = aim_point - origin
	var flat_distance: float = Vector2(offset.x, offset.z).length()
	var flight_time: float = maxf(0.12, flat_distance / HORIZONTAL_SPEED)
	return offset / flight_time - FALL_ACCELERATION * (0.5 * flight_time)


func _ready() -> void:
	super._ready()
	if is_instance_valid(owner_actor):
		owner_actor.tree_exiting.connect(_on_owner_exiting)
		EventBus.enemy_killed.connect(_on_enemy_killed)
	_align_to_velocity()


func _physics_process(delta: float) -> void:
	_age += delta
	if _lodged:
		if _age >= STUCK_LIFETIME:
			queue_free()
		return
	if _age >= MAX_FLIGHT_TIME:
		queue_free()
		return

	var start: Vector3 = global_position
	var end: Vector3 = start + velocity * delta + FALL_ACCELERATION * (0.5 * delta * delta)

	# Sweep the tip against walls and hurtboxes in one query; the closest surface wins.
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(start, end, WORLD_MASK | collision_mask)
	query.collide_with_areas = true
	query.hit_from_inside = true
	var impact: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if impact.is_empty():
		global_position = end
		velocity += FALL_ACCELERATION * delta
		_align_to_velocity()
		return

	var point: Vector3 = impact["position"]
	var fraction: float = clampf(start.distance_to(point) / maxf(start.distance_to(end), 0.0001), 0.0, 1.0)
	velocity += FALL_ACCELERATION * (delta * fraction)
	global_position = point
	_align_to_velocity()

	var hurtbox: HurtboxComponent = impact["collider"] as HurtboxComponent
	if hurtbox != null:
		var normal: Vector3 = impact["normal"]
		_hit_player(hurtbox, point, normal if not normal.is_zero_approx() else global_basis.z)
	else:
		_lodged = true
		global_position -= global_basis.z * TIP_PENETRATION
		velocity = Vector3.ZERO
		_age = 0.0


func _align_to_velocity() -> void:
	if velocity.is_zero_approx():
		return
	var direction: Vector3 = velocity.normalized()
	var up: Vector3 = Vector3.FORWARD if absf(direction.dot(Vector3.UP)) > 0.99 else Vector3.UP
	look_at(global_position + direction, up)


func _hit_player(hurtbox: HurtboxComponent, point: Vector3, normal: Vector3) -> void:
	set_physics_process(false)
	var payload: DamageData = damage_data.duplicate_with_hit(point, normal, hurtbox.limb_zone)
	payload.source = owner_actor if is_instance_valid(owner_actor) else null
	hurtbox.receive_hit(payload)
	hit_landed.emit(hurtbox, payload)
	queue_free()


func _on_enemy_killed(enemy: Node, _execution: bool, _souls: int) -> void:
	if enemy == owner_actor:
		_on_owner_exiting()


func _on_owner_exiting() -> void:
	owner_actor = null
	if not _lodged:
		set_physics_process(false)
		queue_free()
