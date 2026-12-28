extends CanvasLayer

const PARRY_FLASH_SECONDS: float = 0.55

var _parry_flash_remaining: float = 0.0

@onready var _hp: ShaderMaterial = %Health.material as ShaderMaterial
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
	EventBus.enemy_parried.connect(_on_enemy_parried)
	EventBus.player_died.connect(_on_player_died)
	hide_parry()


func _process(delta: float) -> void:
	_parry_flash_remaining -= delta
	if _parry_flash_remaining <= 0.0:
		hide_parry()


func show_victory() -> void:
	_wave.text = "Крипта зачищена"
	_crosshair.hide()
	hide_parry()


func show_spawn_hint(waiting: bool) -> void:
	_spawn_hint.visible = waiting


func hide_parry() -> void:
	_parry.hide()
	_crosshair.modulate = Color.WHITE
	set_process(false)


func _on_health_changed(current: float, maximum: float) -> void:
	_hp.set_shader_parameter(&"fill_amount", clampf(current / maxf(1.0, maximum), 0.0, 1.0))
	_hp_value.text = "%d / %d" % [ceili(current), ceili(maximum)]


func _on_stamina_changed(current: float, maximum: float) -> void:
	_stamina.max_value = maxf(1.0, maximum)
	_stamina.value = current
	_stamina_value.text = "%d / %d" % [ceili(current), ceili(maximum)]


func _on_wave_started(index: int, total_enemies: int) -> void:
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
	set_process(true)


func _on_player_died() -> void:
	_wave.text = "Забег окончен"
	_crosshair.hide()
	hide_parry()
