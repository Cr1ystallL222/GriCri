extends CanvasLayer

const GOLD := Color("#ebc48e")
const MUTED := Color("#806f68")

class Diagram extends Control:
	var rooms: Array[Rect2i]
	var edges: Array[Vector2i]
	var corridor_paths: Array[PackedVector3Array]
	var bounds: Rect2
	var current: int = -1
	var opened: Array[int] = []
	var explored: Array[int] = []
	var cleared: Array[int] = []
	var visited: Array[int] = []
	var player_at := Vector2.ZERO

	func project_point(at: Vector2) -> Vector2:
		var ratio: float = minf((size.x - 12) / bounds.size.x, (size.y - 12) / bounds.size.y)
		return (at - bounds.get_center()) * ratio + size * 0.5

	func _draw() -> void:
		if rooms.is_empty():
			return
		var choices: Array[int] = []
		for i: int in edges.size():
			var edge: Vector2i = edges[i]
			var active: bool = i in opened
			if active:
				choices.append(edge.y)
			if not active and not (i in explored or (edge.x in visited and edge.y in visited)):
				continue
			var path := PackedVector2Array()
			for waypoint: Vector3 in corridor_paths[i]:
				path.append(project_point(Vector2(waypoint.x, waypoint.z)))
			var tint: Color = GOLD if active else (Color("#9dbca9") if i in explored else Color("#5e514e"))
			draw_polyline(path, Color("#201b20"), 5.2, true)
			draw_polyline(path, tint, 3.2 if active else 2.4, true)
		for room: int in rooms.size():
			if room != current and room not in choices and room not in visited:
				continue
			var rect := Rect2(project_point(Vector2(rooms[room].position)),
				project_point(Vector2(rooms[room].end)) - project_point(Vector2(rooms[room].position)))
			var tint: Color = GOLD if room == current or room in choices else (Color("#9dbca9") if room in cleared else MUTED)
			var fill: Color = Color("#54443a") if room == current else (Color("#334743") if room in cleared else Color("#382e34"))
			draw_rect(rect.grow(2.0), Color("#1b171e"))
			draw_rect(rect, fill)
			draw_rect(rect, tint, false, 1.15)
			var mark := rect.get_center()
			if room == rooms.size() - 1:
				draw_colored_polygon(PackedVector2Array([mark + Vector2(0,-5), mark + Vector2(5,0),
					mark + Vector2(0,5), mark + Vector2(-5,0)]), tint)
			elif room in choices and room not in visited:
				draw_string(ThemeDB.fallback_font, mark + Vector2(-3, 4), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, tint)
			elif room in cleared and room != current:
				draw_polyline(PackedVector2Array([mark + Vector2(-4, 0), mark + Vector2(-1, 3),
					mark + Vector2(4, -3)]), tint, 1.15, true)

		draw_circle(project_point(player_at), 3.2, Color("#201b20"))
		draw_circle(project_point(player_at), 2.15, Color("#fff3d3"))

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
	_diagram.custom_minimum_size = Vector2(197, 166)
	_diagram.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_diagram)
	_hint = Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_theme_font_size_override(&"font_size", 14)
	_hint.modulate = GOLD
	root.add_child(_hint)


func setup(rooms: Array[Rect2i], edges: Array[Vector2i], corridors: Array[PackedVector3Array]) -> void:
	_diagram.rooms = rooms
	_diagram.edges = edges
	_diagram.corridor_paths = corridors
	var bounds := Rect2(rooms[0])
	for room: Rect2i in rooms:
		bounds = bounds.merge(Rect2(room))
	_diagram.bounds = bounds.grow(2.0)
	_diagram.queue_redraw()


func enter_room(room: int, title: String, visited: Array[int], cleared: Array[int]) -> void:
	_current.text = "◆ %d/7  %s" % [visited.size(), title]
	_diagram.current = room
	_diagram.visited = visited.duplicate()
	_diagram.cleared = cleared.duplicate()
	_diagram.opened.clear()
	_diagram.queue_redraw()
	_hint.text = ""
	_hint.hide()


func show_passages(exits: Array[int], explored: Array[int], names: Array[String], back_name: String) -> void:
	_diagram.opened = exits.duplicate()
	_diagram.explored = explored.duplicate()
	_diagram.queue_redraw()
	var lines := PackedStringArray(names)
	if not back_name.is_empty():
		lines.append("Назад  %s" % back_name)
	_hint.text = "\n".join(lines)
	_hint.visible = not lines.is_empty()


func set_player_position(at: Vector2) -> void:
	if _diagram.player_at.distance_squared_to(at) >= 0.04:
		_diagram.player_at = at
		_diagram.queue_redraw()
