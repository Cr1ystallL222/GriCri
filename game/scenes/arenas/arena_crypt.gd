extends Node3D

enum Phase { WAVES, REWARD, FINISHED }

const Hud = preload("res://scenes/ui/hud.gd")
const REWARD_COUNT: int = 3
const SPAWN_MIN_DISTANCE: float = 2.75
const SPAWN_MIN_FORWARD_DOT: float = 0.34
const SPAWN_RECHECK_DELAY: float = 0.12
const WORLD_MASK: int = 1

@export var player_scene: PackedScene
@export var waves: Array[WaveData] = []
@export var upgrades: Array[UpgradeData] = []
@export var curses: Array[CurseData] = []

var _phase: Phase = Phase.WAVES
var _player: Node3D
var _wave_slot: int = 0
var _next_spawn: float = 0.0
var _rise_cursor: int = 0
var _spawn_cursor: int = 0
var _pending: Array[EnemyData] = []
var _live: Dictionary[int, BaseEnemy] = {}
var _falling_count: int = 0
var _enemy_health: float = 1.0
var _enemy_speed: float = 1.0
var _enemy_damage: float = 1.0
var _souls_reward: float = 1.0
var _spawn_points: Array[Marker3D] = []

@onready var _actors: Node3D = $Actors
@onready var _player_spawn: Marker3D = $PlayerSpawn
@onready var _hud: Hud = $HUD
@onready var _reward_panel := get_node_or_null("WaveRewards") as WaveRewardsPanel


func _ready() -> void:
	for child: Node in $SpawnPoints.get_children():
		var marker: Marker3D = child as Marker3D
		_spawn_points.append(marker)

	EventBus.enemy_killed.connect(_on_enemy_killed)
	EventBus.player_died.connect(_on_player_died)
	if _reward_panel != null:
		_reward_panel.reward_chosen.connect(_on_reward_chosen)

	GameManager.start_new_run()
	if player_scene == null or waves.is_empty() or _spawn_points.is_empty():
		push_error("Crypt arena requires a player scene, waves and spawn points.")
		_phase = Phase.FINISHED
		return

	_player = player_scene.instantiate() as Node3D
	_player.transform = _actors.global_transform.affine_inverse() * _player_spawn.global_transform
	_configure_player(_player)
	_actors.add_child(_player)
	_start_wave()


func _configure_player(_spawned_player: Node3D) -> void:
	pass


func _physics_process(delta: float) -> void:
	if _phase != Phase.WAVES:
		return
	if _pending.is_empty():
		if _live.is_empty() and _falling_count == 0:
			_finish_wave()
		return

	_next_spawn -= delta
	if _next_spawn > 0.0:
		return
	var point: Marker3D = _find_spawn_point()
	if point == null:
		_next_spawn = SPAWN_RECHECK_DELAY
		_hud.show_spawn_hint(_live.is_empty() and _falling_count == 0)
		return
	_hud.show_spawn_hint(false)
	var enemy_data: EnemyData = _pending.pop_front()
	_spawn_enemy(enemy_data, point)
	_next_spawn = maxf(0.0, waves[_wave_slot].spawn_interval)


func _start_wave() -> void:
	var wave: WaveData = waves[_wave_slot]
	_phase = Phase.WAVES
	_pending.clear()
	for index: int in mini(wave.enemy_entries.size(), wave.enemy_counts.size()):
		var entry: EnemyData = wave.enemy_entries[index]
		if entry == null or entry.enemy_scene == null:
			continue
		for number: int in wave.enemy_counts[index]:
			_pending.append(entry)
	_next_spawn = 0.35
	GameManager.current_wave = wave.wave_index
	EventBus.wave_started.emit(wave.wave_index, _pending.size())


func _find_spawn_point() -> Marker3D:
	var player_position: Vector3 = _player.global_position
	var facing: Vector3 = -_player.global_basis.z
	var forward: Vector2 = Vector2(facing.x, facing.z).normalized()
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for offset: int in _spawn_points.size():
		var index: int = (_spawn_cursor + offset) % _spawn_points.size()
		var marker: Marker3D = _spawn_points[index]
		var difference: Vector3 = marker.global_position - player_position
		var planar: Vector2 = Vector2(difference.x, difference.z)
		if planar.length_squared() < SPAWN_MIN_DISTANCE * SPAWN_MIN_DISTANCE:
			continue
		if forward.dot(planar.normalized()) < SPAWN_MIN_FORWARD_DOT:
			continue
		var sight: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			player_position + Vector3.UP * 1.35, marker.global_position + Vector3.UP * 0.48, WORLD_MASK
		)
		if not space.intersect_ray(sight).is_empty():
			continue
		if marker.has_meta("grave"):
			var grave: Vector3 = to_global(marker.get_meta("grave"))
			var to_grave := Vector2(grave.x - player_position.x, grave.z - player_position.z)
			if forward.dot(to_grave.normalized()) < SPAWN_MIN_FORWARD_DOT or to_grave.length() < SPAWN_MIN_DISTANCE:
				continue
			sight.to = grave + Vector3.UP * 0.38
			if not space.intersect_ray(sight).is_empty():
				continue
		var occupied: bool = false
		for enemy: BaseEnemy in _live.values():
			if enemy.global_position.distance_squared_to(marker.global_position) < 1.44:
				occupied = true
				break
		if not occupied:
			_spawn_cursor = (index + 1) % _spawn_points.size()
			return marker
	return null


