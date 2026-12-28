class_name HitboxComponent
extends Area3D

## Активная зона удара (оружие игрока или атака врага).
## Включай monitoring только на активных кадрах замаха и вызывай reset_hits() перед каждым ударом.

signal hit_landed(hurtbox: HurtboxComponent, damage_data: DamageData)

@export var damage_data: DamageData = DamageData.new()
@export var owner_actor: Node

var _hit_actors: Dictionary = {}


func _ready() -> void:
	if owner_actor == null:
		owner_actor = get_parent()
	area_entered.connect(_on_area_entered)
	set_active(false)


func set_active(active: bool) -> void:
	monitoring = active
	if active:
		reset_hits()


func reset_hits() -> void:
	_hit_actors.clear()


func _on_area_entered(area: Area3D) -> void:
	if not (area is HurtboxComponent):
		return
	var hurtbox: HurtboxComponent = area as HurtboxComponent
	if hurtbox.owner_actor == owner_actor:
		return
	var target_id: int = hurtbox.owner_actor.get_instance_id() if hurtbox.owner_actor != null else hurtbox.get_instance_id()
	if _hit_actors.has(target_id):
		return
	_hit_actors[target_id] = true

	var payload: DamageData = damage_data.duplicate() as DamageData
	payload.source = owner_actor
	payload.hit_point = hurtbox.global_position
	var delta: Vector3 = hurtbox.global_position - global_position
	payload.hit_normal = -delta.normalized() if delta.length_squared() > 0.0001 else Vector3.UP

	hurtbox.receive_hit(payload)
	hit_landed.emit(hurtbox, payload)
