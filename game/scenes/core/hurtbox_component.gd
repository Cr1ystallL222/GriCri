class_name HurtboxComponent
extends Area3D

## Зона получения урона. Может представлять отдельную конечность для расчленёнки.

signal hit_received(damage_data: DamageData, limb_zone: StringName)

@export var limb_zone: StringName = &"torso"
@export var damage_multiplier: float = 1.0
@export var dismemberable: bool = false
@export var health_component: HealthComponent

var owner_actor: Node = null


func _ready() -> void:
	if owner_actor == null:
		owner_actor = get_parent()


func receive_hit(damage_data: DamageData) -> void:
	if damage_data == null:
		return
	var resolved: DamageData = damage_data.duplicate_with_hit(
		damage_data.hit_point,
		damage_data.hit_normal,
		limb_zone
	)
	resolved.amount *= damage_multiplier
	hit_received.emit(resolved, limb_zone)
	if health_component != null:
		health_component.apply_damage(resolved)
