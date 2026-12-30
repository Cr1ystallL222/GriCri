extends "res://scenes/arenas/arena_crypt.gd"

const Layout := preload("res://scenes/arenas/crypt_route_layout.gd")
const RouteMap := preload("res://scenes/ui/crypt_route_map.gd")
const ENTRY: int = 0

## A nonzero seed repeats the room assignments and furnishing.
@export var route_seed: int = 0
@onready var _layout: Layout = $Layout
@onready var _room_caption: Label = $RoomCaption/Name

var _route_map: RouteMap
var _encounters: Array[WaveData]
var _exits: Array[int] = []
var _visited: Array[int] = []
var _cleared: Dictionary[int, bool] = {}
var _walked_edges: Array[int] = []
var _entrance: int = -1
var _map_room: int = -1
var _current_room: int = ENTRY
var _waiting_for_room: bool = true
var _boss: EmberKing


func _ready() -> void:
	if route_seed == 0:
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		route_seed = rng.seed
	_encounters = waves.duplicate()
	_layout.build($NavigationRegion3D, $SpawnPoints, route_seed)
	_route_map = RouteMap.new()
	add_child(_route_map)
	var corridors: Array[PackedVector3Array] = []
	for link: Layout.Passage in _layout.passages:
		corridors.append(link.waypoints)
	_route_map.setup(_layout.rooms, Layout.EDGES, corridors)
	_place_king()
	super._ready()


func _place_king() -> void:
	var blueprint: EnemyData = _encounters[_layout.themes[Layout.THRONE]].enemy_entries[0]
	_boss = blueprint.enemy_scene.instantiate() as EmberKing
	_boss.data = blueprint
	_boss.emerge_on_spawn = false
	var center: Vector2i = _layout.rooms[Layout.THRONE].get_center()
	_boss.position = Vector3(center.x, 0.04, center.y - 5.7)
	_boss.rotation.y = 0.75 * PI
	_actors.add_child(_boss)
	_boss.wait_on_throne()


func _start_wave() -> void:
	_phase = Phase.WAVES
	_pending.clear()
	if _wave_slot == 0:
		_enter_room(ENTRY)
	else:
		_exits = _layout.exits_from(_current_room)
		for edge: int in _exits:
			_layout.set_passage_open(edge, true)
		_update_room_display(_current_room)


func _enter_room(index: int, passage: int = -1) -> void:
	for edge: int in _exits:
		_layout.set_passage_open(edge, false)
	_entrance = passage
	if passage >= 0:
		_walked_edges.append(passage)
	_exits.clear()
	_current_room = index
	_visited.append(index)
	_waiting_for_room = true
	var encounter: WaveData = _encounters[_layout.themes[index]].duplicate() as WaveData
	encounter.wave_index = _wave_slot + 1
	waves[_wave_slot] = encounter
	_update_room_display(index)


func _finish_wave() -> void:
	_cleared[_current_room] = true
	if _entrance >= 0:
		_layout.set_passage_open(_entrance, true)
	_update_room_display(_current_room)
	super._finish_wave()


func _update_room_display(room: int) -> void:
	_map_room = room
	var title: String = _layout.title_for(room)
	var step: int = _visited.find(room) + 1
	_room_caption.text = "%d / %d   %s" % [step, waves.size(), title]
	_route_map.enter_room(room, title, _visited, _cleared.keys())
	var back_name: String = ""
	var traversable: Array[int] = []
	for edge: int in _walked_edges:
		var link: Layout.Passage = _layout.passages[edge]
		if not _cleared.has(link.rooms.y):
			continue
		traversable.append(edge)
		if link.rooms.y == room:
			back_name = "%s %s" % [_arrow(-link.direction), _layout.title_for(link.rooms.x, true)]
	var forward_names: Array[String] = []
	if room == _current_room:
		for edge: int in _exits:
			var link: Layout.Passage = _layout.passages[edge]
			forward_names.append("%s %s" % [_arrow(link.direction), _layout.title_for(link.rooms.y, true)])
	_route_map.show_passages(_exits, traversable, forward_names, back_name)


static func _arrow(direction: Vector2i) -> String:
	match direction:
		Vector2i.LEFT: return "←"
		Vector2i.RIGHT: return "→"
		Vector2i.DOWN: return "↓"
		_: return "↑"


func _physics_process(delta: float) -> void:
	if _phase == Phase.REWARD:
		return
	var at: Vector3 = to_local(_player.global_position)
	var floor_point := Vector2(at.x, at.z)
	_route_map.set_player_position(floor_point)
	for room: int in _visited:
		if room != _map_room and Rect2(_layout.rooms[room]).grow(-0.88).has_point(floor_point):
			_update_room_display(room)
			break
	if _phase != Phase.WAVES:
		return
	if not _exits.is_empty():
		for edge: int in _exits:
			var destination: int = _layout.passages[edge].rooms.y
			if Rect2(_layout.rooms[destination]).grow(-0.88).has_point(floor_point):
				_enter_room(destination, edge)
				break
		return
	if _waiting_for_room:
		if not Rect2(_layout.rooms[_current_room]).grow(-0.7).has_point(floor_point):
			return
		_waiting_for_room = false
		super._start_wave()
		if _current_room == Layout.THRONE:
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
