class_name PlayerBodyAnimator
extends Node

## Полноценный процедурный контроллер анимации всего тела рыцаря (1-е лицо, тени и 3-е лицо):
## - 3-суставные ноги (бедро -> колено -> голеностоп) с направлением ходьбы, стрейфа и бега назад
## - Дыхание, скручивание корпуса в ударах, стойка блока, присед при приземлении и выпад в дэше
## - Живой пинок (F) прямо реальной правой ногой тела с откидыванием корпуса и опорой на левую ногу
## - Вторичная физика набедренных щитков (тассетов), табарда и 2-сегментного плаща
## - Управление видимостью шлема и 3P-рук (SHADOWS_ONLY от 1-го лица -> полная тень рыцаря без перекрытия камеры!)

var _body_root: Node3D
var _pelvis: Node3D
var _torso: Node3D
var _tabard_front: Node3D
var _tabard_back: Node3D
var _tasset_l: Node3D
var _tasset_r: Node3D
var _pauldron_l: Node3D
var _pauldron_r: Node3D
var _cloak_up: Node3D
var _cloak_lo: Node3D
var _head_grp: Node3D
var _arms_grp: Node3D
var _arm_l: Node3D
var _fore_l: Node3D
var _arm_r: Node3D
var _fore_r: Node3D
var _weapon_anchor_3p: Node3D

var _leg_l: Node3D
var _shin_l: Node3D
var _foot_l: Node3D
var _leg_r: Node3D
var _shin_r: Node3D
var _foot_r: Node3D

var _pelvis_rest: Vector3 = Vector3.ZERO
var _leg_l_rest: Vector3 = Vector3.ZERO
var _leg_r_rest: Vector3 = Vector3.ZERO
var _tasset_l_rest_rot: Vector3 = Vector3.ZERO
var _tasset_r_rest_rot: Vector3 = Vector3.ZERO
var _pauldron_l_rest_rot: Vector3 = Vector3.ZERO
var _pauldron_r_rest_rot: Vector3 = Vector3.ZERO

var _stride_phase: float = 0.0
var _move_blend: float = 0.0
var _idle_time: float = 0.0
var _land_compress: float = 0.0
var _land_vel: float = 0.0
var _cloak_angle: float = 0.08
var _cloak_vel: float = 0.0
var _cloak_lo_angle: float = 0.06
var _tabard_angle: float = 0.0
var _tabard_vel: float = 0.0
var _combat_twist: float = 0.0
var _combat_swing_blend: float = 0.0
var _combat_swing_sign: float = 1.0
var _third_person_mode: bool = false
var _weapon_3p_instance: Node3D = null


func bind(body_root: Node3D) -> void:
	_body_root = body_root
	if _body_root == null:
		return

	_pelvis = _find(&"Pelvis")
	_torso = _find(&"KnightTorso")
	_tabard_front = _find(&"TabardFront")
	_tabard_back = _find(&"TabardBack")
	_tasset_l = _find(&"TassetLeft")
	_tasset_r = _find(&"TassetRight")
	_pauldron_l = _find(&"PauldronLeft")
	_pauldron_r = _find(&"PauldronRight")
	_cloak_up = _find(&"CloakUpper")
	_cloak_lo = _find(&"CloakLower")
	_head_grp = _find(&"FP_HideHead")
	_arms_grp = _find(&"FP_HideArms")
	_arm_l = _find(&"ArmLeft")
	_fore_l = _find(&"ForearmLeft")
	_arm_r = _find(&"ArmRight")
	_fore_r = _find(&"ForearmRight")
	_weapon_anchor_3p = _find(&"WeaponAnchor3P")

	_leg_l = _find(&"KnightLegLeft")
	_shin_l = _find(&"KnightShinLeft")
	_foot_l = _find(&"KnightFootLeft")
	_leg_r = _find(&"KnightLegRight")
	_shin_r = _find(&"KnightShinRight")
	_foot_r = _find(&"KnightFootRight")

	if _pelvis != null:
		_pelvis_rest = _pelvis.position
	if _leg_l != null:
		_leg_l_rest = _leg_l.position
	if _leg_r != null:
		_leg_r_rest = _leg_r.position
	if _tasset_l != null:
		_tasset_l_rest_rot = _tasset_l.rotation
	if _tasset_r != null:
		_tasset_r_rest_rot = _tasset_r.rotation
	if _pauldron_l != null:
		_pauldron_l_rest_rot = _pauldron_l.rotation
	if _pauldron_r != null:
		_pauldron_r_rest_rot = _pauldron_r.rotation
	if _cloak_up != null:
		# Лёгкий вынос плаща назад, чтобы спинка кирасы никогда не пробивала ткань при наклонах
		_cloak_up.position.z += 0.036

	set_third_person_mode(false)


