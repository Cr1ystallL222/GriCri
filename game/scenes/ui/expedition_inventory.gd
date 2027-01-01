extends CanvasLayer

const Catalog := preload("res://data/relics/relic_catalog.gd")
const Controls := preload("res://scenes/ui/expedition_controls.gd")
const Profile := preload("res://scenes/ui/expedition_profile.gd")
const SLATE := preload("res://scenes/ui/expedition_slate.gdshader")
const ItemIcon := preload("res://scenes/ui/expedition_item_icon.gd")
const Style := preload("res://scenes/ui/expedition_style.gd")

var player: PlayerController
var _root: Control
var _shade: ColorRect
var _layout: HBoxContainer
var _headline: Label
var _wallet: Label
var _list: VBoxContainer
var _equipment: VBoxContainer
var _bag: VBoxContainer
var _status: Label
var _prompt: Label
var _toast: Label
var _relic_feedback: Label
var _relic_feedback_left: float
var _relics: VBoxContainer
var _relic_card: PanelContainer
var _relic_card_body: VBoxContainer
var _inspected_relic: String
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
var _relic_stock: Array[String] = []


func setup(actor: PlayerController) -> void:
	player = actor
	_base_hp = player.health_component.max_hp
	_base_stamina = player.max_stamina
	refresh_profile()


func set_relic_stock(route_seed: int) -> void:
	var offered: Array[String] = Catalog.entries.keys()
	var rng := RandomNumberGenerator.new()
	rng.seed = route_seed ^ 2967221
	for id: String in Profile.owned_relics():
		offered.erase(id)
	_relic_stock.clear()
	var affordable: Array[String] = []
	for id: String in offered:
		if Profile.price(id) <= 102:
			affordable.append(id)
	if not affordable.is_empty():
		var id: String = affordable[rng.randi_range(0, affordable.size() - 1)]
		_relic_stock.append(id)
		offered.erase(id)
	for i: int in mini(offered.size(), 8 - _relic_stock.size()):
		var index: int = rng.randi_range(0, offered.size() - 1)
		_relic_stock.append(offered.pop_at(index))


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
	_relic_feedback = _hud_label(hints, 15, Color("#cbb7e9"))
	_relic_feedback.hide()
	_toast = _hud_label(hints, 17, Style.GOLD)
	_prompt = _hud_label(hints, 16, Style.PALE)
	var footer: Label = _hud_label(hints, 13, Style.MUTED)
	footer.text = "%s  ·  Инвентарь" % Controls.hint(&"expedition_inventory")
	_relic_card = PanelContainer.new()
	_relic_card.add_theme_stylebox_override(&"panel", Style.box(Color(0.10, 0.075, 0.07, 0.95), Style.GOLD, 14))
	_relic_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_relic_card)
	_relic_card.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_relic_card.offset_left = -378
	_relic_card.offset_right = -20
	_relic_card.offset_bottom = -128
	_relic_card.offset_top = -128
	_relic_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_relic_card_body = VBoxContainer.new()
	_relic_card_body.add_theme_constant_override(&"separation", 6)
	_relic_card.add_child(_relic_card_body)
	_relic_card.hide()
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
	_bag = VBoxContainer.new()
	_bag.add_theme_constant_override(&"separation", 7)
	_layout.add_child(_bag)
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
	if not is_instance_valid(player):
		return
	if event.is_action_pressed(&"expedition_inventory"):
		if _shade.visible:
			close_panel()
		else:
			open_panel(false)
		get_viewport().set_input_as_handled()
	elif _shade.visible and event.is_action_pressed(&"ui_cancel"):
		close_panel()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _relic_feedback_left > 0.0:
		_relic_feedback_left -= delta
		if _relic_feedback_left <= 0.0:
			_relic_feedback.hide()
	if _toast_left > 0.0:
		_toast_left -= delta
		if _toast_left <= 0.0:
			_toast.text = ""


func open_panel(shop: bool) -> bool:
	if not is_instance_valid(player) or player.cinematic_locked or player.health_component.is_dead:
		return false
	if _shade.visible or get_tree().paused:
		return false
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
	return true


func close_panel() -> void:
	if not _shade.visible:
		return
	_shade.hide()
	get_tree().paused = false
	Input.mouse_mode = _mouse_mode


func set_prompt(message: String) -> void:
	_prompt.text = message


