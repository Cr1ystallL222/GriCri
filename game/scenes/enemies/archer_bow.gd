class_name ArcherBow
extends Node3D

# Endpoints in the local coordinates of archer_bow.glb.
const UPPER_TIP: Vector3 = Vector3(-0.014, 0.416, -0.165)
const LOWER_TIP: Vector3 = Vector3(-0.014, -0.884, -0.165)
const DRAW_TRAVEL: float = 0.245
const ARROW_LENGTH: float = 0.66

var draw_amount: float = 0.0

@onready var arrow_tip: Node3D = $ArrowTip
@onready var _upper: MeshInstance3D = $StringUpper
@onready var _lower: MeshInstance3D = $StringLower


func _ready() -> void:
	set_draw(0.0, false)


func nock_position(amount: float) -> Vector3:
	return (UPPER_TIP + LOWER_TIP) * 0.5 + Vector3.BACK * DRAW_TRAVEL * amount


func set_draw(amount: float, has_arrow: bool) -> void:
	draw_amount = amount
	var nock: Vector3 = nock_position(amount)
	_place_string(_upper, UPPER_TIP, nock)
	_place_string(_lower, LOWER_TIP, nock)
	arrow_tip.basis = Basis.IDENTITY
	arrow_tip.position = nock + Vector3.FORWARD * ARROW_LENGTH
	arrow_tip.visible = has_arrow


func _place_string(segment: MeshInstance3D, anchor: Vector3, nock: Vector3) -> void:
	var offset: Vector3 = nock - anchor
	segment.position = (nock + anchor) * 0.5
	segment.quaternion = Quaternion(Vector3.UP, offset.normalized())
	segment.scale = Vector3(1.0, offset.length(), 1.0)
