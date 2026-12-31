class_name PlayerSettings
extends RefCounted

## Хуки пользовательских настроек игрока (сохраняются в user://settings.cfg).
## Сделано так, чтобы Dev 2 мог напрямую привязать слайдеры меню паузы / главного меню
## через PlayerSettings.set_setting(...) и PlayerSettings.apply_to_player(player)
## без правок player.gd и общих автозагрузок.

const SETTINGS_PATH: String = "user://settings.cfg"
const SECTION: String = "player"

const DEFAULTS: Dictionary = {
	"mouse_sensitivity": 0.0024,
	"fov": 82.0,
	"psx_pixel_size": 1.25,
	"psx_enabled": true,
	"sfx_volume_db": 0.0,
	"ambient_volume_db": -14.0,
}

static var _cache: Dictionary = {}
static var _loaded: bool = false


static func load_settings() -> Dictionary:
	if _loaded:
		return _cache
	_cache = DEFAULTS.duplicate()
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		for key: String in DEFAULTS.keys():
			if cfg.has_section_key(SECTION, key):
				_cache[key] = cfg.get_value(SECTION, key, DEFAULTS[key])
	_loaded = true
	return _cache


static func save_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	for key: String in DEFAULTS.keys():
		cfg.set_value(SECTION, key, _cache.get(key, DEFAULTS[key]))
	cfg.save(SETTINGS_PATH)


static func get_setting(key: String, fallback: Variant = null) -> Variant:
	load_settings()
	if _cache.has(key):
		return _cache[key]
	return DEFAULTS.get(key, fallback)


static func set_setting(key: String, value: Variant, auto_save: bool = true) -> void:
	load_settings()
	match key:
		"mouse_sensitivity":
			_cache[key] = clampf(float(value), 0.0005, 0.008)
		"fov":
			_cache[key] = clampf(float(value), 65.0, 110.0)
		"psx_pixel_size":
			_cache[key] = clampf(float(value), 1.0, 4.0)
		"psx_enabled":
			_cache[key] = bool(value)
		"sfx_volume_db":
			_cache[key] = clampf(float(value), -40.0, 6.0)
		"ambient_volume_db":
			_cache[key] = clampf(float(value), -40.0, 6.0)
		_:
			_cache[key] = value
	if auto_save:
		save_settings()


static func reset_defaults() -> void:
	_cache = DEFAULTS.duplicate()
	_loaded = true
	save_settings()


static func apply_to_player(player: Node) -> void:
	if player == null:
		return
	var s: Dictionary = load_settings()
	if player.has_method("apply_player_settings"):
		player.call("apply_player_settings", s)