func inspect_relic(id: String) -> void:
	if _inspected_relic == id:
		return
	_inspected_relic = id
	_relic_card.visible = not id.is_empty()
	if id.is_empty():
		return
	_clear(_relic_card_body)
	_relic_card_body.add_child(Style.heading(Profile.title(id), 20))
	var effect: Label = Style.label(Profile.description(id), 15)
	effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_relic_card_body.add_child(effect)
	var lore: String = Catalog.LORE.get(id, "")
	if not lore.is_empty():
		var note: Label = Style.label(lore, 14, Style.MUTED)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_relic_card_body.add_child(note)


func notify_relic_activation(id: String) -> void:
	_relic_feedback.text = "✦  %s" % Profile.title(id)
	_relic_feedback_left = 1.45
	_relic_feedback.show()


func announce(message: String) -> void:
	_toast.text = message
	_toast_left = 3.2


func refresh_profile() -> void:
	Profile.apply_stats(player, _base_hp, _base_stamina)
	_clear(_relics)
	var owned: Array[String] = Profile.owned_relics()
	if owned.is_empty():
		return
	var grid := GridContainer.new()
	grid.columns = 5
	grid.size_flags_horizontal = Control.SIZE_SHRINK_END
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_relics.add_child(grid)
	for index: int in mini(owned.size(), 10):
		var icon := ItemIcon.new()
		icon.item_id = owned[index]
		icon.custom_minimum_size = Vector2(26, 26)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grid.add_child(icon)
	if owned.size() > 10:
		var overflow: Label = Style.label("+%d" % (owned.size() - 10), 13, Style.GOLD)
		overflow.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_relics.add_child(overflow)



func _rebuild() -> void:
	var had_focus: bool = _shade.visible and get_viewport().gui_get_focus_owner() != null
	_headline.text = "Лавка угольщика" if _shop else "Инвентарь"
	var souls: int = GameManager.get_total_souls()
	_wallet.text = "◈  Души  %d   " % souls
	_clear(_tabs)
	_clear(_list)
	_clear(_bag)
	_clear(_equipment)
	_tabs.visible = _shop
	_bag.visible = not _shop
	(_list.get_parent() as Control).visible = _shop
	if _shop:
		_build_catalog()
	else:
		_build_bag()
	_actions = VBoxContainer.new()
	_actions.add_theme_constant_override(&"separation", 8)
	_equipment.add_child(_actions)
	_show_item()
	if not _shop:
		_equipment.add_child(HSeparator.new())
		_equipment.add_child(Style.heading("Реликвии", 21))
		var owned_relics := GridContainer.new()
		owned_relics.columns = 6
		_equipment.add_child(owned_relics)
		for id: String in Profile.owned_relics():
			var tile: Button = _item_tile(owned_relics, id, Vector2(52, 48), false)
			tile.pressed.connect(_select_item.bind(id))
		if owned_relics.get_child_count() == 0:
			_equipment.add_child(Style.label("Пока пусто", 15, Style.MUTED))

	if had_focus and get_viewport().gui_get_focus_owner() == null:
		var selected: BaseButton = _rows.get_pressed_button()
		if selected != null:
			selected.grab_focus()
		else:
			_close.grab_focus()


func _build_catalog() -> void:
	var categories := {"all": "Все", "weapon": "Оружие", "armor": "Доспехи",
		"jewel": "Украшения", "supply": "Припасы", "relic": "Реликвии"}
	for filter: String in categories:
		var tab: Button = _button(_tabs, categories[filter], _select_category.bind(filter))
		tab.disabled = filter == _category

	_rows = ButtonGroup.new()
	var first_id: String = ""
	var merchandise: Array[String] = []
	for id: String in Profile.ITEMS:
		if Profile.price(id) > 0:
			merchandise.append(id)
	merchandise.append_array(_relic_stock)
	for id: String in merchandise:
		var kind: String = Profile.kind(id)
		var total: int = Profile.count(id)
		if _category != "all" and kind != _category:
			continue
		if first_id.is_empty():
			first_id = id
		var text: String = "%s  %s" % [Profile.mark(id), Profile.title(id)]
		text += "   ·   %d" % Profile.price(id) if total == 0 or kind == "supply" else "   ·   Куплено"
		var row: Button = _button(_list, text, _select_item.bind(id))
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.toggle_mode = true
		row.button_group = _rows
		row.set_meta(&"item_id", id)
	if first_id.is_empty():
		_list.add_child(Style.label("Здесь пока пусто.", 15, Style.MUTED))
	if not (_focus_id in merchandise) or (_category != "all" and Profile.kind(_focus_id) != _category):
		_focus_id = first_id
	for button: Button in _rows.get_buttons():
		if button.get_meta(&"item_id") == _focus_id:
			button.set_pressed_no_signal(true)
			break