func _find(node_name: StringName) -> Node3D:
	if _body_root == null:
		return null
	return _body_root.find_child(String(node_name), true, false) as Node3D


func set_third_person_mode(enabled: bool) -> void:
	_third_person_mode = enabled
	var mode: GeometryInstance3D.ShadowCastingSetting = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enabled
		else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	)
	_apply_shadow_mode(_head_grp, mode)
	_apply_shadow_mode(_arms_grp, mode)
	if is_instance_valid(_weapon_3p_instance):
		_apply_shadow_mode(_weapon_3p_instance, mode)


func set_third_person_weapon(weapon_scene: PackedScene) -> void:
	if is_instance_valid(_weapon_3p_instance):
		_weapon_3p_instance.queue_free()
		_weapon_3p_instance = null
	if _weapon_anchor_3p == null or weapon_scene == null:
		return
	var inst: Node3D = weapon_scene.instantiate() as Node3D
	if inst == null:
		return
	inst.rotation_degrees = Vector3(72.0, 0.0, -8.0)
	inst.scale = Vector3.ONE * 1.15
	_weapon_anchor_3p.add_child(inst)
	_weapon_3p_instance = inst
	var mode: GeometryInstance3D.ShadowCastingSetting = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _third_person_mode
		else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	)
	_apply_shadow_mode(_weapon_3p_instance, mode)


func _apply_shadow_mode(node: Node, mode: GeometryInstance3D.ShadowCastingSetting) -> void:
	if node == null:
		return
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = mode
	for ch: Node in node.get_children():
		_apply_shadow_mode(ch, mode)


func trigger_landing(impact_speed: float) -> void:
	var strength: float = clampf(impact_speed / 9.0, 0.25, 1.0)
	_land_vel = maxf(_land_vel, strength * 5.8)
	_cloak_vel += strength * 3.5
	_tabard_vel += strength * 2.8


func trigger_combat_swing(swing_sign: float, heavy: bool = false) -> void:
	_combat_swing_sign = swing_sign
	_combat_swing_blend = 1.0
	_combat_twist = swing_sign * (0.36 if heavy else 0.22)
	_cloak_vel += (2.4 if heavy else 1.2)


