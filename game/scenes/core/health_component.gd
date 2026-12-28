class_name HealthComponent
extends Node

## Универсальный компонент здоровья для игрока и врагов.

signal health_changed(current: float, max_hp: float)
signal damaged(damage_data: DamageData)
signal died(last_damage: DamageData)

@export var max_hp: float = 100.0

var current_hp: float = 100.0
var is_dead: bool = false


func _ready() -> void:
	current_hp = max_hp


func reset_health(new_max_hp: float = -1.0) -> void:
	if new_max_hp > 0.0:
		max_hp = new_max_hp
	current_hp = max_hp
	is_dead = false
	health_changed.emit(current_hp, max_hp)


func apply_damage(damage_data: DamageData) -> void:
	if is_dead or damage_data == null:
		return
	var dealt: float = maxf(0.0, damage_data.amount)
	if dealt <= 0.0:
		return
	current_hp = maxf(0.0, current_hp - dealt)
	damaged.emit(damage_data)
	health_changed.emit(current_hp, max_hp)
	if current_hp <= 0.0:
		is_dead = true
		died.emit(damage_data)


func heal(amount: float) -> void:
	if is_dead or amount <= 0.0:
		return
	current_hp = minf(max_hp, current_hp + amount)
	health_changed.emit(current_hp, max_hp)
