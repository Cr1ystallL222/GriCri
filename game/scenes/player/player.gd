class_name PlayerController
extends CharacterBody3D

## Контроллер игрока от первого лица (движение, прыжок, dash, стамина,
## покачивание/тряска камеры, хитстоп, приём урона с проверкой парирования и блока).

const AbilityTimingHUDScript := preload("res://scenes/player/ability_timing_hud.gd")

@export_group("Movement")
@export var walk_speed: float = 6.2
@export var acceleration: float = 14.0
@export var air_acceleration: float = 4.5
@export var jump_velocity: float = 5.4
@export var gravity: float = 15.0

@export_group("Dash")
@export var dash_speed: float = 16.5
@export var dash_duration: float = 0.16
@export var dash_cooldown: float = 0.55
@export var dash_stamina_cost: float = 22.0

@export_group("Stamina")
@export var max_stamina: float = 100.0
@export var stamina_regen_rate: float = 26.0
@export var stamina_regen_delay: float = 0.65

@export_group("Camera")
@export var mouse_sensitivity: float = 0.0024
@export var base_fov: float = 82.0
@export var dash_fov_boost: float = 10.0
@export var headbob_frequency: float = 10.5
@export var headbob_amplitude: float = 0.055
@export var strafe_tilt_degrees: float = 2.6

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var combat: CombatController = $Head/Camera3D/CombatController
@onready var kick_controller: KickController = $KickController
@onready var health_component: HealthComponent = $HealthComponent
@onready var hurtbox: HurtboxComponent = $PlayerHurtbox
@onready var gib_spawner: GibSpawner = $GibSpawner
@onready var combat_audio: CombatAudio = $CombatAudio
@onready var psx_overlay: CanvasLayer = $PSXOverlay
@onready var psx_rect: ColorRect = $PSXOverlay/ColorRect
@onready var ability_hud: AbilityTimingHUDScript = get_node_or_null("AbilityTimingHUD") as AbilityTimingHUDScript
@onready var player_body_fp: Node3D = get_node_or_null("PlayerBodyFP") as Node3D

var current_stamina: float = 100.0
var move_speed_multiplier: float = 1.0
var stamina_regen_multiplier: float = 1.0
var _stamina_delay_timer: float = 0.0

var _dash_timer: float = 0.0
var _dash_cooldown_timer: float = 0.0
var _dash_direction: Vector3 = Vector3.ZERO
var _recent_dash_timer: float = 0.0
var _dash_elapsed: float = 99.0
var _dash_strike_consumed: bool = true
var _air_time: float = 0.0
var _jump_slam_consumed: bool = false
var _lunge_timer: float = 0.0
var _lunge_velocity: Vector3 = Vector3.ZERO
var _execution_fov_offset: float = 0.0
var _inspect_fov_offset: float = 0.0
var _leg_left: Node3D = null
var _leg_right: Node3D = null
var _shin_left: Node3D = null
var _shin_right: Node3D = null
var _foot_left: Node3D = null
var _foot_right: Node3D = null
var _leg_left_rest: Vector3 = Vector3.ZERO
var _leg_right_rest: Vector3 = Vector3.ZERO
var _body_stride_phase: float = 0.0
var _body_move_blend: float = 0.0

var _head_rest_y: float = 1.58
var _headbob_time: float = 0.0
var _step_bob_prev: float = 0.0
var _camera_trauma: float = 0.0
var _flash_intensity: float = 0.0
var _hitstop_active: bool = false
var _was_on_floor: bool = true
var cinematic_locked: bool = false


