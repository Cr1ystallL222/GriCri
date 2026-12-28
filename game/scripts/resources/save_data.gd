class_name SaveData
extends Resource

## Структура сохраняемой мета-прогрессии игрока.

@export var souls: int = 0
@export var unlocked_weapons: Array[String] = ["short_sword"]
@export var meta_upgrades: Dictionary = {}
@export var best_wave: int = 0


func to_dict() -> Dictionary:
	return {
		"souls": souls,
		"unlocked_weapons": unlocked_weapons,
		"meta_upgrades": meta_upgrades,
		"best_wave": best_wave,
	}


static func from_dict(raw: Dictionary) -> SaveData:
	var result: SaveData = SaveData.new()
	result.souls = int(raw.get("souls", 0))
	var weapons_raw: Variant = raw.get("unlocked_weapons", ["short_sword"])
	if weapons_raw is Array:
		result.unlocked_weapons.clear()
		for item: Variant in weapons_raw:
			result.unlocked_weapons.append(str(item))
	var upgrades_raw: Variant = raw.get("meta_upgrades", {})
	if upgrades_raw is Dictionary:
		result.meta_upgrades = upgrades_raw.duplicate(true)
	result.best_wave = int(raw.get("best_wave", 0))
	return result
