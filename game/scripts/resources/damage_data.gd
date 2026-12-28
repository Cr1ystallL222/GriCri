class_name DamageData
extends Resource

## Общий контракт передачи урона между HitboxComponent и HurtboxComponent.

@export var amount: float = 10.0
@export var knockback_force: float = 4.0
@export var hit_point: Vector3 = Vector3.ZERO
@export var hit_normal: Vector3 = Vector3.UP
@export var is_heavy: bool = false
@export var is_execution: bool = false
@export var can_dismember: bool = true
@export var limb_zone: StringName = &"torso"

var source: Node = null


func duplicate_with_hit(point: Vector3, normal: Vector3, zone: StringName) -> DamageData:
	var copy: DamageData = duplicate() as DamageData
	copy.hit_point = point
	copy.hit_normal = normal
	copy.limb_zone = zone
	copy.source = source
	return copy
