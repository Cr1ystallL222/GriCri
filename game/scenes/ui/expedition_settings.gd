extends ColorRect

signal closed()

const Style := preload("res://scenes/ui/expedition_style.gd")

const Controls := preload("res://scenes/ui/expedition_controls.gd")

var _bindings: Dictionary[StringName, InputEvent] = {}
var _binding_buttons: Dictionary[StringName, Button] = {}
var _listening: StringName
var _binding_status: Label
var _sliders: Dictionary[String, HSlider] = {}
var _psx: CheckButton


func _ready() -> void:
	color = Color(0.06, 0.045, 0.05, 0.96)
	theme = Style.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := PanelContainer.new()
	frame.custom_minimum_size.x = 600.0
	frame.add_theme_stylebox_override(&"panel", Style.box(Style.DARK, Color("#896f56"), 22))
	center.add_child(frame)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override(&"separation", 13)
	frame.add_child(stack)
	stack.add_child(Style.heading("Настройки", 34))
	var tabs := TabContainer.new()
	stack.add_child(tabs)
	var display := VBoxContainer.new()
	display.name = "Игра и звук"
	display.add_theme_constant_override(&"separation", 13)
	tabs.add_child(display)
	_slider(display, "mouse_sensitivity", "Чувствительность мыши", 0.0005, 0.008, 0.0001, 1000.0, "%.1f")
	_slider(display, "fov", "Поле зрения", 65.0, 110.0, 1.0, 1.0, "%.0f°")
	_slider(display, "sfx_volume_db", "Громкость эффектов", -40.0, 6.0, 1.0, 1.0, "%.0f дБ")
	_slider(display, "ambient_volume_db", "Громкость окружения", -40.0, 6.0, 1.0, 1.0, "%.0f дБ")
	_psx = CheckButton.new()
	_psx.text = "Эффекты PSX"
	_psx.button_pressed = bool(PlayerSettings.get_setting("psx_enabled"))
	display.add_child(_psx)
	_slider(display, "psx_pixel_size", "Размер пикселя PSX", 1.0, 4.0, 0.05, 1.0, "%.2f")

	_build_bindings(tabs)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override(&"separation", 10)
	stack.add_child(actions)
	var reset := Button.new()
	reset.text = "По умолчанию"
	reset.pressed.connect(_reset_controls)
	actions.add_child(reset)
	var apply := Button.new()
	apply.text = "Сохранить и выйти"
	apply.pressed.connect(_apply)
	actions.add_child(apply)
	apply.grab_focus()


func _slider(parent: VBoxContainer, key: String, title: String, low: float, high: float,
		step: float, scale_by: float, format: String) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var name_label: Label = Style.label(title, 16)
	name_label.custom_minimum_size.x = 218.0
	row.add_child(name_label)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = float(PlayerSettings.get_setting(key))
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	_sliders[key] = slider
	var value_label: Label = Style.label(format % (slider.value * scale_by), 15, Style.GOLD)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.custom_minimum_size.x = 76.0
	row.add_child(value_label)
	slider.value_changed.connect(func(value: float) -> void: value_label.text = format % (value * scale_by))


func _reset_controls() -> void:
	for key: String in _sliders:
		_sliders[key].value = float(PlayerSettings.DEFAULTS[key])
	_psx.button_pressed = bool(PlayerSettings.DEFAULTS["psx_enabled"])
	_listening = &""
	for action: StringName in _bindings:
		_bindings[action] = Controls.default_for(action)
		_binding_buttons[action].text = Controls.describe(_bindings[action])
	_binding_status.text = ""


func _apply() -> void:
	if Controls.save_bindings(_bindings) != OK:
		_binding_status.text = "Не удалось записать настройки управления."
		return
	for key: String in _sliders:
		PlayerSettings.set_setting(key, _sliders[key].value, false)
	PlayerSettings.set_setting("psx_enabled", _psx.button_pressed, false)
	PlayerSettings.save_settings()
	_close()


func _build_bindings(tabs: TabContainer) -> void:
	var panel := VBoxContainer.new()
	panel.name = "Управление"
	tabs.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 220.0
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	panel.add_child(scroll)
	var entries := VBoxContainer.new()
	entries.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(entries)
	for action: StringName in Controls.NAMES:
		var row := HBoxContainer.new()
		entries.add_child(row)
		var caption: Label = Style.label(Controls.NAMES[action], 16)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(caption)
		var button := Button.new()
		_bindings[action] = Controls.binding_for(action)
		button.text = Controls.describe(_bindings[action])
		button.custom_minimum_size.x = 166.0
		button.pressed.connect(_listen_for.bind(action))
		row.add_child(button)
		_binding_buttons[action] = button
	_binding_status = Style.label("", 14, Style.GOLD)
	panel.add_child(_binding_status)
	panel.add_child(Style.label("Геймпад · левый стик — движение · правый — обзор · LT / RT — блок и удар", 13))


func _listen_for(action: StringName) -> void:
	if not _listening.is_empty():
		_binding_buttons[_listening].text = Controls.describe(_bindings[_listening])
	_listening = action
	_binding_buttons[action].text = "Ввод…"
	_binding_status.text = "Нажмите клавишу или кнопку мыши. Esc отменяет ввод."


func _input(event: InputEvent) -> void:
	if _listening.is_empty() or not event.is_pressed() or event.is_echo():
		return
	var candidate: InputEvent
	if event is InputEventKey:
		get_viewport().set_input_as_handled()
		var key := event as InputEventKey
		if key.keycode == KEY_ESCAPE:
			_finish_binding()
			return
		var cleaned := InputEventKey.new()
		cleaned.physical_keycode = key.physical_keycode
		cleaned.keycode = key.keycode if key.physical_keycode == 0 else 0
		candidate = cleaned
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]:
			return
		get_viewport().set_input_as_handled()
		var cleaned := InputEventMouseButton.new()
		cleaned.button_index = button.button_index
		candidate = cleaned
	else:
		return
	for action: StringName in _bindings:
		if action != _listening and candidate.is_match(_bindings[action], true):
			_binding_status.text = "Уже назначено — " + Controls.NAMES[action]
			return
	_bindings[_listening] = candidate
	_finish_binding()


func _finish_binding() -> void:
	_binding_buttons[_listening].text = Controls.describe(_bindings[_listening])
	_listening = &""
	_binding_status.text = ""


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	closed.emit()
	queue_free()
