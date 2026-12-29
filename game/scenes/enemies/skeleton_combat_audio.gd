class_name SkeletonCombatAudio
extends Node3D

const TRAILING_BLADE := preload("res://assets/audio/enemies/skeleton/trailing_blade.wav")
const STEP: AudioStream = preload("res://assets/audio/enemies/skeleton/bone_step.wav")
const SWORD_LIFT: AudioStream = preload("res://assets/audio/enemies/skeleton/sword_lift.wav")
const SWORD_SWING: AudioStream = preload("res://assets/audio/enemies/skeleton/sword_swing.wav")
const BOW_DRAW: AudioStream = preload("res://assets/audio/enemies/skeleton/bow_draw.wav")
const BOW_RELEASE: AudioStream = preload("res://assets/audio/enemies/skeleton/bow_release.wav")
const BONE_SCATTER: AudioStream = preload("res://assets/audio/enemies/skeleton/bone_scatter.wav")
const SWORDSMAN_EMERGE: AudioStream = preload("res://assets/audio/enemies/skeleton/swordsman_emerge.wav")
const ARCHER_EMERGE: AudioStream = preload("res://assets/audio/enemies/skeleton/archer_emerge.wav")

const Armor := preload("res://scenes/enemies/skeleton_armor.gd")
const PLATE := preload("res://assets/audio/enemies/skeleton/gear_plate.wav")
const LEATHER := preload("res://assets/audio/enemies/skeleton/gear_leather.wav")
const CHAIN := preload("res://assets/audio/enemies/skeleton/gear_links.wav")
const SCRAPE := preload("res://assets/audio/enemies/skeleton/gear_drag.wav")
const LAND := preload("res://assets/audio/enemies/skeleton/gear_sword.wav")
const JOINT := preload("res://assets/audio/enemies/skeleton/gear_joint.wav")
const CRAWL_BONE := preload("res://assets/audio/enemies/skeleton/crawl_bone.wav")
const CRAWL_ARMOR := preload("res://assets/audio/enemies/skeleton/crawl_armor.wav")
const CRAWL_WINDUP := preload("res://assets/audio/enemies/skeleton/crawl_windup.wav")
const GEAR: Array[AudioStream] = [PLATE, LEATHER, JOINT, CHAIN, PLATE, LEATHER, CHAIN]

var _blade_drag: AudioStreamPlayer3D
var _heavy: bool
var _count: int = 0
var _harness: int
var _armor_sound := AudioStreamPlayer3D.new()
var _crawl_bone := AudioStreamPlayer3D.new()
var _crawl_armor := AudioStreamPlayer3D.new()
var _crawl_armor_level: float


var _step_pitch: float = 1.0

@onready var _foot: AudioStreamPlayer3D = $Footstep
@onready var _attack: AudioStreamPlayer3D = $Attack
@onready var _emergence: AudioStreamPlayer3D = $Emergence


func _ready() -> void:
	_armor_sound.unit_size = 3.2
	_armor_sound.max_distance = 15.0
	_armor_sound.position.y = 1.0
	add_child(_armor_sound)
	_crawl_bone.stream = CRAWL_BONE
	_crawl_bone.position = Vector3(0, 0.10, 0.19)
	_crawl_armor.stream = CRAWL_ARMOR
	_crawl_armor.position = Vector3(0, 0.18, 0.48)
	for layer: AudioStreamPlayer3D in [_crawl_bone, _crawl_armor]:
		layer.unit_size = 2.7
		layer.max_distance = 13.0
		add_child(layer)


func play_gear(clip: AudioStream, volume: float) -> void:
	_armor_sound.stream = clip
	_armor_sound.volume_db = volume
	_armor_sound.pitch_scale = randf_range(0.90, 1.10)
	_armor_sound.play()


static func watch_landing(body: RigidBody3D, metal: bool) -> void:
	body.contact_monitor = true
	body.max_contacts_reported = 1
	var sound := AudioStreamPlayer3D.new()
	body.add_child(sound)
	sound.stream = LAND if metal else LEATHER
	sound.unit_size = 3.5
	sound.max_distance = 18.0
	sound.volume_db = -12.0
	sound.pitch_scale = randf_range(0.79, 1.02)
	body.body_entered.connect(func(_other: Node) -> void:
		body.set_deferred("contact_monitor", false)
		sound.play()
	, CONNECT_ONE_SHOT)


