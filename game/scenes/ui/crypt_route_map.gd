extends CanvasLayer

const Controls := preload("res://scenes/ui/expedition_controls.gd")

const Profile := preload("res://scenes/ui/expedition_profile.gd")

const GOLD := Color("#ebc48e")
const MUTED := Color("#806f68")

class Diagram extends Control:
	var rooms: Array[Rect2i]
	var edges: Array[Vector2i]
	var corridor_paths: Array[PackedVector3Array]
	var bounds: Rect2
	var room_names: PackedStringArray
	var max_zoom: float = 1.23
	var show_names: bool = false
	var current: int = -1
	var opened: Array[int] = []
	var explored: Array[int] = []
	var cleared: Array[int] = []
	var visited: Array[int] = []
	var player_at := Vector2.ZERO
	var facing := Vector2.UP
	var boss_room: int
	var shrine_room: int
	var shop_room: int
	var treasury_rooms: Array[int] = []

	func project_point(at: Vector2) -> Vector2:
		var fit: float = minf((size.x - 12) / bounds.size.x, (size.y - 12) / bounds.size.y)
		var ratio: float = minf(fit, max_zoom)
		return (at - bounds.get_center()) * ratio + size * 0.5

	func reframe() -> void:
		if current < 0:
			return
		bounds = Rect2(rooms[current])
		for room: int in visited:
			bounds = bounds.merge(Rect2(rooms[room]))
		for edge: int in opened:
			bounds = bounds.merge(Rect2(rooms[edges[edge].y]))
		bounds = bounds.grow(6.0)
		queue_redraw()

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
			if show_names and rect.size.x >= 38 and rect.size.y >= 28:
				var font_size: int = 10
				var label_text: String = room_names[room]
				var font: Font = ThemeDB.fallback_font
				if font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= rect.size.x - 6:
					draw_string(font, Vector2(rect.position.x + 2.0, rect.end.y - 5.0), label_text,
						HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 4.0, font_size, tint)
					mark.y -= 4.0
			if room == shrine_room:
				var shrine_tint := Color("#95ddc3") if room not in cleared else Color("#729188")
				draw_line(mark + Vector2(-4, 0), mark + Vector2(4, 0), shrine_tint, 1.65, true)
				draw_line(mark + Vector2(0, -4), mark + Vector2(0, 4), shrine_tint, 1.65, true)
			elif room == shop_room:
				draw_circle(mark, 4.5, Color("#f0ca76"))
				draw_circle(mark, 2.4, fill)
			elif room in treasury_rooms:
				var glyph := Rect2(mark - Vector2(5, 3), Vector2(10, 7))
				draw_rect(glyph, Color("#d7adf0"))
				if room not in cleared:
					draw_rect(glyph.grow(-1.5), fill)
			elif room == boss_room:
				draw_colored_polygon(PackedVector2Array([mark + Vector2(0,-5), mark + Vector2(5,0),
					mark + Vector2(0,5), mark + Vector2(-5,0)]), tint)
			elif room in choices and room not in visited:
				draw_string(ThemeDB.fallback_font, mark + Vector2(-3, 4), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, tint)
			elif room in cleared and room != current:
				draw_polyline(PackedVector2Array([mark + Vector2(-4, 0), mark + Vector2(-1, 3),
					mark + Vector2(4, -3)]), tint, 1.15, true)

		var point: Vector2 = project_point(player_at)
		var wing: Vector2 = facing.orthogonal()
		var marker := PackedVector2Array([point + facing * 5.4, point - facing * 3.4 + wing * 3.1,
			point - facing * 3.4 - wing * 3.1])
		draw_colored_polygon(marker, Color("#fff3d3"))
		marker.append(marker[0])
		draw_polyline(marker, Color("#211b1e"), 1.1, true)

var _diagram: Diagram
var _current: Label
var _hint: Label
var _shrine_hint: Label
var _overview: Diagram
var _overview_paths: Label
var _overlay: Control
var _panel: PanelContainer
var _cinematic_locked: bool = false


