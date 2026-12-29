extends CanvasLayer

signal route_selected(slot: int)

class RouteDiagram extends Control:
	var progress: int = 1
	var room_count: int = 7
	var branches: int = 0

	func _draw() -> void:
		var step: float = minf(30.0, (size.x - 26.0) / maxf(room_count - 1, 1))
		var left: float = (size.x - step * (room_count - 1)) * 0.5
		var track_color := Color("#6a5246")
		var warm := Color("#e6bc81")
		for i: int in room_count:
			var p := Vector2(left + i * step, 14)
			if i + 1 < room_count:
				draw_line(p, p + Vector2(step, 0), track_color, 2.0, true)
			var tint: Color = warm if i < progress else Color("#86756c")
			if i == room_count - 1:
				draw_colored_polygon(PackedVector2Array([p + Vector2(0,-6), p + Vector2(6,0),
					p + Vector2(0,6), p + Vector2(-6,0)]), tint)
			else:
				draw_circle(p, 4.5, tint)
			if i == progress - 1:
				draw_arc(p, 8.0, 0.0, TAU, 22, warm, 1.5, true)
		if branches == 0:
			return
		var junction := Vector2(size.x * 0.5, 28.0)
		var active := Vector2(left + (progress - 1) * step, 21.0)
		draw_line(active, junction, warm, 1.35, true)
		for i: int in branches:
			var endpoint := Vector2(size.x * (0.50 if branches == 1 else (0.25 if i == 0 else 0.75)), 47.0)
			draw_line(junction, endpoint, warm, 1.6, true)
			draw_circle(endpoint, 4.0, Color("#f0c797"))


var _diagram: RouteDiagram
var _targets: Array[Button] = []
var _root: VBoxContainer
var _history: Label
var _hint: Label
var _options: HBoxContainer
var _selecting: bool = false


func _ready() -> void:
	layer = 23
	process_mode = Node.PROCESS_MODE_ALWAYS
	var panel := PanelContainer.new()
	add_child(panel)
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -281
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
	_root = VBoxContainer.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_theme_constant_override(&"separation", 6)
	panel.add_child(_root)
	var title := Label.new()
	title.text = "Маршрут"
	title.modulate = Color("#e0c49f")
	_root.add_child(title)
	_history = Label.new()
	_history.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_history.custom_minimum_size.x = 240
	_history.add_theme_font_size_override(&"font_size", 15)
	_root.add_child(_history)
	_diagram = RouteDiagram.new()
	_diagram.custom_minimum_size = Vector2(240, 32)
	_diagram.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_diagram)
	_options = HBoxContainer.new()
	_options.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_options)
	for i: int in 2:
		var button := Button.new()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override(&"font_size", 14)
		button.pressed.connect(route_selected.emit.bind(i))
		_options.add_child(button)
		_targets.append(button)
	_hint = Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size.x = 240
	_hint.add_theme_font_size_override(&"font_size", 14)
	_hint.modulate = Color("#dfbc8b")
	_root.add_child(_hint)
	_options.hide()


func show_route(visited: int, total: int, current: String, previous: String) -> void:
	_diagram.progress = visited
	_diagram.room_count = total
	_diagram.branches = 0
	_diagram.custom_minimum_size.y = 31
	_diagram.queue_redraw()
	_history.text = ("● %s   →\n" % previous if not previous.is_empty() else "") + ("◆ %d/%d  %s" % [visited, total, current])
	_hint.text = ""
	_selecting = false
	_options.hide()


func offer(names: Array[String]) -> void:
	_diagram.branches = names.size()
	_diagram.custom_minimum_size.y = 53
	_diagram.queue_redraw()
	_options.show()
	for i: int in _targets.size():
		var button: Button = _targets[i]
		button.visible = i < names.size()
		if button.visible:
			button.text = "%d\n%s" % [i + 1, names[i]]
			button.tooltip_text = names[i]
	_hint.text = "Выбери выход"
	_selecting = true
	_targets[0].grab_focus()


func mark_exit(room_name: String) -> void:
	_diagram.branches = 0
	_diagram.custom_minimum_size.y = 31
	_diagram.queue_redraw()
	_selecting = false
	_options.hide()
	_hint.text = "За решёткой → %s" % room_name


func _input(event: InputEvent) -> void:
	if not _selecting or not event is InputEventKey or not event.pressed or event.echo:
		return
	var slot: int = -1
	match event.physical_keycode:
		KEY_1, KEY_KP_1: slot = 0
		KEY_2, KEY_KP_2: slot = 1
	if slot >= 0 and _targets[slot].visible:
		get_viewport().set_input_as_handled()
		route_selected.emit(slot)