func configure(is_archer: bool) -> void:
	_harness = get_node("../Limbs").get_meta("harness")
	var heavy: bool = _harness in [Armor.Harness.PLATE, Armor.Harness.GUARD, Armor.Harness.CRUSADER]
	_crawl_armor_level = -15.0 if heavy else (-25.0 if _harness == Armor.Harness.PRISONER else -20.0)
	_heavy = get_parent().get("drags_sword")
	_step_pitch = 0.79 if _heavy else (1.09 if is_archer else 0.95)
	_emergence.stream = ARCHER_EMERGE if is_archer else SWORDSMAN_EMERGE


func play_emergence() -> void:
	_emergence.play()


func play_footstep(at: Vector3) -> void:
	_foot.global_position = at
	_foot.pitch_scale = _step_pitch * randf_range(0.94, 1.06)
	_foot.stream = STEP
	_foot.play()
	_count += 1
	if _heavy:
		play_gear(PLATE if _count % 2 == 0 else CHAIN, -13.0)
	elif _count % 2 == 0:
		play_gear(GEAR[_harness], -12.0)
	elif _count % 5 == 0 and _harness == Armor.Harness.GUARD:
		play_gear(CHAIN, -17.0)


func set_blade_drag(active: bool, tip: Vector3) -> void:
	if not active:
		if _blade_drag != null and _blade_drag.playing:
			_blade_drag.stop()
		return
	if _blade_drag == null:
		_blade_drag = AudioStreamPlayer3D.new()
		_blade_drag.stream = TRAILING_BLADE
		_blade_drag.unit_size = 3.8
		_blade_drag.max_distance = 16.0
		_blade_drag.volume_db = -12.0
		add_child(_blade_drag)
	_blade_drag.global_position = tip
	if not _blade_drag.playing:
		_blade_drag.pitch_scale = randf_range(0.91, 1.06)
		_blade_drag.play()


func play_crawl_pull() -> void:
	_crawl_bone.volume_db = -13.0
	_crawl_bone.pitch_scale = randf_range(0.92, 1.08)
	_crawl_bone.play()
	_crawl_armor.volume_db = _crawl_armor_level
	_crawl_armor.pitch_scale = randf_range(0.93, 1.07)
	_crawl_armor.play()


func play_crawl_windup() -> void:
	_attack.position.y = 0.46
	_attack.pitch_scale = 1.0
	_attack.stream = CRAWL_WINDUP
	_attack.volume_db = -8.0
	_attack.play()


func play_sword_prep(thrust: bool) -> void:
	_attack.stream = LEATHER if thrust else CHAIN
	_attack.pitch_scale = 1.23 if thrust else 0.92
	_attack.volume_db = -12.0
	_attack.play()


func play_sword_release(thrust: bool) -> void:
	_attack.stream = SWORD_SWING
	_attack.pitch_scale = 1.52 if thrust else 0.87
	_attack.volume_db = -8.0 if thrust else -6.0
	_attack.play()


func play_windup(is_archer: bool) -> void:
	_attack.stream = BOW_DRAW if is_archer else SWORD_LIFT
	_attack.pitch_scale = 0.78 if _heavy else 1.0
	if _heavy:
		play_gear(LEATHER, -11.0)
	_attack.volume_db = -10.0
	_attack.play()


func play_unarmed_windup() -> void:
	_attack.pitch_scale = 1.0
	_attack.stream = JOINT
	_attack.volume_db = -10.0
	_attack.play()


func play_release(is_archer: bool) -> void:
	_attack.stream = BOW_RELEASE if is_archer else SWORD_SWING
	_attack.pitch_scale = 0.84 if _heavy else 1.0
	_attack.volume_db = -7.0
	_attack.play()


func parried() -> void:
	play_gear(SCRAPE, -10.0)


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
