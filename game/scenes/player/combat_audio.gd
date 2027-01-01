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
	&"boss_emerge": "res://assets/audio/boss_cinematic_emerge.wav",
}

const AMBIENT_PATH: String = "res://assets/audio/crypt_ambient.wav"
const COMBAT_MUSIC_PATH: String = "res://assets/audio/music_combat.ogg"
const BOSS_MUSIC_PATH: String = "res://assets/audio/music_boss_ember_king.ogg"

enum MusicTrack { NONE, COMBAT, BOSS }

@export var pool_size: int = 10

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _cursor: int = 0
var _step_toggle: bool = false
var _ambient_player: AudioStreamPlayer
var _combat_music_player: AudioStreamPlayer
var _boss_music_player: AudioStreamPlayer
var _music_tween: Tween = null
var _active_music: MusicTrack = MusicTrack.NONE
var _boss_music_locked: bool = false
var _heartbeat_player: AudioStreamPlayer
var _heartbeat_timer: float = 0.0
var _low_hp_level: float = 0.0
var environment_fx_bus: StringName = &"Master"
var footstep_pitch: float = 1.0
var footstep_gain_db: float = 0.0
var sfx_volume_offset_db: float = 0.0
var ambient_volume_db: float = -14.5
var music_volume_offset_db: float = 0.0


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

	# Динамическая музыка боя и тема босса (44.1 kHz stereo OGG с бесшовным циклом)
	_combat_music_player = _create_music_player(COMBAT_MUSIC_PATH)
	_boss_music_player = _create_music_player(BOSS_MUSIC_PATH)

	EventBus.wave_started.connect(_on_wave_started)
	EventBus.wave_cleared.connect(_on_wave_cleared)
	EventBus.player_died.connect(_on_player_died)


func _create_music_player(path: String) -> AudioStreamPlayer:
	var asp: AudioStreamPlayer = AudioStreamPlayer.new()
	asp.process_mode = Node.PROCESS_MODE_ALWAYS
	asp.volume_db = -42.0
	if ResourceLoader.exists(path):
		var stream: AudioStream = load(path) as AudioStream
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		asp.stream = stream
	asp.finished.connect(func() -> void:
		if is_instance_valid(asp) and asp.stream != null and is_inside_tree():
			if (asp == _combat_music_player and _active_music == MusicTrack.COMBAT) or (asp == _boss_music_player and _active_music == MusicTrack.BOSS):
				asp.play()
	)
	add_child(asp)
	return asp


func _on_wave_started(_wave_index: int, _total_enemies: int) -> void:
	if _boss_music_locked:
		return
	set_music_track(MusicTrack.COMBAT, 0.9)


func _on_wave_cleared(_wave_index: int) -> void:
	if _boss_music_locked:
		return
	set_music_track(MusicTrack.NONE, 1.3)


func _on_player_died() -> void:
	_boss_music_locked = false
	set_music_track(MusicTrack.NONE, 1.1)


func start_boss_music(fade_time: float = 0.65) -> void:
	_boss_music_locked = true
	set_music_track(MusicTrack.BOSS, fade_time)


func stop_boss_music(fade_time: float = 1.6) -> void:
	_boss_music_locked = false
	set_music_track(MusicTrack.NONE, fade_time)


func set_music_track(track: MusicTrack, fade_time: float = 0.9) -> void:
	if _active_music == track and track != MusicTrack.BOSS:
		return
	_active_music = track
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	_music_tween = create_tween()
	_music_tween.set_parallel(true)

	var combat_target: float = (-11.5 + music_volume_offset_db) if track == MusicTrack.COMBAT else -44.0
	var boss_target: float = (-8.5 + music_volume_offset_db) if track == MusicTrack.BOSS else -44.0
	var amb_target: float = ambient_volume_db - (7.5 if track != MusicTrack.NONE else 0.0)

	if is_instance_valid(_combat_music_player) and _combat_music_player.stream != null:
		if track == MusicTrack.COMBAT and not _combat_music_player.playing:
			_combat_music_player.volume_db = -42.0
			_combat_music_player.play()
		_music_tween.tween_property(_combat_music_player, "volume_db", combat_target, fade_time)

	if is_instance_valid(_boss_music_player) and _boss_music_player.stream != null:
		if track == MusicTrack.BOSS and not _boss_music_player.playing:
			_boss_music_player.volume_db = -38.0
			_boss_music_player.play()
		_music_tween.tween_property(_boss_music_player, "volume_db", boss_target, fade_time)

	if is_instance_valid(_ambient_player):
		_music_tween.tween_property(_ambient_player, "volume_db", amb_target, fade_time)

	_music_tween.chain().tween_callback(func() -> void:
		if _active_music != MusicTrack.COMBAT and is_instance_valid(_combat_music_player) and _combat_music_player.playing:
			_combat_music_player.stop()
		if _active_music != MusicTrack.BOSS and is_instance_valid(_boss_music_player) and _boss_music_player.playing:
			_boss_music_player.stop()
	)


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
	music_volume_offset_db = clampf(ambient_db + 14.5, -24.0, 6.0)
	if is_instance_valid(_ambient_player):
		_ambient_player.volume_db = ambient_volume_db - (7.5 if _active_music != MusicTrack.NONE else 0.0)
	if _active_music == MusicTrack.COMBAT and is_instance_valid(_combat_music_player):
		_combat_music_player.volume_db = -11.5 + music_volume_offset_db
	elif _active_music == MusicTrack.BOSS and is_instance_valid(_boss_music_player):
		_boss_music_player.volume_db = -8.5 + music_volume_offset_db


func play_footstep() -> void:
	_step_toggle = not _step_toggle
	play(&"footstep_1" if _step_toggle else &"footstep_2", -9.5 + footstep_gain_db, 0.09, footstep_pitch)


func play(sound_id: StringName, volume_db: float = -4.0, pitch_jitter: float = 0.08, base_pitch: float = 1.0) -> void:
	if not _streams.has(sound_id) or _players.is_empty():
		return
	var stream: AudioStream = _streams[sound_id] as AudioStream
	if stream == null:
		return

	var asp: AudioStreamPlayer = _players[_cursor]
	_cursor = (_cursor + 1) % _players.size()
	asp.stop()
	asp.bus = environment_fx_bus
	asp.stream = stream
	asp.volume_db = volume_db + sfx_volume_offset_db
	asp.pitch_scale = base_pitch * randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	asp.play()


func _on_ambient_finished() -> void:
	if is_instance_valid(_ambient_player) and is_inside_tree():
		_ambient_player.play()


func _exit_tree() -> void:
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	if is_instance_valid(_ambient_player):
		_ambient_player.stop()
	if is_instance_valid(_combat_music_player):
		_combat_music_player.stop()
	if is_instance_valid(_boss_music_player):
		_boss_music_player.stop()
	if is_instance_valid(_heartbeat_player):
		_heartbeat_player.stop()
	for asp: AudioStreamPlayer in _players:
		if is_instance_valid(asp):
			asp.stop()
	_streams.clear()
