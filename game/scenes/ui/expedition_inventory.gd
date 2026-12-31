extends CanvasLayer

const Profile := preload("res://scenes/ui/expedition_profile.gd")
const Style := preload("res://scenes/ui/expedition_style.gd")

var player: PlayerController
var in_hub: bool
var _root: Control
var _shade: ColorRect
var _layout: HBoxContainer
var _headline: Label
var _wallet: Label
var _list: VBoxContainer
var _equipment: VBoxContainer
var _status: Label
var _prompt: Label
var _toast: Label
var _relics: VBoxContainer
var _close: Button
var _shop: bool
var _mouse_mode: Input.MouseMode
var _base_hp: float
var _base_stamina: float
var _toast_left: float
var _tabs: HBoxContainer
var _focus_id: String
var _actions: VBoxContainer
var _rows: ButtonGroup
var _category: String = "all"


func setup(actor: PlayerController, hub: bool) -> void:
	player = actor
	in_hub = hub
	_base_hp = player.health_component.max_hp
	_base_stamina = player.max_stamina
	refresh_profile()


func _ready() -> void:
	layer = 38
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = Style.theme()
	_relics = VBoxContainer.new()
	_root.add_child(_relics)
	_relics.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	_relics.offset_left = -192
	_relics.offset_right = -20
	_relics.offset_top = 109
	_relics.grow_vertical = Control.GROW_DIRECTION_END
	_relics.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hints := VBoxContainer.new()
	_root.add_child(hints)
	hints.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	hints.offset_left = -258
	hints.offset_right = 258
	hints.offset_top = -189
	hints.offset_bottom = -104
	hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast = _hud_label(hints, 17, Style.GOLD)
	_prompt = _hud_label(hints, 16, Style.PALE)
	var footer: Label = _hud_label(hints, 13, Style.MUTED)
	footer.text = "I  ·  Инвентарь"
	_shade = ColorRect.new()
	_shade.color = Color(0.029, 0.021, 0.028, 0.85)
	_root.add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := PanelContainer.new()
	_shade.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.anchor_left = 0.12
	frame.anchor_right = 0.88
	frame.anchor_top = 0.08
	frame.anchor_bottom = 0.92
	frame.add_theme_stylebox_override(&"panel", Style.box(Style.DARK, Color("#9b7557"), 18))
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 13)
	frame.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	_headline = Style.heading("", 34)
	_headline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_headline)
	_wallet = Style.label("", 17, Style.GOLD)
	header.add_child(_wallet)
	_close = _button(header, "Закрыть  [Esc]", close_panel)
	column.add_child(HSeparator.new())
	_tabs = HBoxContainer.new()
	column.add_child(_tabs)
	_layout = HBoxContainer.new()
	_layout.add_theme_constant_override(&"separation", 16)
	_layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_layout)
	_list = _scroll_column(_layout)
	_equipment = _scroll_column(_layout)
	_status = Style.label("", 15, Style.GOLD)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)
	_shade.hide()