func _build_bag() -> void:
	var kit := Control.new()
	kit.custom_minimum_size = Vector2(492, 235)
	_bag.add_child(kit)
	var stone := Panel.new()
	stone.add_theme_stylebox_override(&"panel", Style.box(Color("#28292c"), Color("#76614a"), 0))
	stone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kit.add_child(stone)
	stone.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var slate := ColorRect.new()
	slate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stone_surface := ShaderMaterial.new()
	stone_surface.shader = SLATE
	slate.material = stone_surface
	stone.add_child(slate)
	slate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	slate.offset_left = 1
	slate.offset_top = 1
	slate.offset_right = -1
	slate.offset_bottom = -1

	var figure := ItemIcon.new()
	figure.mannequin = true
	figure.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kit.add_child(figure)
	_place(figure, Rect2(-111, 12, 222, 209))

	_loadout_slot(kit, "main", Rect2(-220, 47, 105, 121))
	_loadout_slot(kit, "armor", Rect2(-43, 74, 86, 90))
	_loadout_slot(kit, "side", Rect2(115, 47, 105, 121))
	_loadout_slot(kit, "jewel", Rect2(65, 171, 75, 58))

	var bag_title: Label = Style.heading("Сумка", 21)
	_bag.add_child(bag_title)
	var satchel := GridContainer.new()
	satchel.columns = 8
	satchel.add_theme_constant_override(&"h_separation", 3)
	satchel.add_theme_constant_override(&"v_separation", 3)
	_bag.add_child(satchel)
	var ids: Array[String] = []
	for id: String in Profile.ITEMS:
		if Profile.count(id) > 0 and Profile.kind(id) != "relic" and not _is_equipped(id):
			ids.append(id)
	if _focus_id.is_empty() or Profile.count(_focus_id) <= 0:
		_focus_id = ids[0] if not ids.is_empty() else Profile.equipped("main")
	_rows = ButtonGroup.new()
	for i: int in maxi(24, ceili(float(ids.size()) / 8.0) * 8):
		var id: String = ids[i] if i < ids.size() else ""
		var cell: Button = _item_tile(satchel, id, Vector2(59, 49), false)
		if not id.is_empty():
			cell.toggle_mode = true
			cell.button_group = _rows
			cell.set_pressed_no_signal(id == _focus_id)
			cell.pressed.connect(_select_item.bind(id))
			if Profile.count(id) > 1:
				var count: Label = Style.label("×%d" % Profile.count(id), 13, Style.PALE)
				count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				count.mouse_filter = Control.MOUSE_FILTER_IGNORE
				cell.add_child(count)
				count.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
				count.offset_top = -19
				count.offset_right = -5


func _loadout_slot(parent: Control, slot: String, area: Rect2) -> void:
	var id: String = Profile.equipped(slot)
	var tile: Button = _item_tile(parent, id, Vector2.ZERO, true)
	_place(tile, area)
	var nameplate: Label = Style.label(Profile.SLOT_NAMES[slot], 12, Style.GOLD)
	nameplate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nameplate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(nameplate)
	nameplate.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	nameplate.offset_top = -19
	tile.tooltip_text = "%s · %s" % [Profile.SLOT_NAMES[slot], Profile.title(id)]
	tile.pressed.connect(_click_slot.bind(slot))


func _click_slot(slot: String) -> void:
	var equipped: String = Profile.equipped(slot)
	var kind: String = Profile.kind(_focus_id)
	var fits: bool = (kind == "weapon" and slot in ["main", "side"]) or kind == slot
	if equipped.is_empty() and fits:
		_equip(_focus_id, slot)
	elif not equipped.is_empty():
		_select_item(equipped)


func _item_tile(parent: Control, id: String, extent: Vector2, slot: bool) -> Button:
	var tile := Button.new()
	tile.custom_minimum_size = extent
	tile.disabled = id.is_empty() and not slot
	tile.tooltip_text = "" if id.is_empty() else Profile.title(id)
	var face := Color("#39262b") if not id.is_empty() else Color("#211e23")
	var rim := Color("#886e51") if slot else Color("#594b43")
	tile.add_theme_stylebox_override(&"normal", Style.box(face, rim, 0))
	tile.add_theme_stylebox_override(&"hover", Style.box(face.lightened(0.13), Style.GOLD, 0))
	tile.add_theme_stylebox_override(&"pressed", Style.box(Color("#543933"), Style.GOLD, 0))
	tile.add_theme_stylebox_override(&"disabled", Style.box(face, rim, 0))
	parent.add_child(tile)
	if not id.is_empty():
		var icon := ItemIcon.new()
		icon.item_id = id
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(icon)
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if slot:
			icon.offset_bottom = -18
	return tile


