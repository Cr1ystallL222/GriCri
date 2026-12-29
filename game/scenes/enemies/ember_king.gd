class_name EmberKing
extends BaseEnemy

## The king uses the heavy melee state machine. His second phase replaces
## every second overhead strike with an ember burst around the mace.
const Pose := preload("res://scenes/enemies/ember_king_pose.gd")
const Meter := preload("res://scenes/ui/ember_king_meter.tscn")
const RISE_TIME: float = 4.15
const BURST_RADIUS: float = 2.45
const BURST_WINDUP: float = 1.72

var _burst: bool = false
var _strikes: int = 0
var _burst_shape := CylinderShape3D.new()
var _ring: MeshInstance3D
var _wave: MeshInstance3D
var _wave_material := StandardMaterial3D.new()
var _ring_material := StandardMaterial3D.new()
var _meter: CanvasLayer

@onready var _king: Pose = $Limbs
@onready var _hit_shape: CollisionShape3D = $Hitbox/CollisionShape3D


func _ready() -> void:
	super._ready()
	_burst_shape.radius = BURST_RADIUS
	_burst_shape.height = 0.86
	for part: Node in _limbs.get_children():
		(part as HurtboxComponent).dismemberable = false
	_build_ring()
	_meter = Meter.instantiate() as CanvasLayer
	add_child(_meter)
	_health.health_changed.connect(_refresh_meter)
	_meter.hide()
	EventBus.player_died.connect(_meter.hide)
	_refresh_meter(_health.current_hp, _health.max_hp)


func _start_emergence() -> void:
	state = State.EMERGING
	_elapsed = 0.0
	for part: Node in _limbs.get_children():
		(part as HurtboxComponent).monitorable = false
	if is_instance_valid(target):
		_face(target.global_position - global_position)
	_king.rise(0.0)


func _advance_emergence() -> void:
	var progress: float = minf(_elapsed / RISE_TIME, 1.0)
	_king.rise(progress)
	if not _emergence_cued and progress >= 0.19:
		_emergence_cued = true
		_sounds.play_emergence()
	if progress < 1.0:
		return
	for part: Node in _limbs.get_children():
		(part as HurtboxComponent).set_deferred(&"monitorable", true)
	_meter.visible = is_instance_valid(target)
	_change_state(State.CHASE if is_instance_valid(target) else State.IDLE)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if state in [State.WINDUP, State.ATTACK] and _burst:
		var landed: bool = state == State.ATTACK and _elapsed >= _contact_time()
		var fade: float = 1.0 - smoothstep(0.0, 0.32, _elapsed - _contact_time()) if landed else 1.0
		var charge: float = smoothstep(0.0, BURST_WINDUP, _elapsed) if state == State.WINDUP else 1.0
		_ring.visible = fade > 0.0
		_ring_material.albedo_color.a = (0.32 + charge * 0.45) * fade
		_ring_material.emission_energy_multiplier = 0.5 + charge + (1.9 * fade if landed else 0.0)
		var wave_progress: float = smoothstep(0.0, 0.23, _elapsed - _contact_time()) if landed else 0.0
		_wave.visible = landed and _hitbox.monitoring and fade > 0.0
		_wave.scale = Vector3(1, 0.56, 1) * lerpf(0.16, 1.0, wave_progress)
		_wave_material.albedo_color.a = 0.86 * fade
		_king.appearance.set_heat(charge * fade)
	else:
		_ring.hide()
		_wave.hide()
		_king.appearance.set_heat(0.35 if _in_second_phase() else 0.0)


func _change_state(next_state: State) -> void:
	if next_state == State.WINDUP:
		_strikes += 1
		_burst = _in_second_phase() and _strikes % 2 == 0
	elif next_state != State.ATTACK:
		_burst = false
	super._change_state(next_state)
	if next_state == State.WINDUP:
		var shape: Shape3D = _burst_shape if _burst else _attack_shape
		_hit_shape.set_deferred(&"shape", shape)
		if _burst:
			_hitbox.position = Vector3.UP * 0.44


func _in_second_phase() -> bool:
	return _health.current_hp <= data.max_hp * health_multiplier * 0.5


func _windup_time() -> float:
	return BURST_WINDUP if _burst else super._windup_time()


func is_parryable() -> bool:
	if _burst:
		return state == State.WINDUP and _elapsed >= BURST_WINDUP - 0.35
	return super.is_parryable()


func _update_attack_pose() -> void:
	if _burst and state == State.WINDUP:
		_king.brace_sword(clampf(_elapsed / (BURST_WINDUP - 0.35), 0.0, 1.0))
		if not _windup_cued:
			_windup_cued = true
			_sounds.play_windup(false)
		return
	super._update_attack_pose()


func _on_died(damage: DamageData) -> void:
	super._on_died(damage)
	_ring.hide()
	_wave.hide()
	_meter.hide()


func _refresh_meter(current: float, maximum: float) -> void:
	var health: ProgressBar = _meter.get_node("Margin/VBox/Health")
	health.max_value = maximum
	health.value = current


func _build_ring() -> void:
	var geometry := TorusMesh.new()
	geometry.inner_radius = BURST_RADIUS - 0.055
	geometry.outer_radius = BURST_RADIUS
	geometry.rings = 64
	geometry.ring_segments = 8
	_ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_material.albedo_color = Color(1.0, 0.29, 0.065, 0.4)
	_ring_material.emission_enabled = true
	_ring_material.emission = Color(1.0, 0.26, 0.036)
	_ring = MeshInstance3D.new()
	_ring.mesh = geometry
	_ring.material_override = _ring_material
	_ring.position.y = 0.038
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	_ring.hide()

	var pulse := TorusMesh.new()
	pulse.inner_radius = BURST_RADIUS - 0.22
	pulse.outer_radius = BURST_RADIUS
	pulse.rings = 64
	pulse.ring_segments = 8
	_wave_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wave_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wave_material.albedo_color = Color(1.0, 0.47, 0.12, 0.86)
	_wave_material.emission_enabled = true
	_wave_material.emission = Color(1.0, 0.28, 0.015)
	_wave_material.emission_energy_multiplier = 1.75
	_wave = MeshInstance3D.new()
	_wave.mesh = pulse
	_wave.material_override = _wave_material
	_wave.position.y = 0.095
	_wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wave)
	_wave.hide()
