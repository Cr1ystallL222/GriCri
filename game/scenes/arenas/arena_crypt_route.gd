extends "res://scenes/arenas/arena_crypt.gd"

const Layout := preload("res://scenes/arenas/crypt_route_layout.gd")

@onready var _layout: Layout = $Layout
@onready var _room_caption: Label = $RoomCaption/Name

var _waiting_for_room: bool = true


func _ready() -> void:
	_layout.build($NavigationRegion3D, $SpawnPoints)
	super._ready()


func _start_wave() -> void:
	_waiting_for_room = true
	_phase = Phase.WAVES
	_pending.clear()
	_room_caption.text = "%d / %d   %s" % [_wave_slot + 1, waves.size(), Layout.TITLES[_wave_slot]]


func _physics_process(delta: float) -> void:
	if _phase != Phase.WAVES:
		return
	if _waiting_for_room:
		var at: Vector3 = to_local(_player.global_position)
		var room: Rect2 = Rect2(_layout.rooms[_wave_slot]).grow(-0.7)
		if not room.has_point(Vector2(at.x, at.z)):
			return
		_waiting_for_room = false
		super._start_wave()
	super._physics_process(delta)


func _find_spawn_point() -> Marker3D:
	# Use the common visibility and distance checks on the active room only.
	var all: Array[Marker3D] = _spawn_points
	var active: Array[Marker3D] = []
	for marker: Marker3D in all:
		if int(marker.get_meta(&"room", -1)) == _wave_slot:
			active.append(marker)
	_spawn_points = active
	var marker: Marker3D = super._find_spawn_point()
	_spawn_points = all
	return marker


func _finish_wave() -> void:
	_layout.open_exit(_wave_slot)
	super._finish_wave()
