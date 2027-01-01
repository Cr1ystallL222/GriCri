extends Control

const Style := preload("res://scenes/ui/expedition_style.gd")
const Profile := preload("res://scenes/ui/expedition_profile.gd")
const SettingsPanel := preload("res://scenes/ui/expedition_settings.gd")
const Controls := preload("res://scenes/ui/expedition_controls.gd")
const BACKDROP := preload("res://scenes/ui/expedition_backdrop.gdshader")


var _menu: VBoxContainer
var _settings_button: Button


func _ready() -> void:
	Controls.setup()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	GameManager.current_state = GameManager.RunState.MENU
	theme = Style.theme()
	var art := ColorRect.new()
	add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paint := ShaderMaterial.new()
	paint.shader = BACKDROP
	art.material = paint
	var inset := MarginContainer.new()
	add_child(inset)
	inset.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inset.add_theme_constant_override(&"margin_left", 64)
	inset.add_theme_constant_override(&"margin_right", 32)
	var area := VBoxContainer.new()
	_menu = area
	area.alignment = BoxContainer.ALIGNMENT_CENTER
	area.add_theme_constant_override(&"separation", 13)
	inset.add_child(area)
	area.add_child(Style.heading("GriCri", 86))
	area.add_child(Style.label(Profile.FORTRESS_NAME.to_upper(), 16, Style.MUTED))
	var rule := HSeparator.new()
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rule.custom_minimum_size.x = 280
	area.add_child(rule)
	var enter := Button.new()
	enter.text = "Начать игру" if not FileAccess.file_exists("user://save.json") else "Войти в убежище"
	enter.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	enter.custom_minimum_size.x = 280
	enter.pressed.connect(begin)
	area.add_child(enter)
	enter.grab_focus()
	_settings_button = Button.new()
	_settings_button.text = "Настройки"
	_settings_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_settings_button.custom_minimum_size.x = 280
	_settings_button.pressed.connect(_open_settings)
	area.add_child(_settings_button)
	var leave := Button.new()
	leave.text = "Выход"
	leave.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	leave.custom_minimum_size.x = 280
	leave.pressed.connect(get_tree().quit)
	area.add_child(leave)


func _open_settings() -> void:
	_menu.hide()
	var panel := SettingsPanel.new()
	add_child(panel)
	panel.closed.connect(_restore_menu)


func _restore_menu() -> void:
	_menu.show()
	_settings_button.grab_focus()


func begin() -> void:
	get_tree().change_scene_to_file(Profile.HUB)
