class_name CombatAudio
extends Node

## Пул проигрывателей для боевых ретро-SFX с лёгкой вариацией питча.

const SOUND_PATHS: Dictionary = {
	&"swing_light": "res://assets/audio/swing_light.wav",
	&"swing_heavy": "res://assets/audio/swing_heavy.wav",
	&"hit_flesh": "res://assets/audio/hit_flesh.wav",
	&"hit_heavy": "res://assets/audio/hit_heavy.wav",
	&"parry_clang": "res://assets/audio/parry_clang.wav",
	&"execution_crunch": "res://assets/audio/execution_crunch.wav",
	&"dash_whoosh": "res://assets/audio/dash_whoosh.wav",
	&"weapon_draw": "res://assets/audio/weapon_draw.wav",
	&"charge_ready": "res://assets/audio/charge_ready.wav",
	&"weapon_throw": "res://assets/audio/weapon_throw.wav",
	&"arrow_deflect": "res://assets/audio/arrow_deflect.wav",
}

@export var pool_size: int = 8

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _cursor: int = 0


func _ready() -> void:
	for key: StringName in SOUND_PATHS.keys():
		var path: String = str(SOUND_PATHS[key])
		if ResourceLoader.exists(path):
			_streams[key] = load(path)

	for _i: int in range(pool_size):
		var asp: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(asp)
		_players.append(asp)


func play(sound_id: StringName, volume_db: float = -4.0, pitch_jitter: float = 0.08) -> void:
	if not _streams.has(sound_id) or _players.is_empty():
		return
	var stream: AudioStream = _streams[sound_id] as AudioStream
	if stream == null:
		return

	var asp: AudioStreamPlayer = _players[_cursor]
	_cursor = (_cursor + 1) % _players.size()
	asp.stream = stream
	asp.volume_db = volume_db
	asp.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	asp.play()
