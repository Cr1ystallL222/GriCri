extends Node

## Глобальный менеджер состояния забега (волны, души за забег, пауза, модификаторы).

enum RunState {
	MENU,
	PLAYING,
	ALTAR,
	PAUSED,
	GAME_OVER,
	VICTORY,
}

var current_state: RunState = RunState.PLAYING
var current_wave: int = 0
var run_souls: int = 0
var lost_souls: int = 0
var lost_items: int = 0
var death_cause: String = ""
var active_upgrades: Array[Resource] = []
var active_curses: Array[Resource] = []


func _ready() -> void:
	EventBus.enemy_killed.connect(_on_enemy_killed)
	EventBus.upgrade_selected.connect(_on_upgrade_selected)
	EventBus.curse_applied.connect(_on_curse_applied)
	EventBus.player_died.connect(_on_player_died)


func start_new_run() -> void:
	current_state = RunState.PLAYING
	current_wave = 0
	run_souls = 0
	active_upgrades.clear()
	active_curses.clear()
	get_tree().paused = false
	EventBus.souls_changed.emit(get_total_souls())


func get_total_souls() -> int:
	return SaveManager.data.souls + run_souls


func bank_run_souls() -> void:
	if run_souls <= 0:
		return
	SaveManager.add_souls(run_souls)
	run_souls = 0


func set_paused(paused: bool) -> void:
	get_tree().paused = paused
	current_state = RunState.PAUSED if paused else RunState.PLAYING


func _on_enemy_killed(_enemy: Node, _is_execution: bool, souls_reward: int) -> void:
	if souls_reward <= 0 or current_state == RunState.GAME_OVER:
		return
	run_souls += souls_reward
	EventBus.souls_changed.emit(get_total_souls())


func _on_upgrade_selected(upgrade_data: Resource) -> void:
	if upgrade_data != null:
		active_upgrades.append(upgrade_data)


func _on_curse_applied(curse_data: Resource) -> void:
	if curse_data != null:
		active_curses.append(curse_data)


func _on_player_died() -> void:
	if current_state == RunState.GAME_OVER:
		return
	current_state = RunState.GAME_OVER
	lost_souls = get_total_souls()
	lost_items = SaveManager.reset_expedition_progress()
	run_souls = 0
	active_upgrades.clear()
	active_curses.clear()
	EventBus.souls_changed.emit(0)
