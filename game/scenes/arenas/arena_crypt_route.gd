extends "res://scenes/arenas/arena_crypt.gd"

const Controls := preload("res://scenes/ui/expedition_controls.gd")
const Acoustics := preload("res://scenes/arenas/expedition_acoustics.gd")
const Layout := preload("res://scenes/arenas/crypt_route_layout.gd")
const RouteMap := preload("res://scenes/ui/crypt_route_map.gd")
const Profile := preload("res://scenes/ui/expedition_profile.gd")
const Inventory := preload("res://scenes/ui/expedition_inventory.gd")
const Loot := preload("res://scenes/arenas/expedition_loot.gd")
const ENTRY: int = 0
const GUARD_WING := preload("res://data/waves/route_intro_guard.tres")
const CROSS_FIRE_WING := preload("res://data/waves/route_intro_crossfire.tres")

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
var _shrine_used: bool = false
var _inventory: Inventory
var _loot: Loot
var _acoustics: Acoustics
var _optional_seen: Array[int] = []
var _returning: bool = false
var _route_elapsed: float = 0.0


func _ready() -> void:
	Controls.setup()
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
	var room_names := PackedStringArray()
	for id: int in _layout.rooms.size():
		room_names.append(_layout.title_for(id, true))
	_route_map.setup(_layout.rooms, _layout.route_edges, corridors, room_names, Layout.THRONE, Layout.SHRINE, Layout.TREASURY_ROOMS, Layout.SHOP)
	_actors.set_meta(&"corpse_loot", true)
	_actors.set_meta(&"stagger_melee", true)
	_place_king()
	super._ready()
	if _player == null:
		return
	_inventory = Inventory.new()
	add_child(_inventory)
	var player := _player as PlayerController
	_inventory.setup(player)
	_acoustics = Acoustics.new()
	add_child(_acoustics)
	_acoustics.setup(player.combat_audio)
	var gamepad := Controls.new()
	gamepad.player = player
	add_child(gamepad)
	_inventory.set_relic_stock(route_seed)
	_layout.shop_merchant.watched_player = player
	player.health_component.died.connect(_return_after_death)
	_loot = Loot.new()
	add_child(_loot)
	_loot.setup(_player as PlayerController, _inventory, _actors, route_seed ^ 129711)


func _configure_player(spawned_player: Node3D) -> void:
	Profile.prepare_player(spawned_player)


func _place_king() -> void:
	var blueprint: EnemyData = _encounters[_layout.themes[Layout.THRONE]].enemy_entries[0]
	_boss = blueprint.enemy_scene.instantiate() as EmberKing
	_boss.data = blueprint
	_boss.emerge_on_spawn = false
	var center: Vector2i = _layout.rooms[Layout.THRONE].get_center()
	_boss.position = Vector3(center.x, 0.72, center.y - 10.12)
	_boss.rotation.y = PI
	_actors.add_child(_boss)
	_boss.wait_on_throne(3.2)


func _start_wave() -> void:
	_phase = Phase.WAVES
	_pending.clear()
	if _wave_slot == 0:
		_enter_room(ENTRY)
	else:
		if _current_room == ENTRY:
			_layout.set_passage_open(Layout.SHRINE_EDGE, true)
			_layout.set_passage_open(Layout.SHOP_EDGE, true)
			_layout.set_passage_open(Layout.TREASURY_EDGES[0], true)
		_exits = _layout.exits_from(_current_room)
		for edge: int in _exits:
			_layout.set_passage_open(edge, true)
		_update_room_display(_current_room)


func _enter_room(index: int, passage: int = -1) -> void:
	for edge: int in _exits:
		if edge != passage:
			_layout.set_passage_open(edge, false, false)
	_entrance = passage
	if passage >= 0:
		_walked_edges.append(passage)
	_exits.clear()
	_current_room = index
	_visited.append(index)
	_waiting_for_room = true
	var source: WaveData = _encounters[_layout.themes[index]]
	if index == Layout.GUARD_WING:
		source = GUARD_WING
	elif index == Layout.CROSS_FIRE_WING:
		source = CROSS_FIRE_WING
	var encounter := source.duplicate() as WaveData
	encounter.wave_index = _wave_slot + 1
	waves[_wave_slot] = encounter
	_update_room_display(index)


