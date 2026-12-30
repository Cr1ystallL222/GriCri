class_name AbilityTimingHUD
extends CanvasLayer

## Временный примитивный HUD (зона Dev 1):
##  - Снизу по центру: 3 компактных таймера КД способностей (без центральной полоски таймингов!).
##  - Падающие вниз и исчезающие надписи РАНО! / ПОЗДНО! / ИДЕАЛЬНО! на месте старого индикатора.
##  - Справа внизу: 2 примитивных слота оружия ([1] и [2]).
##  - В 3D-проекции над выпавшим оружием: прикреплённый бейджик [E] Поднять <название>.

var _combat: CombatController = null

var _root: Control = null
var _slot_nodes: Array[Dictionary] = []
var _weapon_slot_nodes: Array[Dictionary] = []
var _pickup_badge: PanelContainer = null
var _pickup_label: Label = null
var _falling_popups: Array[Dictionary] = []


func setup(combat_controller: CombatController) -> void:
	if _combat != null and is_instance_valid(_combat) and _combat.timing_feedback.is_connected(_on_timing_feedback):
		_combat.timing_feedback.disconnect(_on_timing_feedback)
	_combat = combat_controller
	if _combat != null:
		_combat.timing_feedback.connect(_on_timing_feedback)


func _ready() -> void:
	layer = 22
	_build_ui()


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# 1. Прикреплённый в 3D-координатах бейджик подбора оружия: [E] Поднять <название>
	_pickup_badge = PanelContainer.new()
	_pickup_badge.name = "PickupBadge"
	_pickup_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pickup_badge.visible = false
	var pstyle: StyleBoxFlat = StyleBoxFlat.new()
	pstyle.bg_color = Color(0.06, 0.05, 0.06, 0.88)
	pstyle.border_width_left = 2
	pstyle.border_width_right = 2
	pstyle.border_width_top = 2
	pstyle.border_width_bottom = 2
	pstyle.border_color = Color(0.95, 0.78, 0.34, 0.96)
	pstyle.content_margin_left = 10.0
	pstyle.content_margin_right = 10.0
	pstyle.content_margin_top = 4.0
	pstyle.content_margin_bottom = 4.0
	_pickup_badge.add_theme_stylebox_override("panel", pstyle)
	_root.add_child(_pickup_badge)

	_pickup_label = Label.new()
	_pickup_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pickup_label.add_theme_font_size_override("font_size", 13)
	_pickup_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.72))
	_pickup_label.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.03))
	_pickup_label.add_theme_constant_override("outline_size", 3)
	_pickup_badge.add_child(_pickup_label)

	# 2. Нижняя панель 3-х таймеров КД способностей (внизу по центру)
	var bar_holder: HBoxContainer = HBoxContainer.new()
	bar_holder.name = "AbilityBar"
	bar_holder.anchor_left = 0.5
	bar_holder.anchor_right = 0.5
	bar_holder.anchor_top = 1.0
	bar_holder.anchor_bottom = 1.0
	bar_holder.offset_left = -228.0
	bar_holder.offset_right = 228.0
	bar_holder.offset_top = -72.0
	bar_holder.offset_bottom = -14.0
	bar_holder.alignment = BoxContainer.ALIGNMENT_CENTER
	bar_holder.add_theme_constant_override("separation", 8)
	bar_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bar_holder)

	_slot_nodes.clear()
	for i: int in 3:
		_slot_nodes.append(_create_ability_slot(bar_holder, i))

	# 3. 2 примитивных слота оружия (справа внизу)
	var w_holder: VBoxContainer = VBoxContainer.new()
	w_holder.name = "WeaponSlots"
	w_holder.anchor_left = 1.0
	w_holder.anchor_right = 1.0
	w_holder.anchor_top = 1.0
	w_holder.anchor_bottom = 1.0
	w_holder.offset_left = -224.0
	w_holder.offset_right = -20.0
	w_holder.offset_top = -92.0
	w_holder.offset_bottom = -14.0
	w_holder.add_theme_constant_override("separation", 6)
	w_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(w_holder)

	_weapon_slot_nodes.clear()
	for wi: int in 2:
		_weapon_slot_nodes.append(_create_weapon_slot(w_holder, wi))


