extends RefCounted

const Relics := preload("res://data/relics/relic_catalog.gd")

const KEY := "expedition"
const FORTRESS_NAME := "Твердыня Погасшего Горна"
const STARTER := "short_sword"
const HUB := "res://scenes/arenas/start_hub.tscn"
const LOADING := "res://scenes/ui/expedition_loading.tscn"
const ROUTE := "res://scenes/arenas/arena_crypt_route.tscn"

const ITEMS := {
	"short_sword": ["Короткий меч", "weapon", 0, "Лёгкий клинок для прямых атак."],
	"skeleton_blade": ["Погребальный фальшион", "weapon", 0, "Широкий клинок гарнизона. Отсекает конечности лучше короткого меча, но расходует больше сил."],
	"rapier": ["Рапира дуэлянта", "weapon", 54, "Быстрые колющие атаки и ритмическая серия."],
	"greataxe": ["Тяжёлый топор", "weapon", 68, "Широкий замах для боя с группой."],
	"warhammer": ["Боевой молот", "weapon", 84, "Тяжёлое оружие с сильным ударом."],
	"warden_mail": ["Кольчуга дозорного", "armor", 44, "+25 к максимальному здоровью."],
	"pilgrim_coat": ["Куртка пилигрима", "armor", 24, "+12 к максимальному здоровью."],
	"copper_ring": ["Медное кольцо", "jewel", 26, "+12 к максимальной выносливости."],
	"iron_signet": ["Железная печатка", "jewel", 44, "+24 к максимальной выносливости."],
	"bone_tonic": ["Костяной настой", "supply", 16, "Восстанавливает до 35 ОЗ. Одно применение."],
}
const LOOT: Array[String] = ["skeleton_blade", "rapier", "greataxe", "warden_mail",
	"pilgrim_coat", "copper_ring", "iron_signet", "bone_tonic", "bone_tonic", "bone_tonic"]
const WEAPONS := {
	"short_sword": preload("res://data/weapons/short_sword.tres"),
	"skeleton_blade": preload("res://data/weapons/skeleton_blade.tres"),
	"rapier": preload("res://data/weapons/rapier.tres"),
	"greataxe": preload("res://data/weapons/greataxe.tres"),
	"warhammer": preload("res://data/weapons/warhammer.tres"),
}
static var _expedition_falchion: WeaponData

const SLOT_NAMES := {"main": "Оружие 1", "side": "Оружие 2", "armor": "Доспех", "jewel": "Украшение"}
const KIND_NAMES := {"weapon": "Оружие", "armor": "Доспех", "jewel": "Украшение",
	"supply": "Расходник", "relic": "Реликвия"}

static func state() -> Dictionary:
	var saved: Dictionary = SaveManager.data.meta_upgrades
	if not saved.has(KEY):
		saved[KEY] = {"bag": {STARTER: 1}, "slots": {"main": STARTER, "side": "", "armor": "", "jewel": ""}}
	return saved[KEY]

static func count(id: String) -> int:
	return int(state()["bag"].get(id, 0))

static func equipped(slot: String) -> String:
	return str(state()["slots"].get(slot, ""))

static func title(id: String) -> String:
	if Relics.entries.has(id):
		return Relics.entries[id]["title"]
	return str(ITEMS[id][0]) if ITEMS.has(id) else "Пусто"

static func kind(id: String) -> String:
	if Relics.entries.has(id):
		return "relic"
	return str(ITEMS[id][1]) if ITEMS.has(id) else ""

static func price(id: String) -> int:
	if Relics.entries.has(id):
		return Relics.entries[id]["price"]
	return int(ITEMS[id][2]) if ITEMS.has(id) else 0

static func description(id: String) -> String:
	if Relics.entries.has(id):
		return Relics.entries[id]["description"]
	return str(ITEMS[id][3]) if ITEMS.has(id) else ""

static func owned_relics() -> Array[String]:
	var result: Array[String] = []
	for id: String in Relics.entries:
		if count(id) > 0:
			result.append(id)
	return result

static func mark(id: String) -> String:
	match kind(id):
		"weapon": return "†"
		"armor": return "▥"
		"jewel": return "◈"
		"relic": return "✦"
		_: return "✚"

static func give(id: String, persist: bool = true) -> bool:
	var item_kind: String = kind(id)
	if item_kind.is_empty() or (item_kind != "supply" and count(id) > 0):
		return false
	state()["bag"][id] = count(id) + 1
	if persist:
		SaveManager.save()
	return true

