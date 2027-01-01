extends CanvasLayer

const Style := preload("res://scenes/ui/expedition_style.gd")


func present(cause: String, souls: int, items: int) -> void:
	layer = 45
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.theme = Style.theme()
	shade.color = Color(0.055, 0.021, 0.027, 0.86)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := PanelContainer.new()
	frame.custom_minimum_size.x = 460
	frame.add_theme_stylebox_override(&"panel", Style.box(Style.DARK, Color("#92524b"), 25))
	center.add_child(frame)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override(&"separation", 13)
	frame.add_child(stack)
	var title: Label = Style.heading("Вы погибли", 47)
	title.add_theme_color_override(&"font_color", Color("#e4917c"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(title)
	stack.add_child(HSeparator.new())
	var killer: Label = Style.label("Причина гибели · %s" % cause, 21)
	killer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(killer)
	var loss: Label = Style.label("Душ потеряно — %d    ·    Предметов: %d" % [souls, items], 17, Style.GOLD)
	loss.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(loss)
	var restart: Label = Style.label("Следующая вылазка начнётся с коротким мечом.", 15, Style.MUTED)
	restart.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(restart)
	var button := Button.new()
	button.text = "Продолжить в убежище"
	button.pressed.connect(_dismiss)
	stack.add_child(button)

	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	button.grab_focus()


func _dismiss() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().paused = false
	queue_free()