func _finish_wave() -> void:
	_cleared[_current_room] = true
	if _current_room == ENTRY:
		GameManager.run_souls += 14
		EventBus.souls_changed.emit(GameManager.get_total_souls())
		if is_instance_valid(_inventory):
			_inventory.announce("Двор зачищен · 14 душ")
	if _entrance >= 0:
		_layout.set_passage_open(_entrance, true)
	if _wave_slot + 1 >= waves.size():
		_layout.set_passage_open(Layout.TREASURY_EDGES[1], true)
		super._finish_wave()
		_hud.show_victory("Твердыня взята")
		_update_room_display(_current_room)
		return
	EventBus.wave_cleared.emit(waves[_wave_slot].wave_index)
	_wave_slot += 1
	_start_wave()


func _on_enemy_killed(enemy: Node, execution: bool, souls: int) -> void:
	if _live.has(enemy.get_instance_id()) and is_instance_valid(_loot):
		_loot.register_death(enemy as Node3D, _current_room, execution)
	super._on_enemy_killed(enemy, execution, souls)


func _return_after_death(damage: DamageData) -> void:
	var enemy: BaseEnemy
	if damage != null and is_instance_valid(damage.source):
		enemy = damage.source as BaseEnemy
	GameManager.death_cause = enemy.data.display_name if enemy != null and enemy.data != null else "Неизвестная причина"
	_returning = true
	_return_to_hub.call_deferred()


func _return_to_hub() -> void:
	if get_tree().change_scene_to_file(Profile.HUB) != OK:
		_returning = false


func _unhandled_input(event: InputEvent) -> void:
	if _phase != Phase.FINISHED or get_tree().paused or _returning:
		return
	if event.is_action_pressed(&"expedition_return"):
		_returning = true
		get_viewport().set_input_as_handled()
		_return_to_hub()


func _update_room_display(room: int) -> void:
	_map_room = room
	var title: String = _layout.title_for(room)
	var step: int = _visited.find(room) + 1
	_room_caption.text = title if room > Layout.THRONE else "%d / %d   %s" % [step, waves.size(), title]
	var known: Array[int] = _visited.duplicate()
	var completed: Array[int] = _cleared.keys()
	if _shrine_used:
		completed.append(Layout.SHRINE)
	known.append_array(_optional_seen)
	completed.append_array(_loot.claimed_chests.keys() if is_instance_valid(_loot) else [])
	_route_map.enter_room(room, _room_caption.text, known, completed)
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
			var destination: String = _layout.title_for(link.rooms.y, true)
			var warning: String = Layout.wing_warning(link.rooms.y)
			if not warning.is_empty():
				destination += " · " + warning
			forward_names.append("%s %s" % [_arrow(link.direction), destination])
	var available: Array[int] = _exits.duplicate()
	for edge: int in Layout.OPTIONAL_EDGES:
		var link: Layout.Passage = _layout.passages[edge]
		if not link.is_open:
			continue
		if link.rooms.y in _optional_seen:
			traversable.append(edge)
		else:
			available.append(edge)
		if room == link.rooms.x:
			forward_names.append("%s %s" % [_arrow(link.direction), _layout.title_for(link.rooms.y, true)])
		elif room == link.rooms.y:
			back_name = "%s %s" % [_arrow(-link.direction), _layout.title_for(link.rooms.x, true)]
	_route_map.show_passages(available, traversable, forward_names, back_name)


func _update_shrine() -> void:
	var player := _player as PlayerController
	var near: bool = player != null and not player.health_component.is_dead \
		and player.global_position.distance_squared_to(_layout.shrine_marker.global_position) <= 2.45 * 2.45
	if not near:
		_route_map.show_shrine_hint("")
		return
	if not _shrine_used and Input.is_action_just_pressed(&"interact"):
		if player.health_component.current_hp < player.health_component.max_hp:
			player.health_component.heal(45.0)
			_shrine_used = true
			_layout.shrine_lamp.light_color = Color("#628a85")
			_layout.shrine_lamp.light_energy = 1.4
			_update_room_display(Layout.SHRINE)
	var hint: String = "Источник иссяк"
	if not _shrine_used:
		hint = "Здоровье уже полное" if player.health_component.current_hp >= player.health_component.max_hp \
			else "%s  ·  Восстановить до 45 ОЗ" % Controls.hint(&"interact")
	_route_map.show_shrine_hint(hint)


