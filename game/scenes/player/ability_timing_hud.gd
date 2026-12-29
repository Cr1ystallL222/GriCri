class_name AbilityTimingHUD
extends CanvasLayer

## Временный примитивный HUD-прототип таймингов, Sweet Spot зарядки и КД способностей оружия.
## Читает исключительно CombatController.get_ability_hud_snapshot(), чтобы Dev 2 мог
## позже заменить этот слой полноценным готическим интерфейсом в scenes/ui/hud.tscn.

var _combat: CombatController = null

var _timing_box: Control = null
var _timing_label: Label = null
var _timing_track: ColorRect = null
var _timing_sweet: ColorRect = null
var _timing_fill: ColorRect = null
var _timing_cursor: ColorRect = null
var _feedback_label: Label = null

var _slot_nodes: Array[Dictionary] = []


func setup(combat_controller: CombatController) -> void:
	_combat = combat_controller


func _ready() -> void:
	layer = 22
	_build_ui()


func _build_ui() -> void:
	var root: Control = Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# 1. Центральная полоска тайминга / Sweet Spot (появляется только при зарядке или открытом окне)
	_timing_box = Control.new()
	_timing_box.name = "TimingBarBox"
	_timing_box.anchor_left = 0.5
	_timing_box.anchor_right = 0.5
	_timing_box.anchor_top = 0.5
	_timing_box.anchor_bottom = 0.5
	_timing_box.offset_left = -125.0
	_timing_box.offset_right = 125.0
	_timing_box.offset_top = 56.0
	_timing_box.offset_bottom = 96.0
	_timing_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timing_box.visible = false
	root.add_child(_timing_box)

	_timing_label = Label.new()
	_timing_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_timing_label.offset_bottom = 18.0
	_timing_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timing_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timing_label.add_theme_font_size_override("font_size", 12)
	_timing_label.add_theme_color_override("font_color", Color(0.95, 0.88, 0.72))
	_timing_label.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.03))
	_timing_label.add_theme_constant_override("outline_size", 4)
	_timing_box.add_child(_timing_label)

	var track_border: ColorRect = ColorRect.new()
	track_border.position = Vector2(10.0, 20.0)
	track_border.size = Vector2(230.0, 14.0)
	track_border.color = Color(0.28, 0.24, 0.20, 0.92)
	track_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timing_box.add_child(track_border)

	_timing_track = ColorRect.new()
	_timing_track.position = Vector2(2.0, 2.0)
	_timing_track.size = Vector2(226.0, 10.0)
	_timing_track.color = Color(0.06, 0.06, 0.07, 0.95)
	_timing_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track_border.add_child(_timing_track)

	_timing_sweet = ColorRect.new()
	_timing_sweet.position = Vector2.ZERO
	_timing_sweet.size = Vector2(0.0, 10.0)
	_timing_sweet.color = Color(0.98, 0.76, 0.20, 0.52)
	_timing_sweet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timing_track.add_child(_timing_sweet)

	_timing_fill = ColorRect.new()
	_timing_fill.position = Vector2.ZERO
	_timing_fill.size = Vector2(0.0, 10.0)
	_timing_fill.color = Color(0.76, 0.78, 0.84, 0.85)
	_timing_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timing_track.add_child(_timing_fill)

	_timing_cursor = ColorRect.new()
	_timing_cursor.position = Vector2(0.0, -2.0)
	_timing_cursor.size = Vector2(3.0, 14.0)
	_timing_cursor.color = Color(1.0, 0.98, 0.90, 1.0)
	_timing_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timing_track.add_child(_timing_cursor)

	# 2. Короткий фидбэк тайминга под полоской
	_feedback_label = Label.new()
	_feedback_label.name = "TimingFeedback"
	_feedback_label.anchor_left = 0.5
	_feedback_label.anchor_right = 0.5
	_feedback_label.anchor_top = 0.5
	_feedback_label.anchor_bottom = 0.5
	_feedback_label.offset_left = -190.0
	_feedback_label.offset_right = 190.0
	_feedback_label.offset_top = 98.0
	_feedback_label.offset_bottom = 122.0
	_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feedback_label.add_theme_font_size_override("font_size", 14)
	_feedback_label.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.03))
	_feedback_label.add_theme_constant_override("outline_size", 4)
	_feedback_label.visible = false
	root.add_child(_feedback_label)

	# 3. Нижняя панель 3-х слотов КД способностей (внизу по центру — не пересекается с HUD Dev 2)
	var bar_holder: HBoxContainer = HBoxContainer.new()
	bar_holder.name = "AbilityBar"
	bar_holder.anchor_left = 0.5
	bar_holder.anchor_right = 0.5
	bar_holder.anchor_top = 1.0
	bar_holder.anchor_bottom = 1.0
	bar_holder.offset_left = -242.0
	bar_holder.offset_right = 242.0
	bar_holder.offset_top = -84.0
	bar_holder.offset_bottom = -14.0
	bar_holder.alignment = BoxContainer.ALIGNMENT_CENTER
	bar_holder.add_theme_constant_override("separation", 8)
	bar_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar_holder)

	_slot_nodes.clear()
	for i: int in 3:
		_slot_nodes.append(_create_ability_slot(bar_holder, i))


