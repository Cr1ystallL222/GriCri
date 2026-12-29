class_name CombatAudio
extends Node

## Пул проигрывателей для боевых SFX, шагов/приземления, ударов по игроку,
## сердцебиения при низком HP и бесшовного эмбиента крипты (44.1 kHz).

const SOUND_PATHS: Dictionary = {
	&"swing_light": "res://assets/audio/swing_light.wav",
	&"swing_heavy": "res://assets/audio/swing_heavy.wav",
	&"hit_flesh": "res://assets/audio/hit_flesh.wav",
	&"hit_heavy": "res://assets/audio/hit_heavy.wav",
	&"parry_clang": "res://assets/audio/parry_clang.wav",
	&"execution_crunch": "res://assets/audio/execution_crunch.wav",
	&"dash_whoosh": "res://assets/audio/dash_whoosh.wav",
	&"weapon_draw": "res://assets/audio/weapon_draw.wav",
	&"weapon_throw": "res://assets/audio/weapon_throw.wav",
	&"arrow_deflect": "res://assets/audio/arrow_deflect.wav",
	&"footstep_1": "res://assets/audio/footstep_stone_1.wav",
	&"footstep_2": "res://assets/audio/footstep_stone_2.wav",
	&"land_heavy": "res://assets/audio/land_heavy.wav",
	&"player_hurt": "res://assets/audio/player_hurt.wav",
	&"kick_whoosh": "res://assets/audio/kick_whoosh.wav",
	&"kick_impact": "res://assets/audio/kick_impact.wav",
	&"heartbeat": "res://assets/audio/heartbeat_low_hp.wav",
}

const AMBIENT_PATH: String = "res://assets/audio/crypt_ambient.wav"

@export var pool_size: int = 10

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _cursor: int = 0
var _step_toggle: bool = false
var _ambient_player: AudioStreamPlayer
var _heartbeat_player: AudioStreamPlayer
var _heartbeat_timer: float = 0.0
var _low_hp_level: float = 0.0
var sfx_volume_offset_db: float = 0.0
var ambient_volume_db: float = -14.5


func _ready() -> void:
	for key: StringName in SOUND_PATHS.keys():
		var path: String = str(SOUND_PATHS[key])
		if ResourceLoader.exists(path):
			_streams[key] = load(path)

	for _i: int in range(pool_size):
		var asp: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(asp)
		_players.append(asp)

	# Бесшовный фоновый гул подземелья
	if ResourceLoader.exists(AMBIENT_PATH):
		var amb: AudioStream = load(AMBIENT_PATH) as AudioStream
		if amb != null:
			_ambient_player = AudioStreamPlayer.new()
			_ambient_player.stream = amb
			_ambient_player.volume_db = -14.5
			_ambient_player.finished.connect(_on_ambient_finished)
			add_child(_ambient_player)
			_ambient_player.play()

	_heartbeat_player = AudioStreamPlayer.new()
	add_child(_heartbeat_player)


func _process(delta: float) -> void:
	if _low_hp_level <= 0.05 or not _streams.has(&"heartbeat"):
		return
	_heartbeat_timer -= delta
	if _heartbeat_timer <= 0.0:
		var interval: float = lerpf(1.15, 0.68, _low_hp_level)
		_heartbeat_timer = interval
		_heartbeat_player.stream = _streams[&"heartbeat"] as AudioStream
		_heartbeat_player.volume_db = lerpf(-12.0, -2.5, _low_hp_level)
		_heartbeat_player.pitch_scale = lerpf(0.95, 1.12, _low_hp_level)
		_heartbeat_player.play()


func set_low_hp_intensity(intensity: float) -> void:
	_low_hp_level = clampf(intensity, 0.0, 1.0)


func apply_audio_settings(sfx_db: float, ambient_db: float) -> void:
	sfx_volume_offset_db = sfx_db
	ambient_volume_db = ambient_db
	if is_instance_valid(_ambient_player):
		_ambient_player.volume_db = ambient_volume_db


func play_footstep() -> void:
	_step_toggle = not _step_toggle
	play(&"footstep_1" if _step_toggle else &"footstep_2", -9.5, 0.09)


func play(sound_id: StringName, volume_db: float = -4.0, pitch_jitter: float = 0.08) -> void:
	if not _streams.has(sound_id) or _players.is_empty():
		return
	var stream: AudioStream = _streams[sound_id] as AudioStream
	if stream == null:
		return

	var asp: AudioStreamPlayer = _players[_cursor]
	_cursor = (_cursor + 1) % _players.size()
	asp.stream = stream
	asp.volume_db = volume_db + sfx_volume_offset_db
	asp.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	asp.play()


func _on_ambient_finished() -> void:
	if is_instance_valid(_ambient_player) and is_inside_tree():
		_ambient_player.play()


func _exit_tree() -> void:
	if is_instance_valid(_ambient_player):
		_ambient_player.stop()
	if is_instance_valid(_heartbeat_player):
		_heartbeat_player.stop()
	for asp: AudioStreamPlayer in _players:
		if is_instance_valid(asp):
			asp.stop()
	_streams.clear()
