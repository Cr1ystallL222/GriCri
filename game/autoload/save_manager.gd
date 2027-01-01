extends Node

## Менеджер мета-прогрессии и сохранений (JSON в user://save.json).

const SAVE_PATH: String = "user://save.json"

var data: SaveData = SaveData.new()


func _ready() -> void:
	load_save()


func add_souls(amount: int) -> void:
	data.souls = maxi(0, data.souls + amount)
	save()
	EventBus.souls_changed.emit(data.souls)


func spend_souls(amount: int) -> bool:
	if amount < 0 or data.souls < amount:
		return false
	data.souls -= amount
	save()
	EventBus.souls_changed.emit(data.souls)
	return true


func reset_expedition_progress() -> int:
	var expedition: Variant = data.meta_upgrades.get("expedition", {})
	var bag: Variant = expedition.get("bag", {}) if expedition is Dictionary else {}
	var lost_items: int = 0
	if bag is Dictionary:
		for quantity: Variant in bag.values():
			lost_items += maxi(0, int(quantity))
	data = SaveData.new()
	save()
	return lost_items


func save() -> void:
	var payload: Dictionary = data.to_dict()
	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("SaveManager: failed to open %s for writing." % SAVE_PATH)
		return
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()


func load_save() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		data = SaveData.new()
		return
	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		push_warning("SaveManager: failed to open %s for reading." % SAVE_PATH)
		data = SaveData.new()
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary:
		data = SaveData.from_dict(parsed)
	else:
		push_warning("SaveManager: corrupted save file, resetting to defaults.")
		data = SaveData.new()