static func buy(id: String) -> bool:
	var cost: int = price(id)
	if cost <= 0 or GameManager.get_total_souls() < cost or not give(id, false):
		return false
	var from_run: int = mini(GameManager.run_souls, cost)
	GameManager.run_souls -= from_run
	SaveManager.data.souls -= cost - from_run
	SaveManager.save()
	EventBus.souls_changed.emit(GameManager.get_total_souls())
	return true

static func equip(id: String, slot: String) -> bool:
	if not SLOT_NAMES.has(slot) or count(id) < 1:
		return false
	var slots: Dictionary = state()["slots"]
	if slot in ["main", "side"]:
		if kind(id) != "weapon":
			return false
		var other: String = "side" if slot == "main" else "main"
		if slot == "side" and slots["main"] == id and slots["side"] == "":
			return false
		if slots[other] == id:
			slots[other] = slots[slot]
		slots[slot] = id
	elif kind(id) == slot:
		slots[slot] = id
	else:
		return false
	SaveManager.save()
	return true

static func unequip(slot: String) -> bool:
	if slot not in ["side", "armor", "jewel"] or equipped(slot).is_empty():
		return false
	state()["slots"][slot] = ""
	SaveManager.save()
	return true

static func use_tonic(player: PlayerController) -> bool:
	var health: HealthComponent = player.health_component
	if count("bone_tonic") <= 0 or health.is_dead or health.current_hp >= health.max_hp:
		return false
	state()["bag"]["bone_tonic"] = count("bone_tonic") - 1
	health.heal(35.0)
	SaveManager.save()
	return true

static func apply_stats(player: PlayerController, base_hp: float, base_stamina: float) -> void:
	var health: HealthComponent = player.health_component
	var max_hp: float = base_hp
	var max_stamina: float = base_stamina
	match equipped("armor"):
		"warden_mail": max_hp += 25.0
		"pilgrim_coat": max_hp += 12.0
	match equipped("jewel"):
		"copper_ring": max_stamina += 12.0
		"iron_signet": max_stamina += 24.0
	max_hp += 10.0 * count("ashen_heart")
	max_stamina += 10.0 * count("hollow_tooth") + 8.0 * count("pilgrim_spark")
	health.current_hp = health.current_hp * max_hp / health.max_hp if not health.is_dead else 0.0
	player.current_stamina = player.current_stamina * max_stamina / player.max_stamina
	health.max_hp = max_hp
	player.max_stamina = max_stamina
	health.health_changed.emit(health.current_hp, max_hp)
	EventBus.player_stamina_changed.emit(player.current_stamina, max_stamina)

static func prepare_player(player: Node3D) -> void:
	var combat := player.get_node("Head/Camera3D/CombatController") as CombatController
	combat.weapons = _weapons()

static func weapon(id: String) -> WeaponData:
	if id != "skeleton_blade":
		return WEAPONS.get(id) as WeaponData
	if _expedition_falchion == null:
		_expedition_falchion = WEAPONS[id].duplicate() as WeaponData
		_expedition_falchion.display_name = title(id)
		_expedition_falchion.description = description(id)
		_expedition_falchion.light_damage = 28.0
		_expedition_falchion.heavy_damage = 62.0
		_expedition_falchion.attack_speed = 1.04
		_expedition_falchion.light_stamina_cost = 13.0
		_expedition_falchion.heavy_stamina_cost = 28.0
		_expedition_falchion.dismember_chance = 0.57
		_expedition_falchion.set_meta(&"expedition_falchion", true)
	return _expedition_falchion


static func _weapons() -> Array[WeaponData]:
	var main: WeaponData = weapon(equipped("main"))
	return [main if main != null else WEAPONS[STARTER], weapon(equipped("side"))]

static func weapon_on_ground(player: PlayerController, id: StringName) -> bool:
	for node: Node in player.get_tree().get_nodes_in_group(&"loose_player_weapon"):
		var thrown := node as ThrownWeapon
		if thrown != null and not thrown.is_queued_for_deletion() and thrown.source_player == player \
				and thrown.weapon_data != null and thrown.weapon_data.id == id:
			return true
	return false


static func apply_weapons(player: PlayerController, preferred: int = 0) -> void:
	var combat: CombatController = player.combat
	combat.weapons = _weapons()
	for index: int in combat.weapons.size():
		var configured: WeaponData = combat.weapons[index]
		if configured != null and weapon_on_ground(player, configured.id):
			combat.weapons[index] = null
	if combat.weapons[preferred] == null:
		preferred = 1 - preferred
	if combat.weapons[preferred] != null and combat.current_weapon != combat.weapons[preferred]:
		# The normal slot switch skips a refresh when replacing the active slot.
		combat._apply_equip_immediate(preferred, false)
