extends CanvasLayer

const GOLD := Color("#ebc48e")
const MUTED := Color("#806f68")

class Diagram extends Control:
	var centers: Array[Vector2i]
	var edges: Array[Vector2i]
	var current: int = -1
	var opened: Array[int] = []
	var explored: Array[int] = []
	var cleared: Array[int] = []
	var player_at := Vector2.ZERO

	func point(room: int) -> Vector2:
		return project_point(Vector2(centers[room]))

	func project_point(at: Vector2) -> Vector2:
		return Vector2(size.x * 0.5 + at.x * 2.45, 11 - at.y / 252.0 * (size.y - 22.0))

	func _draw() -> void:
		var choices: Array[int] = []
		for i: int in edges.size():
			var edge: Vector2i = edges[i]
			var active: bool = i in opened
			if active:
				choices.append(edge.y)
			var a: Vector2 = point(edge.x)
			var b: Vector2 = point(edge.y)
			var tint: Color = GOLD if active else (Color("#9dbca9") if i in explored else Color("#5e514e"))
			draw_polyline(PackedVector2Array([a, Vector2(a.x, (a.y + b.y) * 0.5),
				Vector2(b.x, (a.y + b.y) * 0.5), b]), tint, 2.4 if active else 1.4, true)
		for room: int in centers.size():
			var at: Vector2 = point(room)
			var tint: Color = GOLD if room == current or room in choices else (Color("#9dbca9") if room in cleared else MUTED)
			if room == centers.size() - 1:
				draw_colored_polygon(PackedVector2Array([at + Vector2(0,-6), at + Vector2(6,0),
					at + Vector2(0,6), at + Vector2(-6,0)]), tint)
			else:
				draw_circle(at, 4.7, tint)
			if room == current or room in choices:
				draw_arc(at, 8.0, 0, TAU, 22, tint, 1.5, true)

		if not centers.is_empty():
			draw_circle(project_point(player_at), 2.7, Color("#fff3d3"))

var _diagram: Diagram
var _current: Label
var _hint: Label


func _ready() -> void:
	layer = 23
	var panel := PanelContainer.new()
	add_child(panel)
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -241
	panel.offset_right = -16
	panel.offset_top = 82
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.051, 0.045, 0.050, 0.94)
	style.border_color = Color("#805f46")
	style.set_border_width_all(1)
	style.content_margin_top = 9
	style.content_margin_bottom = 9
	style.content_margin_left = 12
	style.content_margin_right = 12
	panel.add_theme_stylebox_override(&"panel", style)
	var root := VBoxContainer.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_theme_constant_override(&"separation", 6)
	panel.add_child(root)
	var title := Label.new()
	title.text = "Маршрут"
	title.modulate = GOLD
	root.add_child(title)
	_current = Label.new()
	_current.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_current.add_theme_font_size_override(&"font_size", 15)
	root.add_child(_current)
	_diagram = Diagram.new()
	_diagram.custom_minimum_size = Vector2(197, 138)
	_diagram.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_diagram)
	_hint = Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_theme_font_size_override(&"font_size", 14)
	_hint.modulate = GOLD
	root.add_child(_hint)


func setup(centers: Array[Vector2i], edges: Array[Vector2i]) -> void:
	_diagram.centers = centers
	_diagram.edges = edges
	_diagram.queue_redraw()


func enter_room(room: int, title: String, visited: Array[int], cleared: Array[int]) -> void:
	_current.text = "◆ %d/7  %s" % [visited.size(), title]
	_diagram.current = room
	_diagram.cleared = cleared.duplicate()
	_diagram.opened.clear()
	_diagram.queue_redraw()
	_hint.text = ""
	_hint.hide()


func show_passages(exits: Array[int], explored: Array[int], names: Array[String], back_name: String) -> void:
	_diagram.opened = exits.duplicate()
	_diagram.explored = explored.duplicate()
	_diagram.queue_redraw()
	var lines := PackedStringArray()
	if names.size() == 2:
		lines.append("← %s   ·   %s →" % [names[0], names[1]])
	elif names.size() == 1:
		lines.append("Вперёд → %s" % names[0])
	if not back_name.is_empty():
		lines.append("Назад → %s" % back_name)
	_hint.text = "\n".join(lines)
	_hint.visible = not lines.is_empty()


func set_player_position(at: Vector2) -> void:
	if _diagram.player_at.distance_squared_to(at) >= 0.04:
		_diagram.player_at = at
		_diagram.queue_redraw()