func _create_ability_slot(parent: Control, index: int) -> Dictionary:
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "Slot%d" % index
	panel.custom_minimum_size = Vector2(156.0, 68.0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.06, 0.07, 0.86)
	style.border_width_left = 2
	style.border_width_right = 2
	style.border_width_top = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.32, 0.28, 0.24, 0.95)
	style.content_margin_left = 6.0
	style.content_margin_right = 6.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vbox)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(top_row)

	var title_lbl: Label = Label.new()
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_lbl.clip_text = true
	title_lbl.add_theme_font_size_override("font_size", 11)
	title_lbl.add_theme_color_override("font_color", Color(0.94, 0.88, 0.78))
	top_row.add_child(title_lbl)

	var status_lbl: Label = Label.new()
	status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_lbl.add_theme_font_size_override("font_size", 11)
	status_lbl.add_theme_color_override("font_color", Color(0.62, 0.92, 0.62))
	top_row.add_child(status_lbl)

	var bar_bg: ColorRect = ColorRect.new()
	bar_bg.custom_minimum_size = Vector2(140.0, 9.0)
	bar_bg.color = Color(0.03, 0.03, 0.04, 0.95)
	bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(bar_bg)

	var bar_fill: ColorRect = ColorRect.new()
	bar_fill.position = Vector2.ZERO
	bar_fill.size = Vector2(140.0, 9.0)
	bar_fill.color = Color(0.36, 0.72, 0.42, 0.95)
	bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_bg.add_child(bar_fill)

	var hint_lbl: Label = Label.new()
	hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_lbl.clip_text = true
	hint_lbl.add_theme_font_size_override("font_size", 9)
	hint_lbl.add_theme_color_override("font_color", Color(0.66, 0.64, 0.62))
	vbox.add_child(hint_lbl)

	return {
		"panel": panel,
		"style": style,
		"title": title_lbl,
		"status": status_lbl,
		"bar_bg": bar_bg,
		"bar_fill": bar_fill,
		"hint": hint_lbl,
	}


func _process(_delta: float) -> void:
	if _combat == null or not is_instance_valid(_combat):
		return

	var snap: Dictionary = _combat.get_ability_hud_snapshot()
	_update_timing_bar(snap.get("timing_bar", {}) as Dictionary)
	_update_feedback(snap.get("feedback", {}) as Dictionary)

	var slot_keys: Array[String] = ["signature", "dash_strike", "jump_slam"]
	for i: int in range(mini(slot_keys.size(), _slot_nodes.size())):
		var data: Dictionary = snap.get(slot_keys[i], {}) as Dictionary
		_update_slot(_slot_nodes[i], data)


func _update_timing_bar(bar: Dictionary) -> void:
	var vis: bool = bool(bar.get("visible", false))
	_timing_box.visible = vis
	if not vis:
		return

	var track_w: float = _timing_track.size.x
	var progress: float = clampf(float(bar.get("progress", 0.0)), 0.0, 1.0)
	var sweet_min: float = clampf(float(bar.get("sweet_min", 0.0)), 0.0, 1.0)
	var sweet_max: float = clampf(float(bar.get("sweet_max", 0.0)), 0.0, 1.0)
	var in_sweet: bool = bool(bar.get("in_sweet_spot", false))
	var overcharged: bool = bool(bar.get("overcharged", false))
	var on_cd: bool = bool(bar.get("on_cooldown", false))
	var mode: StringName = bar.get("mode", &"none") as StringName

	_timing_label.text = str(bar.get("label", ""))

	if sweet_max > sweet_min and not on_cd:
		_timing_sweet.visible = true
		_timing_sweet.position.x = track_w * sweet_min
		_timing_sweet.size.x = track_w * (sweet_max - sweet_min)
		_timing_sweet.color = Color(1.0, 0.84, 0.22, 0.85) if in_sweet else Color(0.95, 0.72, 0.18, 0.44)
	else:
		_timing_sweet.visible = false

	_timing_fill.size.x = track_w * progress
	_timing_cursor.position.x = clampf(track_w * progress - 1.5, 0.0, track_w - 3.0)

	if mode == &"rapier_focus":
		_timing_fill.color = Color(0.45, 0.88, 1.0, 0.95)
		_timing_label.add_theme_color_override("font_color", Color(0.65, 0.94, 1.0))
	elif on_cd:
		_timing_fill.color = Color(0.45, 0.47, 0.52, 0.78)
		_timing_label.add_theme_color_override("font_color", Color(0.68, 0.72, 0.78))
	elif overcharged:
		_timing_fill.color = Color(0.84, 0.24, 0.20, 0.90)
		_timing_label.add_theme_color_override("font_color", Color(0.96, 0.42, 0.36))
	elif in_sweet:
		_timing_fill.color = Color(1.0, 0.84, 0.24, 0.96)
		_timing_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.38))
	else:
		_timing_fill.color = Color(0.76, 0.78, 0.82, 0.82)
		_timing_label.add_theme_color_override("font_color", Color(0.92, 0.86, 0.74))


