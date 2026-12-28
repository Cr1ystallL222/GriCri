class_name EnemyData
extends Resource

## Data-driven параметры врага (.tres в data/enemies/).

@export var id: StringName = &""
@export var display_name: String = "Enemy"
@export var enemy_scene: PackedScene

@export_group("Stats")
@export var max_hp: float = 60.0
@export var move_speed: float = 4.2
@export var attack_damage: float = 15.0
@export var attack_range: float = 2.0
@export var windup_time: float = 0.55
@export var parryable_window_start: float = 0.25
@export var parryable_window_end: float = 0.55
@export var souls_reward: int = 10
@export var is_boss: bool = false
