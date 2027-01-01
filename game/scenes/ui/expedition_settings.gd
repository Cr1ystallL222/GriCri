extends ColorRect

signal closed()

const Style := preload("res://scenes/ui/expedition_style.gd")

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
	frame.custom_minimum_size.x = 560.0
	frame.add_theme_stylebox_override(&"panel", Style.box(Style.DARK, Color("#896f56"), 22))
	center.add_child(frame)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override(&"separation", 13)
	frame.add_child(stack)
	stack.add_child(Style.heading("Настройки", 34))
	_slider(stack, "mouse_sensitivity", "Чувствительность мыши", 0.0005, 0.008, 0.0001, 1000.0, "%.1f")
	_slider(stack, "fov", "Поле зрения", 65.0, 110.0, 1.0, 1.0, "%.0f°")
	_slider(stack, "sfx_volume_db", "Громкость эффектов", -40.0, 6.0, 1.0, 1.0, "%.0f дБ")
	_slider(stack, "ambient_volume_db", "Громкость окружения", -40.0, 6.0, 1.0, 1.0, "%.0f дБ")
	_psx = CheckButton.new()
	_psx.text = "Эффекты PSX"
	_psx.button_pressed = bool(PlayerSettings.get_setting("psx_enabled"))
	stack.add_child(_psx)
	_slider(stack, "psx_pixel_size", "Размер пикселя PSX", 1.0, 4.0, 0.05, 1.0, "%.2f")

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


func _apply() -> void:
	for key: String in _sliders:
		PlayerSettings.set_setting(key, _sliders[key].value, false)
	PlayerSettings.set_setting("psx_enabled", _psx.button_pressed, false)
	PlayerSettings.save_settings()
	_close()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	closed.emit()
	queue_free()
