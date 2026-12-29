extends "res://scenes/arenas/arena_crypt.gd"

const Layout := preload("res://scenes/arenas/crypt_route_layout.gd")
const RouteMap := preload("res://scenes/ui/crypt_route_map.gd")
const ENTRY: int = 0
const THRONE: int = 6

## A nonzero seed repeats the route candidates and the furnishing.
@export var route_seed: int = 0
@onready var _layout: Layout = $Layout
@onready var _room_caption: Label = $RoomCaption/Name

var _rng := RandomNumberGenerator.new()
var _route_map: RouteMap
var _encounters: Array[WaveData]
var _unvisited: Array[int] = [1, 2, 3, 4, 5]
var _choices: Array[int] = []
var _current_room: int = ENTRY
var _previous_room: int = -1
var _planned_room: int = -1
var _waiting_for_room: bool = true
var _choosing_exit: bool = false
var _boss: EmberKing


func _ready() -> void:
	_rng.randomize()
	if route_seed == 0:
		route_seed = _rng.seed
	_rng.seed = route_seed
	_encounters = waves.duplicate()
	_layout.build($NavigationRegion3D, $SpawnPoints, route_seed)
	_route_map = RouteMap.new()
	add_child(_route_map)
	_route_map.route_selected.connect(_select_exit)
	_place_king()
	super._ready()


func _place_king() -> void:
	var encounter: WaveData = _encounters[THRONE]
	var blueprint: EnemyData = encounter.enemy_entries[0]
	_boss = blueprint.enemy_scene.instantiate() as EmberKing
	_boss.data = blueprint
	_boss.emerge_on_spawn = false
	var center: Vector2i = _layout.rooms[THRONE].get_center()
	_boss.position = Vector3(center.x, 0.04, center.y - 5.7)
	_boss.rotation.y = PI
	_actors.add_child(_boss)
	_boss.wait_on_throne()


func _start_wave() -> void:
	_phase = Phase.WAVES
	_pending.clear()
	if _wave_slot == 0:
		_enter_room(ENTRY)
	else:
		_offer_exits()


func _enter_room(index: int) -> void:
	if index != _current_room:
		_previous_room = _current_room
	_current_room = index
	_unvisited.erase(index)
	_waiting_for_room = true
	var encounter: WaveData = _encounters[index].duplicate() as WaveData
	encounter.wave_index = _wave_slot + 1
	waves[_wave_slot] = encounter
	var previous: String = Layout.TITLES[_previous_room] if _previous_room >= 0 else ""
	_room_caption.text = "%d / %d   %s" % [_wave_slot + 1, waves.size(), Layout.TITLES[index]]
	_route_map.show_route(_wave_slot + 1, waves.size(), Layout.TITLES[index], previous)


func _offer_exits() -> void:
	_choices.clear()
	var candidates: Array[int] = _unvisited.duplicate()
	if candidates.is_empty():
		_choices.append(THRONE)
	else:
		while _choices.size() < 2 and not candidates.is_empty():
			var pick: int = _rng.randi_range(0, candidates.size() - 1)
			_choices.append(candidates.pop_at(pick))
	var names: Array[String] = []
	for choice: int in _choices:
		names.append(Layout.MAP_NAMES[choice])
	_choosing_exit = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_route_map.offer(names)


func _select_exit(slot: int) -> void:
	if not _choosing_exit or slot < 0 or slot >= _choices.size():
		return
	_planned_room = _choices[slot]
	_choosing_exit = false
	_layout.set_exit_open(_current_room, true)
	_route_map.mark_exit(Layout.TITLES[_planned_room])
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().paused = false


func _cross_exit() -> void:
	var destination: int = _planned_room
	_planned_room = -1
	_layout.set_exit_open(_current_room, false)
	_enter_room(destination)
	var next_room: Rect2i = _layout.rooms[destination]
	_player.position = _actors.to_local(to_global(Vector3(0, 0.05, next_room.end.y - 1.65)))
	_player.rotation.y = 0.0
	(_player as CharacterBody3D).velocity = Vector3.ZERO
	_player.reset_physics_interpolation()
	_player.trigger_screen_flash(Color(0.27, 0.30, 0.40, 1.0), 0.23)


func _physics_process(delta: float) -> void:
	if _phase != Phase.WAVES or _choosing_exit:
		return
	var at: Vector3 = to_local(_player.global_position)
	if _planned_room >= 0:
		if absf(at.x) < 3.04 and at.z < _layout.gates[_current_room].position.z - 0.12:
			_cross_exit()
		return
	if _waiting_for_room:
		var room: Rect2 = Rect2(_layout.rooms[_current_room]).grow(-0.7)
		if not room.has_point(Vector2(at.x, at.z)):
			return
		_waiting_for_room = false
		super._start_wave()
		if _current_room == THRONE:
			_pending.clear()
			_live[_boss.get_instance_id()] = _boss
			_boss.move_speed_multiplier = _enemy_speed
			_boss.souls_multiplier = _souls_reward
			_boss.awaken_from_throne(_player, _enemy_health, _enemy_damage)
	super._physics_process(delta)


func _find_spawn_point() -> Marker3D:
	var all: Array[Marker3D] = _spawn_points
	var active: Array[Marker3D] = []
	for marker: Marker3D in all:
		if int(marker.get_meta(&"room", -1)) == _current_room:
			active.append(marker)
	_spawn_points = active
	var marker: Marker3D = super._find_spawn_point()
	_spawn_points = all
	return marker


func _exit_tree() -> void:
	if _choosing_exit:
		get_tree().paused = false
	super._exit_tree()