func _ready() -> void:
	_head_rest_y = head.position.y
	current_stamina = max_stamina

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	combat.setup(self, gib_spawner, combat_audio)
	if ability_hud != null:
		ability_hud.setup(combat)
	if kick_controller != null:
		kick_controller.setup(self, gib_spawner, combat_audio)
	hurtbox.owner_actor = self
	hurtbox.hit_received.connect(_on_hurtbox_hit_received)

	health_component.health_changed.connect(_on_health_changed)
	health_component.died.connect(_on_died)

	EventBus.upgrade_selected.connect(_on_upgrade_selected)
	EventBus.curse_applied.connect(_on_curse_applied)
	_apply_existing_run_modifiers()
	PlayerSettings.apply_to_player(self)

	if player_body_fp != null:
		_leg_left = player_body_fp.find_child("KnightLegLeft", true, false) as Node3D
		_leg_right = player_body_fp.find_child("KnightLegRight", true, false) as Node3D
		_shin_left = player_body_fp.find_child("KnightShinLeft", true, false) as Node3D
		_shin_right = player_body_fp.find_child("KnightShinRight", true, false) as Node3D
		_foot_left = player_body_fp.find_child("KnightFootLeft", true, false) as Node3D
		_foot_right = player_body_fp.find_child("KnightFootRight", true, false) as Node3D
		if _leg_left != null:
			_leg_left_rest = _leg_left.position
		if _leg_right != null:
			_leg_right_rest = _leg_right.position

	EventBus.player_health_changed.emit(health_component.current_hp, health_component.max_hp)
	EventBus.player_stamina_changed.emit(current_stamina, max_stamina)