func _update_feedback(fb: Dictionary) -> void:
	var txt: String = str(fb.get("text", ""))
	var alpha: float = clampf(float(fb.get("alpha", 0.0)), 0.0, 1.0)
	if txt.is_empty() or alpha <= 0.01:
		_feedback_label.visible = false
		return

	_feedback_label.visible = true
	_feedback_label.text = txt
	_feedback_label.modulate.a = alpha
	var quality: StringName = fb.get("quality", &"none") as StringName
	match quality:
		&"perfect":
			_feedback_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.32))
		&"miss":
			_feedback_label.add_theme_color_override("font_color", Color(0.92, 0.42, 0.40))
		&"cooldown":
			_feedback_label.add_theme_color_override("font_color", Color(0.68, 0.76, 0.86))
		_:
			_feedback_label.add_theme_color_override("font_color", Color(0.90, 0.86, 0.78))


func _update_slot(slot: Dictionary, data: Dictionary) -> void:
	var style: StyleBoxFlat = slot["style"] as StyleBoxFlat
	var title_lbl: Label = slot["title"] as Label
	var status_lbl: Label = slot["status"] as Label
	var bar_bg: ColorRect = slot["bar_bg"] as ColorRect
	var bar_fill: ColorRect = slot["bar_fill"] as ColorRect
	var hint_lbl: Label = slot["hint"] as Label

	var cd_rem: float = float(data.get("cooldown_remaining", 0.0))
	var cd_total: float = maxf(0.01, float(data.get("cooldown_total", 1.0)))
	var ready: bool = bool(data.get("ready", true))
	var window_active: bool = bool(data.get("window_active", false))
	var is_active: bool = bool(data.get("active", false))
	var active_ratio: float = clampf(float(data.get("active_ratio", 0.0)), 0.0, 1.0)

	title_lbl.text = str(data.get("name", "—"))
	hint_lbl.text = str(data.get("hint", ""))

	var bg_w: float = maxf(1.0, bar_bg.size.x)
	if is_active:
		bar_fill.size.x = bg_w * active_ratio
		bar_fill.color = Color(0.42, 0.86, 1.0, 0.96)
		status_lbl.text = "АКТ"
		status_lbl.add_theme_color_override("font_color", Color(0.55, 0.92, 1.0))
		style.border_color = Color(0.45, 0.88, 1.0, 1.0)
	elif ready:
		bar_fill.size.x = bg_w
		if window_active:
			bar_fill.color = Color(1.0, 0.84, 0.24, 1.0)
			status_lbl.text = "ЖМИ!"
			status_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.34))
			style.border_color = Color(1.0, 0.84, 0.24, 1.0)
		else:
			bar_fill.color = Color(0.36, 0.72, 0.42, 0.92)
			status_lbl.text = "ГОТОВО"
			status_lbl.add_theme_color_override("font_color", Color(0.64, 0.94, 0.64))
			style.border_color = Color(0.38, 0.34, 0.28, 0.95)
	else:
		var charge_pct: float = clampf(1.0 - (cd_rem / cd_total), 0.0, 1.0)
		bar_fill.size.x = bg_w * charge_pct
		bar_fill.color = Color(0.52, 0.42, 0.28, 0.86)
		status_lbl.text = "%.1fс" % cd_rem
		status_lbl.add_theme_color_override("font_color", Color(0.86, 0.72, 0.56))
		style.border_color = Color(0.24, 0.20, 0.20, 0.90)
