extends Control

const Profile := preload("res://scenes/ui/expedition_profile.gd")
const Style := preload("res://scenes/ui/expedition_style.gd")
var _meter: ProgressBar
var _caption: Label
var _stack: VBoxContainer
var _stage: int
var _route: PackedScene


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	theme = Style.theme()
	var shade := ColorRect.new()
	shade.color = Style.DARK
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stack = VBoxContainer.new()
	_stack.custom_minimum_size.x = 350
	_stack.add_theme_constant_override(&"separation", 14)
	center.add_child(_stack)
	var heading: Label = Style.heading(Profile.FORTRESS_NAME, 38)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stack.add_child(heading)
	_caption = Style.label("Загрузка уровня…", 16, Style.MUTED)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stack.add_child(_caption)
	_meter = ProgressBar.new()
	_meter.custom_minimum_size.y = 12
	_meter.show_percentage = false
	_meter.add_theme_stylebox_override(&"fill", Style.box(Color("#b78051"), Style.GOLD, 0))
	_meter.add_theme_stylebox_override(&"background", Style.box(Color("#30262c"), Color("#645149"), 0))
	_stack.add_child(_meter)

func _process(_delta: float) -> void:
	# Leave a render frame between opening the screen, loading resources and building the level.
	_stage += 1
	if _stage == 2:
		_route = load(Profile.ROUTE) as PackedScene
		if _route == null:
			_fail()
			return
		_meter.value = 50.0
		_caption.text = "Открываем ворота…"
	elif _stage == 4:
		set_process(false)
		if get_tree().change_scene_to_packed(_route) != OK:
			_fail()


func _fail() -> void:
	set_process(false)
	_meter.hide()
	_caption.text = "Не удалось загрузить Твердыню."
	var back := Button.new()
	back.text = "Вернуться в убежище"
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file(Profile.HUB))
	_stack.add_child(back)
	back.grab_focus()
