extends Node3D
## Positional cues for the elite rig. No cue advances an attack or a pose.

const AXE_DRAG := preload("res://assets/audio/enemies/silence/axe_on_stone.wav")
const BELL_CONTACT := preload("res://assets/audio/enemies/silence/muted_bell_contact.wav")
const BELL_TOLL := preload("res://assets/audio/enemies/silence/muted_bell_toll.wav")
const STONE_A := preload("res://assets/audio/footstep_stone_1.wav")
const STONE_B := preload("res://assets/audio/footstep_stone_2.wav")
const HEAVY_STEP := preload("res://assets/audio/land_heavy.wav")
const CLOTH_SLIDE := preload("res://assets/audio/enemies/skeleton/gear_leather.wav")
const SLASH := preload("res://assets/audio/swing_heavy.wav")
const THRUST := preload("res://assets/audio/swing_light.wav")
const SIDE_STEP := preload("res://assets/audio/dash_whoosh.wav")

var _foot: AudioStreamPlayer3D
var _cloth: AudioStreamPlayer3D
var _release: AudioStreamPlayer3D
var _impact: AudioStreamPlayer3D
var _drag: AudioStreamPlayer3D
var _step_index: int = 0


func _ready() -> void:
	_foot = _channel("FootPlant", 16.0)
	_cloth = _channel("Equipment", 14.0)
	_release = _channel("WeaponRelease", 18.0)
	_impact = _channel("WeaponContact", 23.0)
	_drag = _channel("AxeEdge", 16.0)
	var loop := AXE_DRAG.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_begin = 0
	loop.loop_end = roundi(loop.get_length() * loop.mix_rate)
	_drag.stream = loop


func foot_plant(at: Vector3, archetype: int) -> void:
	_step_index += 1
	var stone: AudioStream = STONE_A if _step_index % 2 == 0 else STONE_B
	match archetype:
		0:
			_play(_foot, stone, at, -12.0, randf_range(0.82, 0.91))
			_play(_cloth, SkeletonCombatAudio.CHAIN, at, -17.5, 0.94)
		1:
			_play(_foot, stone, at, -18.0, randf_range(1.05, 1.17))
			_play(_cloth, CLOTH_SLIDE, at, -22.0, 1.29)
		2:
			_play(_foot, HEAVY_STEP, at, -11.5, randf_range(0.72, 0.80))
			_play(_cloth, SkeletonCombatAudio.PLATE, at, -15.0, 0.73)


func weapon_release(at: Vector3, quick: bool) -> void:
	_play(_release, THRUST if quick else SLASH, at, -12.0 if quick else -8.5, 1.28 if quick else 0.86)


func side_step(at: Vector3) -> void:
	_play(_release, SIDE_STEP, at, -15.0, 1.36)


func contact(at: Vector3, archetype: int, toll: bool = false) -> void:
	match archetype:
		0: _play(_impact, SkeletonCombatAudio.LAND, at, -7.0, 0.82)
		1: _play(_impact, SkeletonCombatAudio.SCRAPE, at, -12.0, 1.33)
		2: _play(_impact, BELL_TOLL if toll else BELL_CONTACT, at, -5.0 if toll else -8.0, 1.0)


func axe_drag(contact_on_floor: bool, at: Vector3, speed: float, delta: float) -> void:
	var target_db: float = lerpf(-23.0, -13.5, clampf(speed / 2.4, 0.0, 1.0)) if contact_on_floor else -52.0
	if contact_on_floor:
		_drag.global_position = at
		_drag.pitch_scale = lerpf(0.83, 1.04, clampf(speed / 2.4, 0.0, 1.0))
		if not _drag.playing:
			_drag.volume_db = -38.0
			_drag.play()
	_drag.volume_db = move_toward(_drag.volume_db, target_db, delta * (145.0 if contact_on_floor else 280.0))
	if not contact_on_floor and _drag.playing and _drag.volume_db <= -48.0:
		_drag.stop()


func stop_drag() -> void:
	_drag.stop()


func _channel(label: String, distance: float) -> AudioStreamPlayer3D:
	var channel := AudioStreamPlayer3D.new()
	channel.name = label
	channel.unit_size = 3.0
	channel.max_distance = distance
	add_child(channel)
	channel.top_level = true
	return channel


func _play(channel: AudioStreamPlayer3D, sample: AudioStream, at: Vector3, volume: float, pitch: float) -> void:
	channel.global_position = at
	channel.stream = sample
	channel.pitch_scale = pitch
	channel.volume_db = volume
	channel.play()
