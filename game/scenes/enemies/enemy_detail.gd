extends Node

const LIBRARY := preload("res://assets/models/enemies/skeleton/distant.glb")
const NEAR_DISTANCE: float = 8.5
const FAR_DISTANCE: float = 10.0

static var _simplified: Dictionary[StringName, Mesh] = {}

var _visuals: Array[MeshInstance3D] = []
var _full: Array[Mesh] = []
var _far: bool = false
var _cursor: int = 0

@onready var _actor: Node3D = get_parent()


func _ready() -> void:
	if _simplified.is_empty():
		var models: Node3D = LIBRARY.instantiate()
		for piece: MeshInstance3D in models.find_children("*", "MeshInstance3D", true, false):
			_simplified[piece.name] = piece.mesh
		models.free()
	for piece: MeshInstance3D in _actor.find_children("*", "MeshInstance3D", true, false):
		if piece.visible and piece.mesh != null and _simplified.has(piece.mesh.resource_name):
			_visuals.append(piece)
			_full.append(piece.mesh)
	_cursor = get_instance_id() % 9
	refresh()


func _physics_process(_delta: float) -> void:
	_cursor = (_cursor + 1) % 9
	if _cursor == 0:
		refresh()


func refresh() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var distance: float = camera.global_position.distance_to(_actor.global_position + Vector3.UP)
	var far: bool = distance > (NEAR_DISTANCE if _far else FAR_DISTANCE)
	if far == _far:
		return
	_far = far
	for i: int in _visuals.size():
		var item: MeshInstance3D = _visuals[i]
		if is_instance_valid(item) and _actor.is_ancestor_of(item):
			item.mesh = _simplified[_full[i].resource_name] if far else _full[i]
	_actor.get_node("UndeadRig").reduced = far
	_actor.get_node("Limbs").reduced = far
	_actor.get_node("Equipment").reduced = far