static func _is_equipped(id: String) -> bool:
	for slot: String in Profile.SLOT_NAMES:
		if id == Profile.equipped(slot):
			return true
	return false


static func _place(control: Control, area: Rect2) -> void:
	control.anchor_left = 0.5
	control.anchor_right = 0.5
	control.offset_left = area.position.x
	control.offset_top = area.position.y
	control.offset_right = area.end.x
	control.offset_bottom = area.end.y


func _select_category(category: String) -> void:
	_category = category
	_focus_id = ""
	_status.text = ""
	_rebuild()


func _select_item(id: String) -> void:
	_focus_id = id
	_status.text = ""
	if not _shop and _rows.get_pressed_button() != null and (_is_equipped(id) or Profile.kind(id) == "relic"):
		_rows.get_pressed_button().set_pressed_no_signal(false)
	_show_item()


func _show_item() -> void:
	_clear(_actions)
	if _focus_id.is_empty():
		return
	var id: String = _focus_id
	var kind: String = Profile.kind(id)
	var copy: Label = Style.label(Profile.description(id), 16)
	copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if kind == "relic":
		var preview := ItemIcon.new()
		preview.item_id = id
		preview.custom_minimum_size = Vector2(76, 76)
		preview.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_actions.add_child(preview)
	_actions.add_child(Style.heading(Profile.title(id), 25))
	_actions.add_child(Style.label(Profile.KIND_NAMES[kind], 14, Style.GOLD))
	_actions.add_child(copy)
	if kind == "weapon":
		_show_weapon_stats(id)
	var flavor: String = Catalog.LORE.get(id, "")
	if not flavor.is_empty():
		var note: Label = Style.label(flavor, 14, Style.MUTED)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_actions.add_child(note)
	if _shop:
		var price: int = Profile.price(id)
		var owned: bool = Profile.count(id) > 0 and kind != "supply"
		var caption: String = "Уже в коллекции" if owned else "Купить за %d душ" % price
		var buy: Button = _button(_actions, caption, _buy.bind(id))
		buy.disabled = owned or GameManager.get_total_souls() < price
		if not owned and buy.disabled:
			_actions.add_child(Style.label("Не хватает %d душ" % (price - GameManager.get_total_souls()), 15, Style.MUTED))
	elif kind == "weapon":
		for slot: String in ["main", "side"]:
			_slot_button(id, slot)
	elif kind in ["armor", "jewel"]:
		_slot_button(id, kind)
	elif kind == "supply":
		_button(_actions, "Использовать", _use_tonic)
	else:
		_actions.add_child(Style.label("Действует автоматически", 15, Style.GOLD))


func _show_weapon_stats(id: String) -> void:
	var weapon: WeaponData = Profile.weapon(id)
	var held: WeaponData = player.combat.current_weapon
	if held == null or held == weapon:
		held = weapon
	else:
		_actions.add_child(Style.label("В сравнении с оружием в руке", 14, Style.MUTED))
	_weapon_stat("Лёгкий удар", weapon.light_damage, held.light_damage, 0)
	_weapon_stat("Тяжёлый удар", weapon.heavy_damage, held.heavy_damage, 0)
	_weapon_stat("Дальность, м", weapon.reach, held.reach, 2)
	_weapon_stat("Выносливость за лёгкий удар", weapon.light_stamina_cost, held.light_stamina_cost, 0, true)
	_weapon_stat("Выносливость за тяжёлый удар", weapon.heavy_stamina_cost, held.heavy_stamina_cost, 0, true)


func _weapon_stat(caption: String, value: float, baseline: float, decimals: int,
		lower_is_better: bool = false) -> void:
	var row := HBoxContainer.new()
	var name_label: Label = Style.label(caption, 15, Style.MUTED)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	var number_format: String = "%." + str(decimals) + "f"
	var difference: float = value - baseline
	var number: String = number_format % value
	var tint: Color = Style.PALE
	if not is_zero_approx(difference):
		number += ("  +" if difference > 0 else "  ") + (number_format % difference)
		var improvement: bool = difference < 0 if lower_is_better else difference > 0
		tint = Color("#99c8a9") if improvement else Color("#dc9c87")
	row.add_child(Style.label(number, 15, tint))
	_actions.add_child(row)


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
	if not _shop or not Profile.buy(id):
		return
	refresh_profile()
	_status.text = "Куплено  ·  %s" % Profile.title(id)
	_rebuild()


func _equip(id: String, slot: String) -> void:
	if Profile.kind(id) == "weapon" and Profile.weapon_on_ground(player, StringName(id)):
		_status.text = "Оружие осталось на земле. Подберите его в бою."
		return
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
