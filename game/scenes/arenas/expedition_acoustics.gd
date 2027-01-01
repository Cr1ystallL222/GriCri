extends Node

const BUS: StringName = &"ExpeditionEffects"

const DRY := Vector4(0.0, 0.18, 0.7, 18000.0)
const GALLERY := Vector4(0.15, 0.40, 0.5, 13500.0)
const CISTERN := Vector4(0.27, 0.68, 0.29, 10300.0)
const FORGE := Vector4(0.10, 0.38, 0.66, 14500.0)
const THRONE := Vector4(0.23, 0.84, 0.34, 15700.0)
const SHOP := Vector4(0.055, 0.26, 0.82, 11000.0)

var _audio: CombatAudio
var _reverb: AudioEffectReverb
var _filter: AudioEffectLowPassFilter
var _profile: Vector4 = DRY


func _ready() -> void:
	AudioServer.add_bus()
	var index: int = AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, BUS)
	AudioServer.set_bus_send(index, &"Master")
	_filter = AudioEffectLowPassFilter.new()
	_filter.cutoff_hz = DRY.w
	_reverb = AudioEffectReverb.new()
	_reverb.wet = DRY.x
	_reverb.room_size = DRY.y
	_reverb.damping = DRY.z
	_reverb.dry = 1.0
	AudioServer.add_bus_effect(index, _filter)
	AudioServer.add_bus_effect(index, _reverb)


func setup(audio: CombatAudio) -> void:
	_audio = audio
	_audio.environment_fx_bus = BUS


func update_location(theme: int, inside: bool, timber: bool, damp_floor: bool) -> void:
	_profile = DRY
	if not inside or theme in [2, 7]:
		_profile = GALLERY
	elif theme == 3:
		_profile = CISTERN
	elif theme == 4:
		_profile = FORGE
	elif theme == 6:
		_profile = THRONE
	elif theme == 8:
		_profile = SHOP
	# Keep the boot sounds tied to the surface underneath the player.
	_audio.footstep_pitch = 0.79 if timber else (1.13 if damp_floor else 1.0)
	_audio.footstep_gain_db = -2.0 if timber else (1.4 if damp_floor else 0.0)


func _process(delta: float) -> void:
	var weight: float = 1.0 - exp(-4.0 * delta)
	_reverb.wet = lerpf(_reverb.wet, _profile.x, weight)
	_reverb.room_size = lerpf(_reverb.room_size, _profile.y, weight)
	_reverb.damping = lerpf(_reverb.damping, _profile.z, weight)
	_filter.cutoff_hz = lerpf(_filter.cutoff_hz, _profile.w, weight)


func _exit_tree() -> void:
	var index: int = AudioServer.get_bus_index(BUS)
	if index != -1:
		AudioServer.remove_bus(index)