func _unhandled_input(event: InputEvent) -> void:
	if cinematic_locked:
		return
	if event.is_action_pressed("pause"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and mb.button_index == MOUSE_BUTTON_LEFT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		if mb.pressed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				combat.cycle_weapon(-1)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				combat.cycle_weapon(1)
		return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		if combat != null and combat.is_rapier_slowmo():
			# Естественное FPS-управление камерой (чуть точнее 0.65×), а рапира бьёт строго в прицел!
			rotate_y(-motion.relative.x * mouse_sensitivity * 0.65)
			head.rotate_x(-motion.relative.y * mouse_sensitivity * 0.65)
			head.rotation.x = clampf(head.rotation.x, deg_to_rad(-82.0), deg_to_rad(82.0))
			combat.steer_rapier_slowmo(motion.relative)
		elif combat != null and combat.is_inspecting():
			# Во время осмотра (СКМ) камера полностью фиксируется, чтобы нельзя было заглянуть за обрез руки!
			return
		else:
			rotate_y(-motion.relative.x * mouse_sensitivity)
			head.rotate_x(-motion.relative.y * mouse_sensitivity)
			head.rotation.x = clampf(head.rotation.x, deg_to_rad(-82.0), deg_to_rad(82.0))
			combat.add_look_sway(motion.relative)


func _physics_process(delta: float) -> void:
	if health_component.is_dead:
		return
	if cinematic_locked:
		velocity = Vector3.ZERO
		return

	_update_stamina(delta)
	_update_dash_timers(delta)

	var input_vec: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var wish_dir: Vector3 = (transform.basis * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()

	if Input.is_action_just_pressed("dash") and _dash_cooldown_timer <= 0.0 and _dash_timer <= 0.0:
		if consume_stamina(dash_stamina_cost):
			_dash_direction = wish_dir if wish_dir.length_squared() > 0.01 else -transform.basis.z
			_dash_timer = dash_duration
			_dash_cooldown_timer = dash_cooldown
			_recent_dash_timer = dash_duration + 0.28
			_dash_elapsed = 0.0
			_dash_strike_consumed = false
			add_camera_shake(0.12)
			combat_audio.play(&"dash_whoosh", -5.0, 0.08)

	if _dash_timer > 0.0:
		velocity.x = _dash_direction.x * dash_speed
		velocity.z = _dash_direction.z * dash_speed
		velocity.y = 0.0
	elif _lunge_timer > 0.0:
		_lunge_timer = maxf(0.0, _lunge_timer - delta)
		if not is_on_floor():
			velocity.y -= gravity * delta
		velocity.x = _lunge_velocity.x
		velocity.z = _lunge_velocity.z
	else:
		if not is_on_floor():
			velocity.y -= gravity * delta
		elif Input.is_action_just_pressed("jump"):
			velocity.y = jump_velocity

		var accel: float = acceleration if is_on_floor() else air_acceleration
		var speed_mult: float = (0.65 if combat.is_blocking() else 1.0) * move_speed_multiplier
		var target_vel: Vector3 = wish_dir * (walk_speed * speed_mult)
		velocity.x = lerpf(velocity.x, target_vel.x, minf(1.0, accel * delta))
		velocity.z = lerpf(velocity.z, target_vel.z, minf(1.0, accel * delta))

	move_and_slide()
	if is_on_floor():
		if not _was_on_floor:
			combat.add_movement_impulse(Vector3(0.0, -0.11, 0.03), Vector3(-0.14, 0.0, 0.0))
			combat_audio.play(&"land_heavy", -5.5, 0.08)
		_air_time = 0.0
		_jump_slam_consumed = false
	else:
		_air_time += delta
		if _was_on_floor and velocity.y > 1.0:
			combat.add_movement_impulse(Vector3(0.0, -0.05, 0.02), Vector3(0.08, 0.0, 0.0))
	_was_on_floor = is_on_floor()
	combat.set_locomotion_state(Vector2(velocity.x, velocity.z).length(), is_on_floor(), input_vec)
	_update_camera_juice(delta, input_vec)
	_update_first_person_body(delta)


func consume_stamina(amount: float) -> bool:
	if amount <= 0.0:
		return true
	if current_stamina < amount:
		return false
	current_stamina = maxf(0.0, current_stamina - amount)
	_stamina_delay_timer = stamina_regen_delay
	EventBus.player_stamina_changed.emit(current_stamina, max_stamina)
	return true


func restore_stamina(amount: float) -> void:
	if amount <= 0.0:
		return
	current_stamina = minf(max_stamina, current_stamina + amount)
	EventBus.player_stamina_changed.emit(current_stamina, max_stamina)


func heal_from_execution(hp_amount: float, stamina_amount: float) -> void:
	health_component.heal(hp_amount)
	restore_stamina(stamina_amount)


func add_camera_shake(amount: float) -> void:
	_camera_trauma = minf(1.0, _camera_trauma + amount)


func trigger_screen_flash(color: Color, intensity: float) -> void:
	_flash_intensity = maxf(_flash_intensity, intensity)
	var mat: ShaderMaterial = psx_rect.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("flash_color", color)
		mat.set_shader_parameter("flash_intensity", _flash_intensity)


func set_rage_visual(intensity: float) -> void:
	var mat: ShaderMaterial = psx_rect.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("rage_intensity", clampf(intensity, 0.0, 1.0))


func trigger_hitstop(duration: float) -> void:
	if _hitstop_active or duration <= 0.0:
		return
	_hitstop_active = true
	Engine.time_scale = 0.05
	await get_tree().create_timer(duration, true, false, true).timeout
	Engine.time_scale = 1.0
	_hitstop_active = false


func _update_stamina(delta: float) -> void:
	if _stamina_delay_timer > 0.0:
		_stamina_delay_timer -= delta
		return
	if current_stamina < max_stamina:
		current_stamina = minf(max_stamina, current_stamina + stamina_regen_rate * stamina_regen_multiplier * delta)
		EventBus.player_stamina_changed.emit(current_stamina, max_stamina)


func is_dashing() -> bool:
	return _dash_timer > 0.0


func recently_dashed() -> bool:
	return _dash_timer > 0.0 or _recent_dash_timer > 0.0


func consume_recent_dash() -> void:
	_recent_dash_timer = 0.0
	_dash_strike_consumed = true


func is_dash_strike_window_open() -> bool:
	# Окно рывок-выпада открывается на выходе из дэша (0.11..0.38 с), а не при одновременном Shift+ЛКМ!
	return not _dash_strike_consumed and _dash_elapsed >= 0.11 and _dash_elapsed <= 0.38


func is_dash_timing_too_early() -> bool:
	return not _dash_strike_consumed and _dash_elapsed < 0.11


func is_dash_timing_too_late() -> bool:
	return not _dash_strike_consumed and _dash_elapsed > 0.38 and _dash_elapsed <= 0.58


func get_dash_window_progress() -> float:
	if _dash_strike_consumed or _dash_elapsed > 0.38:
		return 0.0
	if _dash_elapsed < 0.11:
		return clampf(_dash_elapsed / 0.11, 0.0, 1.0) * 0.45
	return 1.0 - clampf((_dash_elapsed - 0.11) / 0.27, 0.0, 1.0)


func consume_dash_timing() -> void:
	_dash_strike_consumed = true
	_recent_dash_timer = 0.0


func is_jump_slam_window_open() -> bool:
	# Удар в падении требует дождаться пика прыжка / начала снижения (нельзя просто нажать Space+ЛКМ сразу!)
	return not is_on_floor() and not _jump_slam_consumed and _air_time >= 0.18 and velocity.y <= 1.65


func is_jump_timing_too_early() -> bool:
	return not is_on_floor() and not _jump_slam_consumed and (_air_time < 0.18 or velocity.y > 1.65)


func get_jump_window_progress() -> float:
	if is_on_floor() or _jump_slam_consumed:
		return 0.0
	# 0.0 -> взлёт, 0.55..1.0 -> идеальное окно на пике и падении
	if _air_time < 0.18 or velocity.y > 1.65:
		return clampf(_air_time / 0.22, 0.0, 0.52)
	return clampf(0.58 + clampf((1.65 - velocity.y) / 7.5, 0.0, 0.42), 0.58, 1.0)


func consume_jump_timing() -> void:
	_jump_slam_consumed = true


func apply_lunge_impulse(dir: Vector3, speed: float, duration: float) -> void:
	var flat: Vector3 = Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.001:
		flat = -transform.basis.z
	_lunge_velocity = flat.normalized() * speed
	_lunge_timer = maxf(_lunge_timer, duration)


func set_execution_fov_zoom(offset_deg: float) -> void:
	_execution_fov_offset = offset_deg


func set_inspect_fov_zoom(offset_deg: float) -> void:
	_inspect_fov_offset = offset_deg


func set_cinematic_lock(locked: bool) -> void:
	cinematic_locked = locked
	if locked:
		velocity = Vector3.ZERO
		if combat != null and combat.is_rapier_slowmo():
			combat.cancel_rapier_slowmo(false)
		if combat != null and combat.is_inspecting():
			combat.cancel_inspect()
		if combat != null:
			combat.visible = false
			combat.set_process(false)
			combat.set_physics_process(false)
		if kick_controller != null:
			kick_controller.set_process(false)
		if ability_hud != null:
			ability_hud.visible = false
		if hurtbox != null:
			hurtbox.set_deferred(&"monitorable", false)
	else:
		if combat != null:
			combat.visible = true
			combat.set_process(true)
			combat.set_physics_process(true)
		if kick_controller != null:
			kick_controller.set_process(true)
		if ability_hud != null:
			ability_hud.visible = true
		if hurtbox != null:
			hurtbox.set_deferred(&"monitorable", true)
		if camera != null:
			camera.make_current()


func start_boss_music(fade_time: float = 0.65) -> void:
	if combat_audio != null:
		combat_audio.start_boss_music(fade_time)


func stop_boss_music(fade_time: float = 1.6) -> void:
	if combat_audio != null:
		combat_audio.stop_boss_music(fade_time)


func play_boss_emerge_sfx() -> void:
	if combat_audio != null:
		combat_audio.play(&"boss_emerge", -1.5, 0.0)


func apply_player_settings(settings: Dictionary) -> void:
	if settings.has("mouse_sensitivity"):
		mouse_sensitivity = clampf(float(settings["mouse_sensitivity"]), 0.0005, 0.008)
	if settings.has("fov"):
		base_fov = clampf(float(settings["fov"]), 65.0, 110.0)
	if psx_rect != null:
		var mat: ShaderMaterial = psx_rect.material as ShaderMaterial
		if mat != null and settings.has("psx_pixel_size"):
			mat.set_shader_parameter("pixel_size", clampf(float(settings["psx_pixel_size"]), 1.0, 4.0))
	if psx_overlay != null and settings.has("psx_enabled"):
		psx_overlay.visible = bool(settings["psx_enabled"])
	if combat_audio != null:
		var sfx_db: float = float(settings.get("sfx_volume_db", 0.0))
		var amb_db: float = float(settings.get("ambient_volume_db", -14.5))
		combat_audio.apply_audio_settings(sfx_db, amb_db)


func _update_dash_timers(delta: float) -> void:
	if _dash_timer > 0.0:
		_dash_timer = maxf(0.0, _dash_timer - delta)
	if _dash_cooldown_timer > 0.0:
		_dash_cooldown_timer = maxf(0.0, _dash_cooldown_timer - delta)
	if _recent_dash_timer > 0.0:
		_recent_dash_timer = maxf(0.0, _recent_dash_timer - delta)
	if _dash_elapsed < 10.0:
		_dash_elapsed += delta


func _update_first_person_body(delta: float) -> void:
	if player_body_fp == null:
		return
	var kicking: bool = kick_controller != null and kick_controller.is_kicking()
	if _leg_right != null:
		_leg_right.visible = not kicking

	# Проецируем реальную скорость в локальные оси игрока (вперёд/назад и стрейф),
	# чтобы ноги шагали строго в направлении движения с настоящим сгибанием колен!
	var local_vel: Vector3 = global_basis.inverse() * Vector3(velocity.x, 0.0, velocity.z)
	var horiz: float = Vector2(local_vel.x, local_vel.z).length()
	var dir_sign: float = -1.0 if local_vel.z > 0.45 else 1.0
	var moving_ground: bool = is_on_floor() and horiz > 0.35
	_body_move_blend = lerpf(_body_move_blend, clampf(horiz / walk_speed, 0.0, 1.15) if moving_ground else 0.0, minf(1.0, delta * 9.5))

	if moving_ground:
		# Частота строго синхронизирована с шагами headbob (никакого дёргания!)
		_body_stride_phase += delta * horiz * 1.65 * dir_sign

	var k: float = minf(1.0, delta * 11.0)
	if not is_on_floor():
		# В прыжке: естественная сгруппированная поза ног с поджатыми коленями и носками вниз
		if _leg_left != null:
			_leg_left.rotation.x = lerpf(_leg_left.rotation.x, 0.42, k)
			_leg_left.rotation.z = lerpf(_leg_left.rotation.z, 0.0, k)
			_leg_left.position = _leg_left.position.lerp(_leg_left_rest + Vector3(0.0, 0.04, -0.02), k)
		if _shin_left != null:
			_shin_left.rotation.x = lerpf(_shin_left.rotation.x, -0.64, k)
		if _foot_left != null:
			_foot_left.rotation.x = lerpf(_foot_left.rotation.x, -0.18, k)
		if _leg_right != null:
			_leg_right.rotation.x = lerpf(_leg_right.rotation.x, -0.14, k)
			_leg_right.rotation.z = lerpf(_leg_right.rotation.z, 0.0, k)
			_leg_right.position = _leg_right.position.lerp(_leg_right_rest + Vector3(0.0, 0.02, 0.02), k)
		if _shin_right != null:
			_shin_right.rotation.x = lerpf(_shin_right.rotation.x, -0.44, k)
		if _foot_right != null:
			_foot_right.rotation.x = lerpf(_foot_right.rotation.x, -0.22, k)
		player_body_fp.position.y = lerpf(player_body_fp.position.y, 0.0, k)
		return

	# Анатомически корректный 3-суставной цикл ходьбы (бедро + колено + компенсация голеностопа!),
	# чтобы сабатоны плавно перекатывались с пятки на носок и никогда не «дёргались» при взгляде вниз!
	var p_l: float = _body_stride_phase
	var p_r: float = _body_stride_phase + PI
	var strafe_lean: float = clampf(local_vel.x / walk_speed, -1.0, 1.0) * 0.12
	var b: float = _body_move_blend

	# Левая нога: пронос вперёд (sin > 0 -> бедро вперёд, колено согнуто назад), опора (sin < 0 -> нога прямая)
	var swing_l: float = maxf(0.0, sin(p_l + 0.45))
	var hip_l: float = (sin(p_l) * 0.34 + maxf(0.0, sin(p_l)) * 0.08) * b
	var knee_l: float = -pow(swing_l, 1.35) * 0.68 * b
	# Голеностоп компенсирует угол бедра+колена, чтобы стопа оставалась почти горизонтальной к полу!
	var ankle_l: float = -(hip_l + knee_l) * 0.72 + cos(p_l) * 0.14 * b
	var lift_l: float = pow(swing_l, 1.5) * 0.045 * b

	var swing_r: float = maxf(0.0, sin(p_r + 0.45))
	var hip_r: float = (sin(p_r) * 0.34 + maxf(0.0, sin(p_r)) * 0.08) * b
	var knee_r: float = -pow(swing_r, 1.35) * 0.68 * b
	var ankle_r: float = -(hip_r + knee_r) * 0.72 + cos(p_r) * 0.14 * b
	var lift_r: float = pow(swing_r, 1.5) * 0.045 * b

	if _leg_left != null:
		_leg_left.rotation.x = lerpf(_leg_left.rotation.x, hip_l, k)
		_leg_left.rotation.z = lerpf(_leg_left.rotation.z, -strafe_lean * sin(p_l) * b, k)
		_leg_left.position = _leg_left.position.lerp(_leg_left_rest + Vector3(0.0, lift_l, 0.0), k)
	if _shin_left != null:
		_shin_left.rotation.x = lerpf(_shin_left.rotation.x, knee_l, k)
	if _foot_left != null:
		_foot_left.rotation.x = lerpf(_foot_left.rotation.x, ankle_l, k)

	if _leg_right != null:
		_leg_right.rotation.x = lerpf(_leg_right.rotation.x, hip_r, k)
		_leg_right.rotation.z = lerpf(_leg_right.rotation.z, -strafe_lean * sin(p_r) * b, k)
		_leg_right.position = _leg_right.position.lerp(_leg_right_rest + Vector3(0.0, lift_r, 0.0), k)
	if _shin_right != null:
		_shin_right.rotation.x = lerpf(_shin_right.rotation.x, knee_r, k)
	if _foot_right != null:
		_foot_right.rotation.x = lerpf(_foot_right.rotation.x, ankle_r, k)

	# Естественное мягкое покачивание таза в такт шагу
	var pelvis_bob: float = -absf(cos(_body_stride_phase)) * 0.022 * b
	player_body_fp.position.y = lerpf(player_body_fp.position.y, pelvis_bob, k)


func _update_camera_juice(delta: float, input_vec: Vector2) -> void:
	# Headbob + синхронизированные шаги по камню
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and horiz_speed > 0.5 and _dash_timer <= 0.0:
		_headbob_time += delta * horiz_speed * 1.65
		var bob_sin: float = sin(_headbob_time)
		var bob_y: float = bob_sin * headbob_amplitude
		if _step_bob_prev >= -0.75 and bob_sin < -0.75:
			combat_audio.play_footstep()
		_step_bob_prev = bob_sin
		head.position.y = lerpf(head.position.y, _head_rest_y + bob_y, minf(1.0, delta * 12.0))
	else:
		_step_bob_prev = 0.0
		head.position.y = lerpf(head.position.y, _head_rest_y, minf(1.0, delta * 10.0))

	# Strafe roll tilt + camera trauma shake
	var target_roll: float = deg_to_rad(-input_vec.x * strafe_tilt_degrees)
	var shake_offset: Vector3 = Vector3.ZERO
	var shake_roll: float = 0.0
	if _camera_trauma > 0.0:
		var shake: float = _camera_trauma * _camera_trauma
		shake_offset = Vector3(
			randf_range(-0.08, 0.08) * shake,
			randf_range(-0.08, 0.08) * shake,
			0.0
		)
		shake_roll = randf_range(-0.05, 0.05) * shake
		_camera_trauma = maxf(0.0, _camera_trauma - delta * 2.4)

	camera.position = shake_offset
	camera.rotation.z = lerpf(camera.rotation.z, target_roll + shake_roll, minf(1.0, delta * 12.0))

	# Dynamic FOV on dash, inspect zoom & cinematic execution zoom
	var target_fov: float = base_fov + (dash_fov_boost if _dash_timer > 0.0 else 0.0) + _execution_fov_offset + _inspect_fov_offset
	camera.fov = lerpf(camera.fov, target_fov, minf(1.0, delta * 11.0))

	# Fade PSX flash
	if _flash_intensity > 0.0:
		_flash_intensity = maxf(0.0, _flash_intensity - delta * 2.8)
		var mat: ShaderMaterial = psx_rect.material as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("flash_intensity", _flash_intensity)


func _on_hurtbox_hit_received(damage_data: DamageData, _limb_zone: StringName) -> void:
	if health_component.is_dead or cinematic_locked:
		return

	# 1. Проверка идеального парирования
	if combat.try_parry_incoming(damage_data):
		return

	# Любой пропущенный или заблокированный удар немедленно прерывает слоу-мо рапиры и осмотр оружия!
	if combat.is_rapier_slowmo():
		combat.cancel_rapier_slowmo()
	if combat.is_inspecting():
		combat.cancel_inspect()

	# 2. Проверка обычного блока
	var final_damage: DamageData = damage_data.duplicate() as DamageData
	if combat.is_blocking() and consume_stamina(combat.block_stamina_cost):
		final_damage.amount *= combat.block_damage_multiplier
		add_camera_shake(0.2)
		trigger_screen_flash(Color(0.7, 0.75, 0.85), 0.18)
	else:
		combat.on_player_took_unblocked_hit()
		combat_audio.play(&"player_hurt", -2.5, 0.08)
		add_camera_shake(0.42)
		trigger_screen_flash(Color(0.85, 0.05, 0.05), 0.35)

	health_component.apply_damage(final_damage)


func _on_health_changed(current: float, max_hp: float) -> void:
	EventBus.player_health_changed.emit(current, max_hp)
	var ratio: float = current / maxf(1.0, max_hp)
	var low_hp: float = clampf((0.40 - ratio) / 0.35, 0.0, 1.0)
	var mat: ShaderMaterial = psx_rect.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("low_hp_intensity", low_hp)
	if combat_audio != null:
		combat_audio.set_low_hp_intensity(low_hp)


func _on_died(_last_damage: DamageData) -> void:
	if combat != null and combat.is_rapier_slowmo():
		combat.cancel_rapier_slowmo(false)
	if combat != null and combat.is_inspecting():
		combat.cancel_inspect()
	Engine.time_scale = 1.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	EventBus.player_died.emit()


func _apply_existing_run_modifiers() -> void:
	for upg: Resource in GameManager.active_upgrades:
		_on_upgrade_selected(upg)
	for curse: Resource in GameManager.active_curses:
		_on_curse_applied(curse)


func _on_upgrade_selected(upgrade_data: Resource) -> void:
	if upgrade_data is UpgradeData:
		_apply_modifier_dict((upgrade_data as UpgradeData).stat_modifiers)


func _on_curse_applied(curse_data: Resource) -> void:
	if curse_data is CurseData:
		var c: CurseData = curse_data as CurseData
		_apply_modifier_dict(c.downside_modifiers)
		_apply_modifier_dict(c.upside_modifiers)


func _apply_modifier_dict(mods: Dictionary) -> void:
	if mods.has("player_max_hp_multiplier"):
		var mult: float = float(mods["player_max_hp_multiplier"])
		health_component.max_hp = maxf(20.0, health_component.max_hp * mult)
		health_component.current_hp = minf(health_component.current_hp, health_component.max_hp)
		EventBus.player_health_changed.emit(health_component.current_hp, health_component.max_hp)
	if mods.has("player_max_hp_bonus"):
		var bonus: float = float(mods["player_max_hp_bonus"])
		health_component.max_hp = maxf(20.0, health_component.max_hp + bonus)
		if bonus > 0.0:
			health_component.current_hp = minf(health_component.max_hp, health_component.current_hp + bonus)
		else:
			health_component.current_hp = minf(health_component.current_hp, health_component.max_hp)
		EventBus.player_health_changed.emit(health_component.current_hp, health_component.max_hp)
	if mods.has("player_stamina_multiplier"):
		max_stamina = maxf(30.0, max_stamina * float(mods["player_stamina_multiplier"]))
		current_stamina = minf(current_stamina, max_stamina)
		EventBus.player_stamina_changed.emit(current_stamina, max_stamina)
	if mods.has("player_stamina_regen_multiplier"):
		stamina_regen_multiplier *= float(mods["player_stamina_regen_multiplier"])
	if mods.has("player_move_speed_multiplier"):
		move_speed_multiplier *= float(mods["player_move_speed_multiplier"])
