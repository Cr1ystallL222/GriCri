class_name SkeletonCombatAudio
extends Node3D

const STEP: AudioStream = preload("res://assets/audio/enemies/skeleton/bone_step.wav")
const SWORD_LIFT: AudioStream = preload("res://assets/audio/enemies/skeleton/sword_lift.wav")
const SWORD_SWING: AudioStream = preload("res://assets/audio/enemies/skeleton/sword_swing.wav")
const BOW_DRAW: AudioStream = preload("res://assets/audio/enemies/skeleton/bow_draw.wav")
const BOW_RELEASE: AudioStream = preload("res://assets/audio/enemies/skeleton/bow_release.wav")
const BONE_SCATTER: AudioStream = preload("res://assets/audio/enemies/skeleton/bone_scatter.wav")
const SWORDSMAN_EMERGE: AudioStream = preload("res://assets/audio/enemies/skeleton/swordsman_emerge.wav")
const ARCHER_EMERGE: AudioStream = preload("res://assets/audio/enemies/skeleton/archer_emerge.wav")

var _step_pitch: float = 1.0

@onready var _foot: AudioStreamPlayer3D = $Footstep
@onready var _attack: AudioStreamPlayer3D = $Attack
@onready var _emergence: AudioStreamPlayer3D = $Emergence


func configure(is_archer: bool) -> void:
	_step_pitch = 1.09 if is_archer else 0.95
	_emergence.stream = ARCHER_EMERGE if is_archer else SWORDSMAN_EMERGE


func play_emergence() -> void:
	_emergence.play()


func play_footstep(at: Vector3) -> void:
	_foot.global_position = at
	_foot.pitch_scale = _step_pitch * randf_range(0.94, 1.06)
	_foot.stream = STEP
	_foot.play()


func play_windup(is_archer: bool) -> void:
	_attack.stream = BOW_DRAW if is_archer else SWORD_LIFT
	_attack.volume_db = -10.0
	_attack.play()


func play_release(is_archer: bool) -> void:
	_attack.stream = BOW_RELEASE if is_archer else SWORD_SWING
	_attack.volume_db = -7.0
	_attack.play()


func cancel_attack() -> void:
	if _attack.playing:
		_attack.stop()


func play_scatter(parent: Node3D, at: Vector3) -> void:
	# Leave the sound in the arena so the death tail can finish during rewards.
	var debris_sound: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
	debris_sound.name = "BoneScatterAudio"
	debris_sound.process_mode = Node.PROCESS_MODE_ALWAYS
	debris_sound.stream = BONE_SCATTER
	debris_sound.volume_db = -8.0
	debris_sound.unit_size = 3.2
	debris_sound.max_distance = 23.0
	parent.add_child(debris_sound, true)
	debris_sound.global_position = at
	debris_sound.finished.connect(debris_sound.queue_free)
	debris_sound.play()