func _spawn_enemy(entry: EnemyData, point: Marker3D) -> void:
	var enemy: BaseEnemy = entry.enemy_scene.instantiate() as BaseEnemy
	enemy.position = _actors.to_local(point.global_position)
	enemy.data = entry
	enemy.target = _player
	enemy.emerge_on_spawn = true
	if point.has_meta("grave"):
		enemy.rise_style = 4
		enemy.grave_origin = to_global(point.get_meta("grave"))
	else:
		enemy.rise_style = _rise_cursor % 4
		_rise_cursor += 1
	enemy.health_multiplier = _enemy_health
	enemy.move_speed_multiplier = _enemy_speed
	enemy.damage_multiplier = _enemy_damage
	enemy.souls_multiplier = _souls_reward
	_live[enemy.get_instance_id()] = enemy
	_actors.add_child(enemy)


func _on_enemy_killed(enemy: Node, _execution: bool, _souls: int) -> void:
	if _live.erase(enemy.get_instance_id()):
		_falling_count += 1
		enemy.tree_exited.connect(_on_corpse_exited, CONNECT_ONE_SHOT)


func _on_corpse_exited() -> void:
	_falling_count -= 1


func _finish_wave() -> void:
	var wave: WaveData = waves[_wave_slot]
	EventBus.wave_cleared.emit(wave.wave_index)
	if _wave_slot + 1 >= waves.size():
		_phase = Phase.FINISHED
		GameManager.current_state = GameManager.RunState.VICTORY
		GameManager.bank_run_souls()
		_hud.show_victory()
		return

	var offered_upgrades: Array[UpgradeData] = upgrades.duplicate()
	offered_upgrades.shuffle()
	offered_upgrades = offered_upgrades.slice(0, REWARD_COUNT)
	var offered_curses: Array[CurseData] = []
	if wave.open_altar_after:
		offered_curses = curses.duplicate()
		offered_curses.shuffle()
		offered_curses = offered_curses.slice(0, REWARD_COUNT)

	if _reward_panel == null or (offered_upgrades.is_empty() and offered_curses.is_empty()):
		_wave_slot += 1
		_start_wave()
		return
	_phase = Phase.REWARD
	GameManager.current_state = GameManager.RunState.ALTAR
	get_tree().paused = true
	_reward_panel.present(offered_upgrades, offered_curses)


func _on_reward_chosen(reward: Resource) -> void:
	if _phase != Phase.REWARD:
		return
	if reward is UpgradeData:
		var upgrade: UpgradeData = reward as UpgradeData
		_apply_modifiers(upgrade.stat_modifiers)
		EventBus.upgrade_selected.emit(upgrade)
	elif reward is CurseData:
		var curse: CurseData = reward as CurseData
		_apply_modifiers(curse.downside_modifiers)
		_apply_modifiers(curse.upside_modifiers)
		EventBus.curse_applied.emit(curse)
	else:
		return

	_wave_slot += 1
	GameManager.current_state = GameManager.RunState.PLAYING
	get_tree().paused = false
	_start_wave()


func _apply_modifiers(modifiers: Dictionary) -> void:
	_enemy_health *= float(modifiers.get("enemy_health_multiplier", 1.0))
	_enemy_speed *= float(modifiers.get("enemy_speed_multiplier", 1.0))
	_enemy_damage *= float(modifiers.get("enemy_damage_multiplier", 1.0))
	_souls_reward *= float(modifiers.get("souls_reward_multiplier", 1.0))


func _on_player_died() -> void:
	_phase = Phase.FINISHED
	_hud.show_spawn_hint(false)
	_pending.clear()
	for enemy: BaseEnemy in _live.values():
		enemy.target = null
	if _reward_panel != null and _reward_panel.visible:
		_reward_panel.dismiss()
		get_tree().paused = false


func _exit_tree() -> void:
	if _phase == Phase.REWARD:
		get_tree().paused = false
