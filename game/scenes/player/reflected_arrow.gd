class_name ReflectedArrow
extends Node3D

## Отражённая идеальным парированием стрела, летящая обратно во врага.

const WORLD_MASK: int = 1
const ENEMY_HURTBOX_MASK: int = 64

var velocity: Vector3 = Vector3.ZERO
var damage_amount: float = 55.0
var source_player: Node = null
var _age: float = 0.0


func _ready() -> void:
	var shaft: MeshInstance3D = MeshInstance3D.new()
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 0.015
	cyl.bottom_radius = 0.015
	cyl.height = 0.85
	cyl.radial_segments = 5
	shaft.mesh = cyl
	shaft.rotation.x = deg_to_rad(90.0)

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.88, 0.35, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.72, 0.2)
	mat.emission_energy_multiplier = 2.0
	shaft.material_override = mat
	add_child(shaft)


func launch(origin: Vector3, direction: Vector3, speed: float, player: Node, dmg: float = 55.0) -> void:
	global_position = origin
	velocity = direction.normalized() * speed
	source_player = player
	damage_amount = dmg
	if not velocity.is_zero_approx():
		var up: Vector3 = Vector3.FORWARD if absf(direction.normalized().dot(Vector3.UP)) > 0.98 else Vector3.UP
		look_at(origin + direction.normalized(), up)


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= 2.5:
		queue_free()
		return

	var start: Vector3 = global_position
	var end: Vector3 = start + velocity * delta
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(start, end, WORLD_MASK | ENEMY_HURTBOX_MASK)
	query.collide_with_areas = true
	query.hit_from_inside = true
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)

	if hit.is_empty():
		global_position = end
		return

	var hurtbox: HurtboxComponent = hit["collider"] as HurtboxComponent
	if hurtbox != null:
		var payload: DamageData = DamageData.new()
		payload.amount = damage_amount
		payload.knockback_force = 8.0
		payload.hit_point = hit["position"] as Vector3
		payload.hit_normal = hit["normal"] as Vector3
		payload.is_heavy = true
		payload.can_dismember = true
		payload.source = source_player
		hurtbox.receive_hit(payload)
		if hurtbox.owner_actor != null and hurtbox.owner_actor.has_method("on_parried"):
			hurtbox.owner_actor.call("on_parried", 1.5)

	queue_free()
