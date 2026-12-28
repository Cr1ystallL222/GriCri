class_name CurseData
extends Resource

## Data-driven параметры проклятия Кровавого алтаря (.tres в data/curses/).
## Содержит одновременно цену (штраф) и награду (мощный бафф).

@export var id: StringName = &""
@export var display_name: String = "Blood Pact"
@export_multiline var downside_description: String = ""
@export_multiline var upside_description: String = ""
@export var icon: Texture2D
@export var downside_modifiers: Dictionary = {}
@export var upside_modifiers: Dictionary = {}
