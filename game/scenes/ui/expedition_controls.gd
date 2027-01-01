extends Node
const PATH: String = "user://controls.cfg"
const NAMES: Dictionary[StringName, String] = {
	&"move_forward": "Вперёд", &"move_back": "Назад",
	&"move_left": "Влево", &"move_right": "Вправо",
	&"jump": "Прыжок", &"dash": "Рывок",
	&"attack_primary": "Атака", &"block_parry": "Блок и парирование",
	&"kick": "Пинок", &"weapon_throw": "Бросок оружия", &"inspect_weapon": "Осмотр оружия",
	&"interact": "Взаимодействие", &"weapon_1": "Первое оружие",
	&"weapon_2": "Второе оружие", &"expedition_inventory": "Инвентарь",
	&"expedition_atlas": "Карта", &"expedition_return": "Вернуться после победы",
}
const EXTRA_KEYS: Dictionary[StringName, Key] = {
	&"kick": KEY_F, &"weapon_throw": KEY_Q,
	&"expedition_inventory": KEY_I, &"expedition_atlas": KEY_TAB, &"expedition_return": KEY_B,
}
const PAD_BUTTONS: Dictionary[StringName, JoyButton] = {
	&"kick": JOY_BUTTON_LEFT_SHOULDER, &"weapon_throw": JOY_BUTTON_RIGHT_SHOULDER,
	&"inspect_weapon": JOY_BUTTON_RIGHT_STICK, &"jump": JOY_BUTTON_A, &"dash": JOY_BUTTON_B, &"interact": JOY_BUTTON_X,
	&"weapon_1": JOY_BUTTON_DPAD_LEFT, &"weapon_2": JOY_BUTTON_DPAD_RIGHT,
	&"expedition_inventory": JOY_BUTTON_Y, &"expedition_atlas": JOY_BUTTON_BACK,
	&"expedition_return": JOY_BUTTON_START,
}
const PAD_LABELS: Dictionary[StringName, String] = {
	&"kick": "LB", &"weapon_throw": "RB", &"inspect_weapon": "R3",
	&"attack_primary": "RT", &"block_parry": "LT", &"jump": "A", &"dash": "B",
	&"interact": "X", &"weapon_1": "←", &"weapon_2": "→",
	&"expedition_inventory": "Y", &"expedition_atlas": "View", &"expedition_return": "Menu",
}
static var _defaults: Dictionary[StringName, InputEvent] = {}
static var _overrides: Dictionary[StringName, InputEvent] = {}


static func setup() -> void:
	if not _defaults.is_empty():
		return
	for action: StringName in NAMES:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.25)
			if action == &"inspect_weapon":
				var mouse := InputEventMouseButton.new()
				mouse.button_index = MOUSE_BUTTON_MIDDLE
				InputMap.action_add_event(action, mouse)
			else:
				var key := InputEventKey.new()
				key.physical_keycode = EXTRA_KEYS[action]
				InputMap.action_add_event(action, key)
		_defaults[action] = InputMap.action_get_events(action)[0]
	for action: StringName in PAD_BUTTONS:
		var button := InputEventJoypadButton.new()
		button.button_index = PAD_BUTTONS[action]
		button.device = -1
		InputMap.action_add_event(action, button)
	_bind_axis(&"move_left", JOY_AXIS_LEFT_X, -1.0)
	_bind_axis(&"move_right", JOY_AXIS_LEFT_X, 1.0)
	_bind_axis(&"move_forward", JOY_AXIS_LEFT_Y, -1.0)
	_bind_axis(&"move_back", JOY_AXIS_LEFT_Y, 1.0)
	_bind_axis(&"attack_primary", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_bind_axis(&"block_parry", JOY_AXIS_TRIGGER_LEFT, 1.0)
	var config := ConfigFile.new()
	if config.load(PATH) != OK:
		return
	for action: StringName in NAMES:
		var stored: Variant = config.get_value("bindings", action, null)
		if stored is InputEventKey or stored is InputEventMouseButton:
			_set_binding(action, stored as InputEvent)
			_overrides[action] = stored


static func _bind_axis(action: StringName, axis: JoyAxis, direction: float) -> void:
	var motion := InputEventJoypadMotion.new()
	motion.axis = axis
	motion.axis_value = direction
	motion.device = -1
	InputMap.action_add_event(action, motion)


static func default_for(action: StringName) -> InputEvent:
	setup()
	return _defaults[action]


static func binding_for(action: StringName) -> InputEvent:
	setup()
	return _overrides.get(action, _defaults[action])


static func save_bindings(bindings: Dictionary[StringName, InputEvent]) -> Error:
	setup()
	var config := ConfigFile.new()
	for action: StringName in bindings:
		config.set_value("bindings", action, bindings[action])
	var result: Error = config.save(PATH)
	if result == OK:
		for action: StringName in NAMES:
			_set_binding(action, bindings.get(action, _defaults[action]))
		_overrides = bindings.duplicate()
	return result


static func _set_binding(action: StringName, binding: InputEvent) -> void:
	Input.action_release(action)
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventKey or event is InputEventMouseButton:
			InputMap.action_erase_event(action, event)
	InputMap.action_add_event(action, binding)


static func describe(event: InputEvent) -> String:
	if event is InputEventKey:
		var key := event as InputEventKey
		var physical: Key = key.physical_keycode
		if physical == 0:
			return OS.get_keycode_string(key.keycode)
		var localized: Key = physical
		if DisplayServer.get_name() != "headless":
			localized = DisplayServer.keyboard_get_keycode_from_physical(physical)
		return OS.get_keycode_string(localized if localized != 0 else physical)
	var mouse := event as InputEventMouseButton
	match mouse.button_index:
		MOUSE_BUTTON_LEFT: return "ЛКМ"
		MOUSE_BUTTON_RIGHT: return "ПКМ"
		MOUSE_BUTTON_MIDDLE: return "СКМ"
		_: return "Мышь %d" % mouse.button_index


static func hint(action: StringName) -> String:
	if not Input.get_connected_joypads().is_empty() and PAD_LABELS.has(action):
		return PAD_LABELS[action]
	return describe(binding_for(action))


var player: PlayerController


func _physics_process(delta: float) -> void:
	if not is_instance_valid(player) or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or player.health_component.is_dead:
		return
	var pads: Array[int] = Input.get_connected_joypads()
	if pads.is_empty():
		return
	var stick := Vector2(Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_X), Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_Y))
	var strength: float = minf(stick.length(), 1.0)
	if strength <= 0.2:
		return
	var motion := InputEventMouseMotion.new()
	motion.relative = stick.normalized() * pow((strength - 0.2) / 0.8, 1.5) * 1140.0 * delta
	get_viewport().push_input(motion, true)
