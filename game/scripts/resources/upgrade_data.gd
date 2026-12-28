class_name UpgradeData
extends Resource

## Data-driven параметры апгрейда между волнами (.tres в data/upgrades/).

@export var id: StringName = &""
@export var display_name: String = "Upgrade"
@export_multiline var description: String = ""
@export var icon: Texture2D
@export var rarity: StringName = &"common"
@export var stat_modifiers: Dictionary = {}