func _ready() -> void:
	layer = 23
	process_mode = Node.PROCESS_MODE_ALWAYS
	var panel := PanelContainer.new()
	_panel = panel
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

	_shrine_hint = Label.new()
	_shrine_hint.modulate = Color("#baddc4")
	_shrine_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_shrine_hint)
	_shrine_hint.hide()
	var footer := Label.new()
	footer.text = "%s  ·  Карта уровня" % Controls.hint(&"expedition_atlas")
	footer.modulate = Color("#b8a69a")
	footer.add_theme_font_size_override(&"font_size", 12)
	root.add_child(footer)

	_overlay = Control.new()
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shade := ColorRect.new()
	shade.color = Color(0.026, 0.020, 0.028, 0.78)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var atlas := PanelContainer.new()
	atlas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(atlas)
	atlas.anchor_left = 0.19
	atlas.anchor_right = 0.81
	atlas.anchor_top = 0.10
	atlas.anchor_bottom = 0.90
	atlas.add_theme_stylebox_override(&"panel", style)
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override(&"separation", 14)
	atlas.add_child(content)
	var heading := Label.new()
	heading.text = Profile.FORTRESS_NAME
	heading.modulate = GOLD
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override(&"font_size", 23)
	content.add_child(heading)
	_overview = Diagram.new()
	_overview.show_names = true
	_overview.max_zoom = 3.70
	_overview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_overview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overview.custom_minimum_size = Vector2(0, 100)
	content.add_child(_overview)
	_overview_paths = Label.new()
	_overview_paths.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overview_paths.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overview_paths.modulate = GOLD
	content.add_child(_overview_paths)
	_overview_paths.hide()
	var legend := Label.new()
	legend.text = "▲  Вы здесь     ?  Новый проход     ✓  Зачищено     +  Источник     ◆  Король     ▣  Сокровища     ○  Лавка"
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	legend.modulate = GOLD
	content.add_child(legend)
	var close := Label.new()
	close.text = "Отпустите %s, чтобы закрыть" % Controls.hint(&"expedition_atlas")
	close.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	close.modulate = Color("#b8a69a")
	content.add_child(close)
	_overlay.hide()


func _input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_action(&"expedition_atlas"):
		return
	if get_tree().paused or _cinematic_locked:
		return
	_set_atlas_visible(event.is_pressed())
	get_viewport().set_input_as_handled()


func set_cinematic_lock(locked: bool) -> void:
	_cinematic_locked = locked
	if locked:
		_set_atlas_visible(false)


func _process(_delta: float) -> void:
	if _overlay.visible and get_tree().paused:
		_set_atlas_visible(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and is_instance_valid(_overlay):
		_set_atlas_visible(false)


func _set_atlas_visible(showing: bool) -> void:
	if showing == _overlay.visible:
		return
	_overlay.visible = showing
	_panel.visible = not showing
	if showing:
		_overview.queue_redraw()


func show_shrine_hint(hint: String) -> void:
	if _shrine_hint.text != hint:
		_shrine_hint.text = hint
		_shrine_hint.visible = not hint.is_empty()


func setup(rooms: Array[Rect2i], edges: Array[Vector2i], corridors: Array[PackedVector3Array],
		names: PackedStringArray, boss: int, shrine: int, treasures: Array[int] = [], shop: int = -1) -> void:
	var bounds := Rect2(rooms[0])
	for room: Rect2i in rooms:
		bounds = bounds.merge(Rect2(room))
	for diagram: Diagram in [_diagram, _overview]:
		diagram.rooms = rooms
		diagram.edges = edges
		diagram.corridor_paths = corridors
		diagram.room_names = names
		diagram.bounds = bounds.grow(2.0)
		diagram.boss_room = boss
		diagram.shrine_room = shrine
		diagram.treasury_rooms = treasures
		diagram.shop_room = shop
		diagram.queue_redraw()


func enter_room(room: int, title: String, visited: Array[int], cleared: Array[int]) -> void:
	_current.text = title
	for diagram: Diagram in [_diagram, _overview]:
		diagram.current = room
		diagram.visited = visited
		diagram.cleared = cleared
		diagram.queue_redraw()
	_hint.text = ""
	_hint.hide()


func show_passages(exits: Array[int], explored: Array[int], names: Array[String], back_name: String) -> void:
	for diagram: Diagram in [_diagram, _overview]:
		diagram.opened = exits.duplicate()
		diagram.explored = explored
		diagram.queue_redraw()
	var lines := PackedStringArray(names)
	if not back_name.is_empty():
		lines.append("Назад  %s" % back_name)
	_hint.text = "\n".join(lines)
	_hint.visible = not lines.is_empty()
	_overview_paths.text = "    ·    ".join(lines)
	_overview_paths.visible = not lines.is_empty()


func set_player_position(at: Vector2, facing: Vector2) -> void:
	if _diagram.player_at.distance_squared_to(at) >= 0.04 or _diagram.facing.dot(facing) < 0.998:
		_diagram.player_at = at
		_diagram.facing = facing
		_diagram.queue_redraw()
		_overview.player_at = at
		_overview.facing = facing
		if _overlay.visible:
			_overview.queue_redraw()
