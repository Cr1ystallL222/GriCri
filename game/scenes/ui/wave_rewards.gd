class_name WaveRewardsPanel
extends CanvasLayer

signal reward_chosen(reward: Resource)

var _upgrades: Array[UpgradeData] = []
var _curses: Array[CurseData] = []
var _visible_choices: Array[Resource] = []
var _buttons: Array[Button] = []
var _viewing_curses: bool = false
var _previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE

@onready var _heading: Label = %Heading
@onready var _choices: VBoxContainer = %Choices
@onready var _switch_view: Button = %SwitchView


func _ready() -> void:
	hide()
	for child: Node in _choices.get_children():
		var button: Button = child as Button
		button.pressed.connect(_choose.bind(_buttons.size()))
		_buttons.append(button)
	_switch_view.pressed.connect(_toggle_view)


func present(upgrades: Array[UpgradeData], curses: Array[CurseData]) -> void:
	_upgrades = upgrades
	_curses = curses
	_previous_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_viewing_curses = _upgrades.is_empty()
	if _viewing_curses:
		EventBus.altar_opened.emit()
	show()
	_update_choices()


func dismiss() -> void:
	if visible:
		hide()
		Input.mouse_mode = _previous_mouse_mode


func _toggle_view() -> void:
	_viewing_curses = not _viewing_curses
	if _viewing_curses:
		EventBus.altar_opened.emit()
	_update_choices()


func _update_choices() -> void:
	_visible_choices.clear()
	_switch_view.visible = not _curses.is_empty() and not _upgrades.is_empty()
	if _viewing_curses or _upgrades.is_empty():
		_heading.text = "Кровавый алтарь"
		_switch_view.text = "К улучшениям"
		for curse: CurseData in _curses:
			_visible_choices.append(curse)
	else:
		_heading.text = "Выбери одно улучшение"
		_switch_view.text = "Кровавый алтарь"
		for upgrade: UpgradeData in _upgrades:
			_visible_choices.append(upgrade)

	for index: int in _buttons.size():
		var button: Button = _buttons[index]
		button.visible = index < _visible_choices.size()
		if not button.visible:
			continue
		var reward: Resource = _visible_choices[index]
		if reward is UpgradeData:
			var upgrade: UpgradeData = reward as UpgradeData
			button.text = "%s\n%s" % [upgrade.display_name, upgrade.description]
		elif reward is CurseData:
			var curse: CurseData = reward as CurseData
			button.text = "%s\nЦена: %s\nДар: %s" % [
				curse.display_name, curse.downside_description, curse.upside_description
			]
	if not _visible_choices.is_empty():
		_buttons[0].grab_focus()


func _choose(index: int) -> void:
	if not visible or index >= _visible_choices.size():
		return
	var reward: Resource = _visible_choices[index]
	dismiss()
	reward_chosen.emit(reward)
