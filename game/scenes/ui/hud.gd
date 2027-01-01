extends CanvasLayer

const PARRY_FLASH_SECONDS: float = 0.55
const VITALS_RESPONSE: float = 14.0
const LOW_HEALTH_THRESHOLD: float = 0.25
const SOULS_PER_LEVEL: int = 30

var _health_target: float = -1.0
var _health_shown: float = 0.0
var _stamina_target: float = -1.0
var _earned_souls: int = 0

var _parry_flash_remaining: float = 0.0

@onready var _hp: ShaderMaterial = %Health.material as ShaderMaterial
@onready var _progress: ProgressBar = %LevelProgress
@onready var _level: Label = %LevelLabel
@onready var _stamina: ProgressBar = %Stamina
@onready var _hp_value: Label = %HealthValue
@onready var _stamina_value: Label = %StaminaValue
@onready var _wave: Label = %Wave
@onready var _spawn_hint: Label = %SpawnHint
@onready var _souls: Label = %Souls
@onready var _crosshair: Label = %Crosshair
@onready var _parry: Label = %Parry


func _ready() -> void:
	EventBus.player_health_changed.connect(_on_health_changed)
	EventBus.player_stamina_changed.connect(_on_stamina_changed)
	EventBus.wave_started.connect(_on_wave_started)
	EventBus.wave_cleared.connect(_on_wave_cleared)
	EventBus.souls_changed.connect(_on_souls_changed)
	EventBus.enemy_killed.connect(_on_enemy_killed)
	EventBus.enemy_parried.connect(_on_enemy_parried)
	EventBus.player_died.connect(_on_player_died)
	hide_parry()


func _process(delta: float) -> void:
	var weight: float = 1.0 - exp(-VITALS_RESPONSE * delta)
	if _health_target >= 0.0 and _health_shown != _health_target:
		_health_shown = _ease_fill(_health_shown, _health_target, weight)
		_hp.set_shader_parameter(&"fill_amount", _health_shown)
	if _stamina_target >= 0.0 and _stamina.value != _stamina_target:
		_stamina.value = _ease_fill(float(_stamina.value), _stamina_target, weight)
	if _parry_flash_remaining > 0.0:
		_parry_flash_remaining -= delta
		if _parry_flash_remaining <= 0.0:
			hide_parry()


func _ease_fill(current: float, target: float, weight: float) -> float:
	var next: float = lerpf(current, target, weight)
	return target if absf(next - target) < 0.001 else next


func show_victory(caption: String = "Крипта зачищена") -> void:
	_wave.text = caption
	_crosshair.hide()
	hide_parry()


func show_spawn_hint(waiting: bool) -> void:
	_spawn_hint.visible = waiting


func hide_parry() -> void:
	_parry.hide()
	_crosshair.modulate = Color.WHITE
	_parry_flash_remaining = 0.0


func _on_health_changed(current: float, maximum: float) -> void:
	var fraction: float = clampf(current / maxf(1.0, maximum), 0.0, 1.0)
	if _health_target < 0.0:
		_health_shown = fraction
		_hp.set_shader_parameter(&"fill_amount", fraction)
	_health_target = fraction
	_hp.set_shader_parameter(&"low_health", fraction > 0.0 and fraction <= LOW_HEALTH_THRESHOLD)
	_hp_value.text = "%d / %d" % [ceili(current), ceili(maximum)]


func _on_stamina_changed(current: float, maximum: float) -> void:
	var fraction: float = clampf(current / maxf(1.0, maximum), 0.0, 1.0)
	if _stamina_target < 0.0:
		_stamina.value = fraction
	_stamina_target = fraction
	_stamina_value.text = "%d / %d" % [ceili(current), ceili(maximum)]


func _on_enemy_killed(_enemy: Node, _execution: bool, reward: int) -> void:
	_earned_souls += maxi(0, reward)
	_update_level()


func _update_level() -> void:
	var level: int = floori(float(_earned_souls) / SOULS_PER_LEVEL) + 1
	var progress: int = _earned_souls % SOULS_PER_LEVEL
	_progress.max_value = SOULS_PER_LEVEL
	_progress.value = progress
	_level.text = "Уровень %d    ·    %d / %d душ" % [level, progress, SOULS_PER_LEVEL]


func _on_wave_started(index: int, total_enemies: int) -> void:
	if index == 1:
		_earned_souls = 0
		_update_level()
	show_spawn_hint(false)
	_wave.text = "Волна %d  ·  Враги: %d" % [index, total_enemies]


func _on_wave_cleared(index: int) -> void:
	_wave.text = "Волна %d пройдена" % index


func _on_souls_changed(total: int) -> void:
	_souls.text = "Души: %d" % total


func _on_enemy_parried(_enemy: Node, _hit_point: Vector3) -> void:
	_parry_flash_remaining = PARRY_FLASH_SECONDS
	_crosshair.modulate = Color(1.0, 0.73, 0.32)
	_parry.show()


func _on_player_died() -> void:
	_wave.text = "Забег окончен"
	_crosshair.hide()
	hide_parry()