func _scroll_column(parent: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var result := VBoxContainer.new()
	result.add_theme_constant_override(&"separation", 7)
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(result)
	return result


func _hud_label(parent: VBoxContainer, pixels: int, color: Color) -> Label:
	var line: Label = Style.label("", pixels, color)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.add_theme_color_override(&"font_outline_color", Color("#120f12"))
	line.add_theme_constant_override(&"outline_size", 7)
	parent.add_child(line)
	return line


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or not is_instance_valid(player):
		return
	if key.physical_keycode == KEY_I or key.keycode == KEY_I:
		if _shade.visible:
			close_panel()
		else:
			open_panel(false)
		get_viewport().set_input_as_handled()
	elif _shade.visible and key.keycode == KEY_ESCAPE:
		close_panel()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _toast_left > 0.0:
		_toast_left -= delta
		if _toast_left <= 0.0:
			_toast.text = ""


func open_panel(shop: bool) -> void:
	if not is_instance_valid(player) or player.cinematic_locked or player.health_component.is_dead:
		return
	if (shop and not in_hub) or _shade.visible or get_tree().paused:
		return
	_shop = shop
	_category = "all"
	_focus_id = ""
	_status.text = ""
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	_rebuild()
	_shade.show()
	_close.grab_focus()


func close_panel() -> void:
	if not _shade.visible:
		return
	_shade.hide()
	get_tree().paused = false
	Input.mouse_mode = _mouse_mode


func set_prompt(message: String) -> void:
	_prompt.text = message


func announce(message: String) -> void:
	_toast.text = message
	_toast_left = 3.2


func refresh_profile() -> void:
	Profile.apply_stats(player, _base_hp, _base_stamina)
	_clear(_relics)
	for id: String in Profile.RELICS:
		if Profile.count(id) > 0:
			var line: Label = Style.label("%s  %s" % [Profile.mark(id), Profile.title(id)], 13, Style.GOLD)
			line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			line.add_theme_color_override(&"font_outline_color", Color("#120f12"))
			line.add_theme_constant_override(&"outline_size", 6)
			_relics.add_child(line)


func _rebuild() -> void:
	_headline.text = "Лавка угольщика" if _shop else "Инвентарь"
	var souls: int = SaveManager.data.souls if _shop else GameManager.get_total_souls()
	_wallet.text = "◈  Души  %d   " % souls
	_clear(_tabs)
	_clear(_list)
	_clear(_equipment)
	var categories := {"all": "Все", "weapon": "Оружие", "armor": "Доспехи",
		"jewel": "Украшения", "supply": "Припасы", "relic": "Реликвии"}
	for filter: String in categories:
		var tab: Button = _button(_tabs, categories[filter], _select_category.bind(filter))
		tab.disabled = filter == _category

	_rows = ButtonGroup.new()
	var first_id: String = ""
	for id: String in Profile.ITEMS:
		var kind: String = Profile.kind(id)
		var total: int = Profile.count(id)
		if _category != "all" and kind != _category:
			continue
		if not _shop and total <= 0:
			continue
		if first_id.is_empty():
			first_id = id
		var text: String = "%s  %s" % [Profile.mark(id), Profile.title(id)]
		if _shop:
			text += "   ·   %d" % int(Profile.ITEMS[id][2]) if total == 0 or kind == "supply" else "   ·   Куплено"
		elif total > 1:
			text += "   ×%d" % total
		var row: Button = _button(_list, text, _select_item.bind(id))
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.toggle_mode = true
		row.button_group = _rows
		row.set_meta(&"item_id", id)
	if first_id.is_empty():
		_list.add_child(Style.label("Здесь пока пусто.", 15, Style.MUTED))
	if not Profile.ITEMS.has(_focus_id) or (_category != "all" and Profile.kind(_focus_id) != _category):
		_focus_id = first_id
	for button: Button in _rows.get_buttons():
		if button.get_meta(&"item_id") == _focus_id:
			button.set_pressed_no_signal(true)
			break
	_actions = VBoxContainer.new()
	_actions.add_theme_constant_override(&"separation", 8)
	_equipment.add_child(_actions)
	_show_item()
	if not _shop:
		_equipment.add_child(HSeparator.new())
		_equipment.add_child(Style.heading("Снаряжение", 23))
		for slot: String in Profile.SLOT_NAMES:
			var id: String = Profile.equipped(slot)
			_equipment.add_child(Style.label("%s  ·  %s" % [Profile.SLOT_NAMES[slot], Profile.title(id)], 15, Style.MUTED))


func _select_category(category: String) -> void:
	_category = category
	_focus_id = ""
	_status.text = ""
	_rebuild()


func _select_item(id: String) -> void:
	_focus_id = id
	_status.text = ""
	_show_item()


func _show_item() -> void:
	_clear(_actions)
	if _focus_id.is_empty():
		return
	var id: String = _focus_id
	var kind: String = Profile.kind(id)
	var copy: Label = Style.label(Profile.ITEMS[id][3], 16)
	copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_actions.add_child(Style.heading(Profile.title(id), 25))
	_actions.add_child(Style.label(Profile.KIND_NAMES[kind], 14, Style.GOLD))
	_actions.add_child(copy)
	if _shop:
		var price: int = int(Profile.ITEMS[id][2])
		var owned: bool = Profile.count(id) > 0 and kind != "supply"
		var caption: String = "Уже в коллекции" if owned else "Купить за %d душ" % price
		var buy: Button = _button(_actions, caption, _buy.bind(id))
		buy.disabled = owned or SaveManager.data.souls < price
		if not owned and buy.disabled:
			_actions.add_child(Style.label("Не хватает %d душ" % (price - SaveManager.data.souls), 15, Style.MUTED))
	elif kind == "weapon":
		for slot: String in ["main", "side"]:
			_slot_button(id, slot)
	elif kind in ["armor", "jewel"]:
		_slot_button(id, kind)
	elif kind == "supply":
		_button(_actions, "Использовать", _use_tonic)
	else:
		_actions.add_child(Style.label("Действует автоматически", 15, Style.GOLD))


func _slot_button(id: String, slot: String) -> void:
	var chosen: bool = Profile.equipped(slot) == id
	var caption: String = "Надето  ·  %s" if chosen else "Экипировать  ·  %s"
	var button: Button = _button(_actions, caption % Profile.SLOT_NAMES[slot], _equip.bind(id, slot))
	button.disabled = chosen or (slot == "side" and Profile.equipped("main") == id and Profile.equipped("side").is_empty())

	if chosen and slot != "main":
		_button(_actions, "Снять  ·  %s" % Profile.SLOT_NAMES[slot], _unequip.bind(slot))


func _unequip(slot: String) -> void:
	if slot == "side" and player.combat.state != CombatController.CombatState.IDLE:
		_status.text = "Завершите текущее действие с оружием."
		return
	if not Profile.unequip(slot):
		return
	if slot == "side":
		Profile.apply_weapons(player)
	refresh_profile()
	_status.text = "Снято  ·  %s" % Profile.SLOT_NAMES[slot]
	_rebuild()


func _buy(id: String) -> void:
	if not _shop or not in_hub or not Profile.buy(id):
		return
	refresh_profile()
	_status.text = "Куплено  ·  %s" % Profile.title(id)
	_rebuild()


func _equip(id: String, slot: String) -> void:
	if Profile.kind(id) == "weapon" and player.combat.state != CombatController.CombatState.IDLE:
		_status.text = "Завершите текущее действие с оружием."
		return
	if not Profile.equip(id, slot):
		return
	if Profile.kind(id) == "weapon":
		Profile.apply_weapons(player, 0 if slot == "main" else 1)
	refresh_profile()
	_status.text = "Экипировано  ·  %s" % Profile.title(id)
	_rebuild()


func _use_tonic() -> void:
	if Profile.use_tonic(player):
		_status.text = "Здоровье восстановлено."
		_focus_id = "" if Profile.count("bone_tonic") == 0 else "bone_tonic"
		_rebuild()
	else:
		_status.text = "Здоровье уже полное."


static func _button(parent: Control, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.pressed.connect(action)
	parent.add_child(button)
	return button


static func _clear(parent: Control) -> void:
	for child: Node in parent.get_children():
		parent.remove_child(child)
		child.queue_free()