func _create_ability_slot(parent: Control, index: int) -> Dictionary:
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "Slot%d" % index
	panel.custom_minimum_size = Vector2(146.0, 56.0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.06, 0.07, 0.84)
	style.border_width_left = 2
	style.border_width_right = 2
	style.border_width_top = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.32, 0.28, 0.24, 0.92)
	style.content_margin_left = 6.0
	style.content_margin_right = 6.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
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
	bar_bg.custom_minimum_size = Vector2(130.0, 8.0)
	bar_bg.color = Color(0.03, 0.03, 0.04, 0.95)
	bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(bar_bg)

	var bar_fill: ColorRect = ColorRect.new()
	bar_fill.position = Vector2.ZERO
	bar_fill.size = Vector2(130.0, 8.0)
	bar_fill.color = Color(0.36, 0.72, 0.42, 0.95)
	bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_bg.add_child(bar_fill)

	return {
		"panel": panel,
		"style": style,
		"title": title_lbl,
		"status": status_lbl,
		"bar_bg": bar_bg,
		"bar_fill": bar_fill,
	}


func _create_weapon_slot(parent: Control, index: int) -> Dictionary:
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "WeaponSlot%d" % (index + 1)
	panel.custom_minimum_size = Vector2(204.0, 34.0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.06, 0.07, 0.84)
	style.border_width_left = 2
	style.border_width_right = 2
	style.border_width_top = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.30, 0.26, 0.22, 0.90)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(hbox)

	var key_lbl: Label = Label.new()
	key_lbl.text = "[%d]" % (index + 1)
	key_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key_lbl.add_theme_font_size_override("font_size", 12)
	key_lbl.add_theme_color_override("font_color", Color(0.95, 0.78, 0.36))
	hbox.add_child(key_lbl)

	var name_lbl: Label = Label.new()
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.clip_text = true
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.add_theme_font_size_override("font_size", 12)
	name_lbl.add_theme_color_override("font_color", Color(0.92, 0.88, 0.82))
	hbox.add_child(name_lbl)

	return {
		"style": style,
		"key": key_lbl,
		"name": name_lbl,
	}


func _on_timing_feedback(label_text: String, quality: StringName) -> void:
	if _root == null or label_text.is_empty():
		return
	var lbl: Label = Label.new()
	lbl.text = label_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", 22 if quality == &"perfect" else 18)
	lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.02))
	lbl.add_theme_constant_override("outline_size", 5)
	match quality:
		&"perfect":
			lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.28))
		&"early":
			lbl.add_theme_color_override("font_color", Color(0.96, 0.42, 0.32))
		&"late":
			lbl.add_theme_color_override("font_color", Color(0.84, 0.44, 0.56))
		_:
			lbl.add_theme_color_override("font_color", Color(0.86, 0.82, 0.74))

	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	lbl.size = Vector2(280.0, 32.0)
	var start_pos: Vector2 = Vector2(vp_size.x * 0.5 - 140.0 + randf_range(-12.0, 12.0), vp_size.y * 0.5 + 48.0)
	lbl.position = start_pos
	_root.add_child(lbl)

	_falling_popups.append({
		"node": lbl,
		"vy": -36.0 if quality == &"perfect" else -12.0,
		"age": 0.0,
		"life": 0.95,
	})


func _process(delta: float) -> void:
	var real_dt: float = delta / maxf(Engine.time_scale, 0.05)
	_update_falling_popups(real_dt)

	if _combat == null or not is_instance_valid(_combat):
		return

	var snap: Dictionary = _combat.get_ability_hud_snapshot()

	var slot_keys: Array[String] = ["signature", "dash_strike", "jump_slam"]
	for i: int in range(mini(slot_keys.size(), _slot_nodes.size())):
		var data: Dictionary = snap.get(slot_keys[i], {}) as Dictionary
		_update_ability_slot(_slot_nodes[i], data)

	var w_slots: Array = snap.get("weapon_slots", []) as Array
	for wi: int in range(mini(w_slots.size(), _weapon_slot_nodes.size())):
		_update_weapon_slot(_weapon_slot_nodes[wi], w_slots[wi] as Dictionary)

	_update_pickup_badge(snap.get("pickup_prompt", {}) as Dictionary)


func _update_falling_popups(dt: float) -> void:
	for i: int in range(_falling_popups.size() - 1, -1, -1):
		var entry: Dictionary = _falling_popups[i]
		var lbl: Label = entry["node"] as Label
		var age: float = float(entry["age"]) + dt
		var life: float = float(entry["life"])
		if not is_instance_valid(lbl) or age >= life:
			if is_instance_valid(lbl):
				lbl.queue_free()
			_falling_popups.remove_at(i)
			continue
		var vy: float = float(entry["vy"]) + 240.0 * dt
		entry["vy"] = vy
		entry["age"] = age
		lbl.position.y += vy * dt
		lbl.modulate.a = clampf(1.0 - smoothstep(life * 0.42, life, age), 0.0, 1.0)