func update(delta: float, params: Dictionary) -> void:
	if _body_root == null or _pelvis == null:
		return

	_idle_time += delta
	var local_vel: Vector3 = params.get("local_vel", Vector3.ZERO) as Vector3
	var walk_speed: float = maxf(1.0, float(params.get("walk_speed", 7.2)))
	var grounded: bool = bool(params.get("grounded", true))
	var is_dashing: bool = bool(params.get("is_dashing", false))
	var is_blocking: bool = bool(params.get("is_blocking", false))
	var is_inspecting: bool = bool(params.get("is_inspecting", false))
	var is_kicking: bool = bool(params.get("is_kicking", false))
	var kick_progress: float = float(params.get("kick_progress", 0.0))
	var head_pitch: float = float(params.get("head_pitch", 0.0))
	var is_swinging: bool = bool(params.get("is_swinging", false))

	var horiz_speed: float = Vector2(local_vel.x, local_vel.z).length()
	var speed_ratio: float = clampf(horiz_speed / walk_speed, 0.0, 1.35)
	var fwd_ratio: float = clampf(-local_vel.z / walk_speed, -1.0, 1.2)
	var strafe_ratio: float = clampf(local_vel.x / walk_speed, -1.0, 1.0)
	var k: float = 1.0 - exp(-15.0 * delta)
	var k_fast: float = 1.0 - exp(-24.0 * delta)

	# 1. Пружина сжатия при приземлении
	var spring_acc: float = -48.0 * _land_compress - 11.5 * _land_vel
	_land_vel += spring_acc * delta
	_land_compress = clampf(_land_compress + _land_vel * delta, -0.02, 0.16)

	# Затухание боевого скручивания корпуса
	_combat_twist = lerpf(_combat_twist, 0.0, 1.0 - exp(-9.5 * delta))
	_combat_swing_blend = lerpf(_combat_swing_blend, 1.0 if is_swinging else 0.0, 1.0 - exp(-14.0 * delta))

	# 2. Фаза шага (реверс при ходьбе задом)
	var dir_sign: float = -1.0 if local_vel.z > 0.35 else 1.0
	if grounded and horiz_speed > 0.35 and not is_dashing:
		_stride_phase += delta * horiz_speed * 1.48 * dir_sign
		_move_blend = lerpf(_move_blend, clampf(speed_ratio, 0.0, 1.0), 1.0 - exp(-12.0 * delta))
	else:
		_move_blend = lerpf(_move_blend, 0.0, 1.0 - exp(-10.0 * delta))

	var b: float = _move_blend
	var breath: float = sin(_idle_time * 2.15)
	var idle_weight: float = 1.0 - b

	# 3. Расчёт углов ног (левая и правая)
	var hip_l_x: float = 0.0
	var hip_l_z: float = 0.0
	var knee_l_x: float = 0.0
	var ankle_l_x: float = 0.0
	var lift_l_y: float = 0.0

	var hip_r_x: float = 0.0
	var hip_r_z: float = 0.0
	var knee_r_x: float = 0.0
	var ankle_r_x: float = 0.0
	var lift_r_y: float = 0.0

	var pelvis_y: float = -_land_compress * 0.85
	var pelvis_x: float = 0.0
	var pelvis_yaw: float = 0.0
	var torso_pitch: float = -_land_compress * 0.95 + breath * 0.016 * idle_weight
	var torso_yaw: float = _combat_twist
	var torso_roll: float = -strafe_ratio * 0.075

	if is_dashing:
		# Агрессивный низкий рывок-выпад
		pelvis_y -= 0.11
		torso_pitch -= 0.24
		hip_l_x = 0.52
		knee_l_x = -0.82
		ankle_l_x = 0.28
		hip_r_x = -0.58
		knee_r_x = -0.45
		ankle_r_x = -0.25
	elif not grounded:
		# Атлетичная поза в прыжке / падении
		var vy: float = local_vel.y
		var tuck: float = clampf(vy / 5.0, -0.5, 1.0)
		pelvis_y += 0.03
		torso_pitch -= 0.08
		hip_l_x = lerpf(0.24, 0.54, maxf(0.0, tuck))
		knee_l_x = lerpf(-0.44, -0.92, maxf(0.0, tuck))
		ankle_l_x = -0.18
		hip_r_x = lerpf(-0.14, -0.26, maxf(0.0, tuck))
		knee_r_x = lerpf(-0.32, -0.52, maxf(0.0, tuck))
		ankle_r_x = -0.24
	else:
		# На земле: естественная атлетическая стойка + плавный 3-суставной цикл ходьбы!
		var p_l: float = _stride_phase
		var p_r: float = _stride_phase + PI

		# Атлетическая базовая стойка в покое (колени чуть мягкие, левая нога слегка вперёд, вес собран)
		var stand_hip_l: float = 0.08 + (0.14 if is_blocking else 0.0)
		var stand_knee_l: float = -0.14 - (0.16 if is_blocking else 0.0)
		var stand_hip_r: float = -0.06 - (0.10 if is_blocking else 0.0)
		var stand_knee_r: float = -0.12 - (0.14 if is_blocking else 0.0)

		# Левая нога в шаге
		var swing_l: float = maxf(0.0, sin(p_l + 0.42))
		var walk_hip_l: float = sin(p_l) * 0.42 + maxf(0.0, sin(p_l)) * 0.10
		var walk_knee_l: float = -pow(swing_l, 1.25) * 0.86 - maxf(0.0, -cos(p_l)) * 0.12
		var walk_ankle_l: float = -(walk_hip_l + walk_knee_l) * 0.78 + cos(p_l) * 0.18
		var walk_lift_l: float = pow(swing_l, 1.4) * 0.055

		# Правая нога в шаге
		var swing_r: float = maxf(0.0, sin(p_r + 0.42))
		var walk_hip_r: float = sin(p_r) * 0.42 + maxf(0.0, sin(p_r)) * 0.10
		var walk_knee_r: float = -pow(swing_r, 1.25) * 0.86 - maxf(0.0, -cos(p_r)) * 0.12
		var walk_ankle_r: float = -(walk_hip_r + walk_knee_r) * 0.78 + cos(p_r) * 0.18
		var walk_lift_r: float = pow(swing_r, 1.4) * 0.055

		var land_knee: float = -_land_compress * 3.1
		var land_hip: float = _land_compress * 1.65

		hip_l_x = lerpf(stand_hip_l, walk_hip_l, b) + land_hip
		knee_l_x = lerpf(stand_knee_l, walk_knee_l, b) + land_knee
		ankle_l_x = lerpf(-(stand_hip_l + stand_knee_l), walk_ankle_l, b) - (land_hip + land_knee) * 0.82
		hip_l_z = -strafe_ratio * 0.16 * sin(p_l) * b
		lift_l_y = walk_lift_l * b

		hip_r_x = lerpf(stand_hip_r, walk_hip_r, b) + land_hip
		knee_r_x = lerpf(stand_knee_r, walk_knee_r, b) + land_knee
		ankle_r_x = lerpf(-(stand_hip_r + stand_knee_r), walk_ankle_r, b) - (land_hip + land_knee) * 0.82
		hip_r_z = -strafe_ratio * 0.16 * sin(p_r) * b
		lift_r_y = walk_lift_r * b

		# Покачивание таза и контр-скручивание грудной клетки при ходьбе
		pelvis_y += -absf(cos(_stride_phase)) * 0.028 * b - (0.045 if is_blocking else 0.0)
		pelvis_x = sin(_stride_phase) * 0.022 * b
		pelvis_yaw = cos(_stride_phase) * 0.075 * b
		torso_yaw += -cos(_stride_phase) * 0.085 * b + (0.18 if is_blocking else 0.0)
		torso_pitch += -fwd_ratio * 0.095 - (0.08 if is_blocking else 0.0)

	# 4. ПОЛНОЦЕННЫЙ ПИНОК (F) — реальная правая нога рыцаря + противовес корпуса + опора на левую!
	var kick_fwd_z: float = 0.0
	if is_kicking:
		var kp: float = clampf(kick_progress, 0.0, 1.0)
		if kp < 0.20:
			# Быстрый взмах колена к груди (подготовка мощного прямого пинка!)
			var t: float = smoothstep(0.0, 0.20, kp)
			hip_r_x = lerpf(hip_r_x, 1.24, t)
			knee_r_x = lerpf(knee_r_x, -1.58, t)
			ankle_r_x = lerpf(ankle_r_x, -0.25, t)
			lift_r_y = 0.09 * t
			kick_fwd_z = -0.06 * t
			torso_pitch += 0.12 * t
			torso_yaw += 0.22 * t
		elif kp < 0.56:
			# Взрывное выпрямление ноги вперёд подошвой сабатона (чётко видно внизу по центру кадра!)
			var raw: float = (kp - 0.20) / 0.36
			var snap: float = 1.0 - pow(2.0, -10.0 * raw)
			hip_r_x = lerpf(1.24, 1.72, snap)
			knee_r_x = lerpf(-1.58, -0.04, snap)
			ankle_r_x = lerpf(-0.25, 0.32, snap)
			hip_r_z = -0.10 * snap
			lift_r_y = lerpf(0.09, 0.15, snap)
			kick_fwd_z = lerpf(-0.06, -0.15, snap)
			torso_pitch += lerpf(0.12, 0.20, snap)
			torso_yaw += lerpf(0.22, -0.18, snap)
			pelvis_y -= 0.04 * snap
			# Опорная левая нога крепко вжимается в камень
			hip_l_x = -0.14
			knee_l_x = -0.26
			ankle_l_x = 0.38
		else:
			# Весомое возвращение сабатона обратно на пол
			var ret: float = smoothstep(0.56, 1.0, kp)
			hip_r_x = lerpf(1.72, 0.0, ret)
			knee_r_x = lerpf(-0.04, -0.14, ret)
			ankle_r_x = lerpf(0.32, 0.12, ret)
			lift_r_y = lerpf(0.15, 0.0, ret)
			kick_fwd_z = lerpf(-0.15, 0.0, ret)
			torso_pitch += lerpf(0.20, 0.0, ret)
			torso_yaw += lerpf(-0.18, 0.0, ret)

	# 5. Применение поз к тазу, корпусу и ногам
	# В 1-м лице при взгляде вниз (head_pitch < -0.45) плавно сдвигаем таз чуть назад,
	# чтобы игрок видел и кирасу с поясом, и оба сабатона на полу без перекрытия!
	# В 3-м лице центрируем тело строго по коллайдеру (Z = 0.0).
	var leg_k: float = k_fast if is_kicking else k
	var lookdown_shift_z: float = 0.0
	if _third_person_mode:
		lookdown_shift_z = -_pelvis_rest.z
	else:
		lookdown_shift_z = smoothstep(-0.45, -1.20, head_pitch) * 0.085
	_pelvis.position = _pelvis.position.lerp(_pelvis_rest + Vector3(pelvis_x, pelvis_y, lookdown_shift_z), leg_k)
	_pelvis.rotation.y = lerpf(_pelvis.rotation.y, pelvis_yaw, k)

	if _torso != null:
		# В 1-м лице ограничиваем наклон корпуса вперёд, чтобы горжет никогда не приближался к камере
		var clamped_pitch: float = clampf(torso_pitch, -0.26, 0.24)
		_torso.rotation.x = lerpf(_torso.rotation.x, clamped_pitch, k)
		_torso.rotation.y = lerpf(_torso.rotation.y, torso_yaw, k)
		_torso.rotation.z = lerpf(_torso.rotation.z, torso_roll, k)

	if _leg_l != null:
		_leg_l.rotation.x = lerpf(_leg_l.rotation.x, hip_l_x, leg_k)
		_leg_l.rotation.z = lerpf(_leg_l.rotation.z, hip_l_z, leg_k)
		_leg_l.position = _leg_l.position.lerp(_leg_l_rest + Vector3(0.0, lift_l_y, 0.0), leg_k)
	if _shin_l != null:
		_shin_l.rotation.x = lerpf(_shin_l.rotation.x, knee_l_x, leg_k)
	if _foot_l != null:
		_foot_l.rotation.x = lerpf(_foot_l.rotation.x, ankle_l_x, leg_k)

	if _leg_r != null:
		_leg_r.rotation.x = lerpf(_leg_r.rotation.x, hip_r_x, leg_k)
		_leg_r.rotation.z = lerpf(_leg_r.rotation.z, hip_r_z, leg_k)
		_leg_r.position = _leg_r.position.lerp(_leg_r_rest + Vector3(0.0, lift_r_y, kick_fwd_z), leg_k)
	if _shin_r != null:
		_shin_r.rotation.x = lerpf(_shin_r.rotation.x, knee_r_x, leg_k)
	if _foot_r != null:
		_foot_r.rotation.x = lerpf(_foot_r.rotation.x, ankle_r_x, leg_k)

	# 6. Вторичная физика набедренных щитков (тассетов) — поднимаются от бедра без клиппинга!
	if _tasset_l != null:
		var push_l: float = maxf(0.0, hip_l_x) * 0.72
		_tasset_l.rotation.x = lerpf(_tasset_l.rotation.x, _tasset_l_rest_rot.x + push_l, leg_k)
		_tasset_l.rotation.z = lerpf(_tasset_l.rotation.z, _tasset_l_rest_rot.z - push_l * 0.28, leg_k)
	if _tasset_r != null:
		var push_r: float = maxf(0.0, hip_r_x) * 0.72
		_tasset_r.rotation.x = lerpf(_tasset_r.rotation.x, _tasset_r_rest_rot.x + push_r, leg_k)
		_tasset_r.rotation.z = lerpf(_tasset_r.rotation.z, _tasset_r_rest_rot.z + push_r * 0.28, leg_k)

	# 7. Живая пружинная физика табарда и 2-сегментного рыцарского плаща
	var target_cloak: float = 0.08 + maxf(0.0, fwd_ratio) * 0.44 + (0.48 if is_dashing else 0.0)
	if not grounded:
		target_cloak += clampf(-local_vel.y * 0.08, 0.0, 0.55)
	target_cloak += sin(_idle_time * 3.4) * (0.03 + 0.06 * speed_ratio)
	var c_acc: float = (target_cloak - _cloak_angle) * 28.0 - _cloak_vel * 6.5
	_cloak_vel += c_acc * delta
	_cloak_angle = clampf(_cloak_angle + _cloak_vel * delta, 0.02, 1.15)
	_cloak_lo_angle = lerpf(_cloak_lo_angle, _cloak_angle * 0.65 + sin(_idle_time * 4.7 - 0.8) * (0.05 + 0.10 * speed_ratio), 1.0 - exp(-9.0 * delta))

	if _cloak_up != null:
		_cloak_up.rotation.x = _cloak_angle
		_cloak_up.rotation.z = lerpf(_cloak_up.rotation.z, -strafe_ratio * 0.24 - _combat_twist * 0.45, k)
	if _cloak_lo != null:
		_cloak_lo.rotation.x = _cloak_lo_angle
		_cloak_lo.rotation.z = lerpf(_cloak_lo.rotation.z, -strafe_ratio * 0.18 + sin(_idle_time * 3.9) * 0.06, k)

	var max_leg_fwd: float = maxf(maxf(0.0, hip_l_x), maxf(0.0, hip_r_x))
	var target_tabard: float = max_leg_fwd * 0.62 + (0.12 if not grounded else 0.0) + sin(_idle_time * 2.8) * 0.025
	var t_acc: float = (target_tabard - _tabard_angle) * 32.0 - _tabard_vel * 7.0
	_tabard_vel += t_acc * delta
	_tabard_angle = clampf(_tabard_angle + _tabard_vel * delta, -0.15, 0.95)
	if _tabard_front != null:
		_tabard_front.rotation.x = _tabard_angle
	if _tabard_back != null:
		_tabard_back.rotation.x = clampf(0.05 + maxf(0.0, fwd_ratio) * 0.32 + (0.35 if is_dashing else 0.0), 0.0, 0.85)

	# 8. Наплечники (дыхание + реакция на бой)
	if _pauldron_l != null:
		_pauldron_l.rotation.z = lerpf(_pauldron_l.rotation.z, _pauldron_l_rest_rot.z + breath * 0.028 + (0.12 if is_blocking else 0.0), k)
	if _pauldron_r != null:
		_pauldron_r.rotation.z = lerpf(_pauldron_r.rotation.z, _pauldron_r_rest_rot.z - breath * 0.028 - _combat_swing_blend * 0.18, k)

	# 9. Голова и 3P/теневые руки (живая полная тень рыцаря на полу + полноценный 3-й вид!)
	if _head_grp != null:
		_head_grp.rotation.x = lerpf(_head_grp.rotation.x, clampf(head_pitch * 0.72, -0.55, 0.55), k)
		_head_grp.rotation.y = lerpf(_head_grp.rotation.y, -torso_yaw * 0.55, k)

	var arm_swing: float = sin(_stride_phase) * 0.34 * b
	if _arm_r != null:
		var r_x: float = 0.38 - arm_swing * 0.65
		var r_y: float = -0.18
		var r_z: float = -0.22
		if is_swinging or _combat_swing_blend > 0.15:
			r_x = lerpf(r_x, 1.15, _combat_swing_blend)
			r_y = lerpf(r_y, 0.45 * _combat_swing_sign, _combat_swing_blend)
			r_z = lerpf(r_z, -0.35, _combat_swing_blend)
		elif is_blocking:
			r_x = 0.92; r_y = 0.42; r_z = -0.18
		elif is_inspecting:
			r_x = 0.82; r_y = 0.25; r_z = -0.10
		_arm_r.rotation = _arm_r.rotation.lerp(Vector3(r_x, r_y, r_z), k)
	if _fore_r != null:
		var fr_x: float = 1.05 if not is_swinging else lerpf(1.05, 0.45, _combat_swing_blend)
		_fore_r.rotation.x = lerpf(_fore_r.rotation.x, fr_x, k)

	if _arm_l != null:
		var l_x: float = 0.28 + arm_swing
		var l_y: float = 0.18
		var l_z: float = 0.24
		if is_blocking:
			l_x = 0.88; l_y = -0.38; l_z = 0.16
		elif is_dashing:
			l_x = -0.45; l_z = 0.38
		elif is_kicking:
			l_x = 0.52; l_z = 0.42
		_arm_l.rotation = _arm_l.rotation.lerp(Vector3(l_x, l_y, l_z), k)
	if _fore_l != null:
		_fore_l.rotation.x = lerpf(_fore_l.rotation.x, 0.92 if is_blocking else 0.72, k)
