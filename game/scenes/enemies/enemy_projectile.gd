class_name EnemyProjectile
extends HitboxComponent

const WORLD_MASK: int = 1
const SPEED: float = 11.0
const MAX_LIFETIME: float = 2.0

var direction: Vector3 = Vector3.FORWARD
var _age: float = 0.0


func _ready() -> void:
	super._ready()
	if not direction.is_zero_approx():
		var up: Vector3 = Vector3.FORWARD if absf(direction.dot(Vector3.UP)) > 0.99 else Vector3.UP
		look_at(global_position + direction, up)
	owner_actor.tree_exiting.connect(_on_owner_exiting)
	hit_landed.connect(_on_hit_landed)
	call_deferred(&"set_active", true)


func _physics_process(delta: float) -> void:
	_age += delta
	var next_position: Vector3 = global_position + direction * SPEED * delta
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(global_position, next_position, WORLD_MASK)
	if _age >= MAX_LIFETIME or not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		queue_free()
		return
	global_position = next_position


func _on_hit_landed(_hurtbox: HurtboxComponent, _damage: DamageData) -> void:
	queue_free()


func _on_owner_exiting() -> void:
	owner_actor = null
	set_deferred(&"monitoring", false)
	queue_free()