func _update_pickup_badge(prompt: Dictionary) -> void:
	var vis: bool = bool(prompt.get("visible", false))
	if not vis or _combat.player == null or _combat.player.camera == null:
		_pickup_badge.visible = false
		return
	var cam: Camera3D = _combat.player.camera
	var wpos: Vector3 = (prompt.get("world_pos", Vector3.ZERO) as Vector3) + Vector3(0.0, 0.42, 0.0)
	if cam.is_position_behind(wpos):
		_pickup_badge.visible = false
		return
	var screen_pos: Vector2 = cam.unproject_position(wpos)
	_pickup_label.text = str(prompt.get("text", ""))
	_pickup_badge.visible = true
	var sz: Vector2 = _pickup_badge.get_combined_minimum_size()
	var vp: Vector2 = get_viewport().get_visible_rect().size
	_pickup_badge.position = Vector2(
		clampf(screen_pos.x - sz.x * 0.5, 16.0, vp.x - sz.x - 16.0),
		clampf(screen_pos.y - sz.y, 16.0, vp.y - sz.y - 96.0)
	)


func _update_ability_slot(slot: Dictionary, data: Dictionary) -> void:
	var style: StyleBoxFlat = slot["style"] as StyleBoxFlat
	var title_lbl: Label = slot["title"] as Label
	var status_lbl: Label = slot["status"] as Label
	var bar_bg: ColorRect = slot["bar_bg"] as ColorRect
	var bar_fill: ColorRect = slot["bar_fill"] as ColorRect

	var cd_rem: float = float(data.get("cooldown_remaining", 0.0))
	var cd_total: float = maxf(0.01, float(data.get("cooldown_total", 1.0)))
	var ready: bool = bool(data.get("ready", true))
	var is_active: bool = bool(data.get("active", false))
	var active_ratio: float = clampf(float(data.get("active_ratio", 0.0)), 0.0, 1.0)

	title_lbl.text = str(data.get("name", "—"))

	var bg_w: float = maxf(1.0, bar_bg.size.x)
	if is_active:
		bar_fill.size.x = bg_w * active_ratio
		bar_fill.color = Color(0.42, 0.86, 1.0, 0.96)
		status_lbl.text = "АКТ"
		status_lbl.add_theme_color_override("font_color", Color(0.55, 0.92, 1.0))
		style.border_color = Color(0.45, 0.88, 1.0, 1.0)
	elif ready:
		bar_fill.size.x = bg_w
		bar_fill.color = Color(0.36, 0.72, 0.42, 0.92)
		status_lbl.text = "ГОТОВО"
		status_lbl.add_theme_color_override("font_color", Color(0.64, 0.94, 0.64))
		style.border_color = Color(0.36, 0.32, 0.26, 0.92)
	else:
		var charge_pct: float = clampf(1.0 - (cd_rem / cd_total), 0.0, 1.0)
		bar_fill.size.x = bg_w * charge_pct
		bar_fill.color = Color(0.52, 0.42, 0.28, 0.86)
		status_lbl.text = "%.1fс" % cd_rem
		status_lbl.add_theme_color_override("font_color", Color(0.86, 0.72, 0.56))
		style.border_color = Color(0.24, 0.20, 0.20, 0.88)


func _update_weapon_slot(slot: Dictionary, data: Dictionary) -> void:
	var style: StyleBoxFlat = slot["style"] as StyleBoxFlat
	var name_lbl: Label = slot["name"] as Label
	var equipped: bool = bool(data.get("equipped", false))
	var is_empty: bool = bool(data.get("empty", true))

	name_lbl.text = str(data.get("name", "Пусто"))
	if equipped:
		style.border_color = Color(0.96, 0.78, 0.32, 1.0)
		style.bg_color = Color(0.14, 0.11, 0.09, 0.92)
		name_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.78))
	elif is_empty:
		style.border_color = Color(0.22, 0.20, 0.20, 0.70)
		style.bg_color = Color(0.05, 0.05, 0.06, 0.65)
		name_lbl.add_theme_color_override("font_color", Color(0.46, 0.45, 0.45))
	else:
		style.border_color = Color(0.34, 0.30, 0.26, 0.88)
		style.bg_color = Color(0.07, 0.06, 0.07, 0.82)
		name_lbl.add_theme_color_override("font_color", Color(0.78, 0.75, 0.70))