static func _arrow(direction: Vector2i) -> String:
	match direction:
		Vector2i.LEFT: return "←"
		Vector2i.RIGHT: return "→"
		Vector2i.DOWN: return "↓"
		_: return "↑"


func _physics_process(delta: float) -> void:
	if _player == null or _loot == null:
		return
	var player := _player as PlayerController
	_route_elapsed += delta
	_route_map.set_cinematic_lock(player != null and player.cinematic_locked)
	var at: Vector3 = to_local(_player.global_position)
	var floor_point := Vector2(at.x, at.z)
	var look: Vector3 = global_basis.inverse() * -_player.global_basis.z
	_route_map.set_player_position(floor_point, Vector2(look.x, look.z).normalized())
	for room: int in _visited:
		if room != _map_room and Rect2(_layout.rooms[room]).grow(-0.88).has_point(floor_point):
			_update_room_display(room)
			break
	for edge: int in Layout.OPTIONAL_EDGES:
		var link: Layout.Passage = _layout.passages[edge]
		var room: int = link.rooms.y
		if link.is_open and room != _map_room and Rect2(_layout.rooms[room]).grow(-0.88).has_point(floor_point):
			if room not in _optional_seen:
				_optional_seen.append(room)
			_update_room_display(room)
			break
	_update_shrine()
	if _map_room >= 0:
		var room: Rect2i = _layout.rooms[_map_room]
		var theme: int = _layout.themes[_map_room]
		var inside: bool = Rect2(room).has_point(floor_point)
		var center := Vector2(room.get_center())
		_acoustics.update_location(theme, inside, inside and _map_room == Layout.SHOP and Rect2(center - Vector2(2.8, 3.2), Vector2(5.6, 6.4)).has_point(floor_point),
			inside and theme == 3 and absf(floor_point.x - center.x) < 1.65)
	var chests: int = _loot.claimed_chests.size()
	var footer: String = _guidance(player)
	var at_shop: bool = _map_room == Layout.SHOP and not player.health_component.is_dead \
		and at.distance_squared_to(to_local(_layout.shop_marker.global_position)) < 2.45 * 2.45
	if at_shop:
		_inventory.inspect_relic("")
		_inventory.set_prompt("%s  ·  Торговать" % Controls.hint(&"interact"))
		if Input.is_action_just_pressed(&"interact") and _inventory.open_panel(true):
			_layout.shop_merchant.greet()
	else:
		_loot.update_interaction(_map_room, _cleared.has(_map_room), _layout, footer)
	if _loot.claimed_chests.size() != chests:
		_update_room_display(_map_room)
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
		if _entrance >= 0:
			_layout.set_passage_open(_entrance, false)
			if player != null:
				player.add_camera_shake(0.18)
		super._start_wave()
		if _current_room == Layout.THRONE:
			_pending.clear()
			_live[_boss.get_instance_id()] = _boss
			_boss.move_speed_multiplier = _enemy_speed
			_boss.souls_multiplier = _souls_reward
			_boss.awaken_from_throne(_player, _enemy_health, _enemy_damage)
			_route_map.set_cinematic_lock(player != null and player.cinematic_locked)
	if _live.size() < (2 if _wave_slot < 2 else 3):
		super._physics_process(delta)


func _guidance(player: PlayerController) -> String:
	if player.cinematic_locked:
		return ""
	if _phase == Phase.FINISHED:
		return "%s  ·  Вернуться в убежище" % Controls.hint(&"expedition_return")
	if _map_room != ENTRY:
		return ""
	if _cleared.has(ENTRY):
		return "%s  ·  Сравнить открытые проходы" % Controls.hint(&"expedition_atlas")
	if _route_elapsed < 14.0:
		return "%s  ·  Удар     %s  ·  Блок или парирование перед попаданием" % [Controls.hint(&"attack_primary"), Controls.hint(&"block_parry")]
	return ""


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
