class_name WeaponData
extends Resource

## Data-driven параметры оружия ближнего боя (.tres в data/weapons/).

@export var id: StringName = &""
@export var display_name: String = "Weapon"
@export_multiline var description: String = ""
@export var viewmodel_scene: PackedScene

@export_group("Damage")
@export var light_damage: float = 20.0
@export var heavy_damage: float = 45.0
@export var execution_damage: float = 150.0
@export var knockback_force: float = 5.0
@export var dismember_chance: float = 0.25

@export_group("Timing & Stamina")
@export var attack_speed: float = 1.0
@export var heavy_charge_time: float = 0.45
@export var reach: float = 2.2
@export var light_stamina_cost: float = 12.0
@export var heavy_stamina_cost: float = 28.0
@export var parry_window: float = 0.22
@export var parry_stun_duration: float = 1.6
