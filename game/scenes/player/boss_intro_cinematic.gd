class_name BossIntroCinematic
extends Node

## Кинематографическое появление босса (Король Тлеющих Углей):
##  1. Затухание в чёрный + старт эпической темы босса и звука вырывания из-под земли.
##  2. Переключение на кинематографическую камеру у места появления босса + растухание + полосы 2.35:1.
##  3. Вырывание босса из-под земли (обломки, огненный столб, вспышка) -> вставание с колена -> рёв и титр.
##  4. Затухание в чёрный.
##  5. Возвращение камеры игроку + растухание -> старт боя!

signal cinematic_finished

const WORLD_MASK: int = 1

const T_FADE_OUT_1: float = 0.52
const T_FADE_IN_BOSS: float = 0.48
const T_EMERGE_SHOW: float = 4.55
const T_FADE_OUT_2: float = 0.48
const T_FADE_IN_PLAYER: float = 0.48

var _boss: Node3D = null
var _player: Node3D = null
var _cam: Camera3D = null
var _layer: CanvasLayer = null
var _fade_rect: ColorRect = null
var _bar_top: ColorRect = null
var _bar_bot: ColorRect = null
var _title_box: VBoxContainer = null
var _skip_hint: Label = null
var _breach_light: OmniLight3D = null

var _elapsed: float = 0.0
var _active: bool = false
var _boss_camera_switched: bool = false
var _player_camera_restored: bool = false
var _emerge_burst_done: bool = false
var _underground: bool = true
var _cam_start_pos: Vector3 = Vector3.ZERO
var _cam_end_pos: Vector3 = Vector3.ZERO
var _boss_origin: Vector3 = Vector3.ZERO
var _boss_forward: Vector3 = Vector3.FORWARD
var _shake: float = 0.0


func play(boss: Node3D, player: Node3D, underground: bool = true) -> void:
	_underground = underground
	_boss = boss
	_player = player
	_boss_origin = boss.global_position
	var to_player: Vector3 = (player.global_position - _boss_origin) if is_instance_valid(player) else -boss.global_basis.z
	to_player.y = 0.0
	_boss_forward = to_player.normalized() if to_player.length_squared() > 0.01 else Vector3.BACK

	_build_overlay()
	_build_camera_and_light()

	if is_instance_valid(_player) and _player.has_method("set_cinematic_lock"):
		_player.call("set_cinematic_lock", true)
	if is_instance_valid(_player) and _player.has_method("start_boss_music"):
		_player.call("start_boss_music", 0.55)

	_active = true
	_elapsed = 0.0


func get_emerge_progress() -> float:
	var t0: float = T_FADE_OUT_1 + 0.15
	return clampf((_elapsed - t0) / maxf(0.1, T_EMERGE_SHOW), 0.0, 1.0)


func _build_overlay() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "BossCinematicLayer"
	_layer.layer = 35
	add_child(_layer)

	var root: Control = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(root)

	# Кинематографические чёрные полосы сверху и снизу (2.35:1)
	_bar_top = ColorRect.new()
	_bar_top.color = Color(0.015, 0.012, 0.015, 1.0)
	_bar_top.anchor_right = 1.0
	_bar_top.offset_bottom = 0.0
	_bar_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_bar_top)

	_bar_bot = ColorRect.new()
	_bar_bot.color = Color(0.015, 0.012, 0.015, 1.0)
	_bar_bot.anchor_top = 1.0
	_bar_bot.anchor_right = 1.0
	_bar_bot.anchor_bottom = 1.0
	_bar_bot.offset_top = 0.0
	_bar_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_bar_bot)

	# Готический титр имени босса поверх сцены
	_title_box = VBoxContainer.new()
	_title_box.anchor_left = 0.5
	_title_box.anchor_right = 0.5
	_title_box.anchor_top = 1.0
	_title_box.anchor_bottom = 1.0
	_title_box.offset_left = -320.0
	_title_box.offset_right = 320.0
	_title_box.offset_top = -148.0
	_title_box.offset_bottom = -82.0
	_title_box.modulate.a = 0.0
	_title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_title_box)

	var sub_lbl: Label = Label.new()
	sub_lbl.text = "ВЛАДЫКА ПЕПЛА И ГОРНА"
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.add_theme_font_size_override("font_size", 13)
	sub_lbl.add_theme_color_override("font_color", Color(0.95, 0.58, 0.24))
	sub_lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.02))
	sub_lbl.add_theme_constant_override("outline_size", 4)
	_title_box.add_child(sub_lbl)

	var title_lbl: Label = Label.new()
	title_lbl.text = "КОРОЛЬ ТЛЕЮЩИХ УГЛЕЙ"
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 32)
	title_lbl.add_theme_color_override("font_color", Color(0.98, 0.87, 0.68))
	title_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.02))
	title_lbl.add_theme_constant_override("outline_size", 6)
	_title_box.add_child(title_lbl)

	_skip_hint = Label.new()
	_skip_hint.text = "[Пробел] пропустить"
	_skip_hint.anchor_left = 1.0
	_skip_hint.anchor_right = 1.0
	_skip_hint.anchor_top = 1.0
	_skip_hint.anchor_bottom = 1.0
	_skip_hint.offset_left = -210.0
	_skip_hint.offset_right = -24.0
	_skip_hint.offset_top = -36.0
	_skip_hint.offset_bottom = -12.0
	_skip_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_skip_hint.add_theme_font_size_override("font_size", 12)
	_skip_hint.add_theme_color_override("font_color", Color(0.75, 0.70, 0.65, 0.65))
	_skip_hint.visible = false
	root.add_child(_skip_hint)

	# Главный чёрный слой затухания поверх всего
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_fade_rect)


func _build_camera_and_light() -> void:
	_cam = Camera3D.new()
	_cam.name = "BossIntroCamera"
	_cam.fov = 56.0
	_cam.near = 0.08
	add_child(_cam)

	# Вычисляем безопасную кинематографическую траекторию камеры перед боссом (с проверкой стен!)
	var right: Vector3 = Vector3.UP.cross(_boss_forward).normalized()
	if right.length_squared() < 0.01:
		right = Vector3.RIGHT

	var ideal_start: Vector3
	var ideal_end: Vector3
	if _underground:
		ideal_start = _boss_origin + _boss_forward * 5.8 + right * 2.2 + Vector3(0.0, 1.05, 0.0)
		ideal_end = _boss_origin + _boss_forward * 6.4 - right * 1.4 + Vector3(0.0, 2.35, 0.0)
	else:
		# Тронный синематик: ракурс перед троном, охватывающий сидящего Короля и стоящую рядом булаву!
		ideal_start = _boss_origin + _boss_forward * 5.2 + right * 1.8 + Vector3(0.0, 1.55, 0.0)
		ideal_end = _boss_origin + _boss_forward * 7.6 - right * 1.1 + Vector3(0.0, 2.15, 0.0)
	_cam_start_pos = _clamp_camera_to_world(_boss_origin + Vector3(0.0, 1.5, 0.0), ideal_start)
	_cam_end_pos = _clamp_camera_to_world(_boss_origin + Vector3(0.0, 1.8, 0.0), ideal_end)
	_cam.global_position = _cam_start_pos

	# Огненный свет, бьющий снизу из разлома земли во время вырывания босса
	_breach_light = OmniLight3D.new()
	_breach_light.light_color = Color(1.0, 0.36, 0.06)
	_breach_light.light_energy = 0.0
	_breach_light.omni_range = 10.5
	_breach_light.omni_attenuation = 1.25
	add_child(_breach_light)
	_breach_light.global_position = _boss_origin + Vector3(0.0, 0.65, 0.0)


func _clamp_camera_to_world(pivot: Vector3, desired: Vector3) -> Vector3:
	if _boss == null or not is_instance_valid(_boss):
		return desired
	var space: PhysicsDirectSpaceState3D = _boss.get_world_3d().direct_space_state
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(pivot, desired, WORLD_MASK)
	var hit: Dictionary = space.intersect_ray(q)
	if not hit.is_empty():
		var hp: Vector3 = hit["position"] as Vector3
		var back: Vector3 = (pivot - hp).normalized()
		return hp + back * 0.65
	return desired


func _spawn_ground_eruption_fx() -> void:
	var root: Node = get_tree().current_scene
	if root == null:
		return

	# Столб раскалённых углей + разлетающиеся каменные осколки из разлома
	var embers: CPUParticles3D = CPUParticles3D.new()
	var ember_box: BoxMesh = BoxMesh.new()
	ember_box.size = Vector3(0.16, 0.16, 0.16)
	var emat: StandardMaterial3D = StandardMaterial3D.new()
	emat.albedo_color = Color(1.0, 0.45, 0.08)
	emat.emission_enabled = true
	emat.emission = Color(1.0, 0.32, 0.04)
	emat.emission_energy_multiplier = 3.2
	ember_box.material = emat
	embers.mesh = ember_box
	embers.amount = 64
	embers.one_shot = true
	embers.explosiveness = 0.72
	embers.lifetime = 1.45
	embers.direction = Vector3.UP
	embers.spread = 38.0
	embers.initial_velocity_min = 5.5
	embers.initial_velocity_max = 12.5
	embers.gravity = Vector3(0.0, -9.8, 0.0)
	embers.emitting = true
	root.add_child(embers)
	embers.global_position = _boss_origin + Vector3(0.0, 0.15, 0.0)
	get_tree().create_timer(2.2).timeout.connect(embers.queue_free)

	var rocks: CPUParticles3D = CPUParticles3D.new()
	var rock_box: BoxMesh = BoxMesh.new()
	rock_box.size = Vector3(0.28, 0.20, 0.24)
	var rmat: StandardMaterial3D = StandardMaterial3D.new()
	rmat.albedo_color = Color(0.24, 0.21, 0.22)
	rmat.roughness = 0.92
	rock_box.material = rmat
	rocks.mesh = rock_box
	rocks.amount = 28
	rocks.one_shot = true
	rocks.explosiveness = 0.92
	rocks.lifetime = 1.35
	rocks.direction = Vector3.UP
	rocks.spread = 58.0
	rocks.initial_velocity_min = 4.5
	rocks.initial_velocity_max = 9.5
	rocks.angular_velocity_min = -260.0
	rocks.angular_velocity_max = 260.0
	rocks.gravity = Vector3(0.0, -16.0, 0.0)
	rocks.emitting = true
	root.add_child(rocks)
	rocks.global_position = _boss_origin + Vector3(0.0, 0.12, 0.0)
	get_tree().create_timer(2.2).timeout.connect(rocks.queue_free)


func _process(delta: float) -> void:
	if not _active:
		return

	_elapsed += delta
	var t_switch_boss: float = T_FADE_OUT_1
	var t_show_end: float = T_FADE_OUT_1 + T_FADE_IN_BOSS + T_EMERGE_SHOW
	var t_switch_player: float = t_show_end + T_FADE_OUT_2
	var t_total: float = t_switch_player + T_FADE_IN_PLAYER

	# Разрешаем пропуск после 1.2 с (для повторных забегов)
	if _elapsed >= 1.2 and _elapsed < t_show_end:
		_skip_hint.visible = true
		if Input.is_action_just_pressed("jump") or Input.is_action_just_pressed("pause"):
			_elapsed = t_show_end
			_skip_hint.visible = false

	# Фаза 1: Затухание в чёрный (0 .. T_FADE_OUT_1)
	if _elapsed < t_switch_boss:
		var p: float = clampf(_elapsed / T_FADE_OUT_1, 0.0, 1.0)
		_fade_rect.color.a = smoothstep(0.0, 1.0, p)
		return

	# Момент переключения на камеру босса в полной темноте
	if not _boss_camera_switched:
		_boss_camera_switched = true
		_cam.make_current()
		_bar_top.offset_bottom = 68.0
		_bar_bot.offset_top = -68.0
		if _underground and is_instance_valid(_player) and _player.has_method("play_boss_emerge_sfx"):
			_player.call("play_boss_emerge_sfx")

	# Фаза 2 и 3: Растухание на месте появления босса + вырывание из земли + вставание с колена
	if _elapsed < t_show_end:
		var since_boss: float = _elapsed - t_switch_boss
		if since_boss < T_FADE_IN_BOSS:
			_fade_rect.color.a = 1.0 - smoothstep(0.0, 1.0, since_boss / T_FADE_IN_BOSS)
		else:
			_fade_rect.color.a = 0.0

		var ep: float = get_emerge_progress()
		if _underground and ep >= 0.06 and not _emerge_burst_done:
			_emerge_burst_done = true
			_spawn_ground_eruption_fx()
			_shake = 0.24

		# Тряска камеры на вырывании из камня и финальном рёве!
		if _underground and ep >= 0.06 and ep <= 0.34:
			_shake = maxf(_shake, 0.14 * (1.0 - (ep - 0.06) / 0.28))
		elif ep >= 0.78 and ep <= 0.94:
			_shake = maxf(_shake, 0.12 * sin(((ep - 0.78) / 0.16) * PI))
		_shake = maxf(0.0, _shake - delta * 0.45)

		# Плавный кинематографический пролёт камеры снизу-вверх, следя за поднимающимся боссом!
		var cam_t: float = smoothstep(0.0, 1.0, since_boss / (T_FADE_IN_BOSS + T_EMERGE_SHOW))
		var base_cam: Vector3 = _cam_start_pos.lerp(_cam_end_pos, cam_t)
		var jitter: Vector3 = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * _shake
		_cam.global_position = base_cam + jitter
		var look_y: float = lerpf(0.65, 2.55, smoothstep(0.08, 0.88, ep)) if _underground else lerpf(1.65, 2.30, smoothstep(0.25, 0.85, ep))
		var focus_pos: Vector3 = _boss.global_position if is_instance_valid(_boss) else _boss_origin
		var look_target: Vector3 = Vector3(focus_pos.x, _boss_origin.y + look_y, focus_pos.z)
		if _cam.global_position.distance_squared_to(look_target) > 0.04:
			_cam.look_at(look_target, Vector3.UP)
		_cam.fov = lerpf(56.0, 48.0, cam_t)

		# Свет из огненного разлома вспыхивает при вырывании и мягко гаснет
		if is_instance_valid(_breach_light):
			var fire_pulse: float = smoothstep(0.04, 0.20, ep) * (1.0 - smoothstep(0.55, 0.95, ep)) if _underground else 0.0
			_breach_light.light_energy = fire_pulse * (7.5 + sin(_elapsed * 22.0) * 1.4)

		# Плавное появление готического титра имени босса
		var title_alpha: float = smoothstep(0.42, 0.60, ep) * (1.0 - smoothstep(0.88, 1.0, ep))
		_title_box.modulate.a = title_alpha
		return

	# Фаза 4: Затухание обратно в чёрный
	if _elapsed < t_switch_player:
		var p2: float = clampf((_elapsed - t_show_end) / T_FADE_OUT_2, 0.0, 1.0)
		_fade_rect.color.a = smoothstep(0.0, 1.0, p2)
		_title_box.modulate.a = 0.0
		_skip_hint.visible = false
		return

	# Момент возврата камеры игроку в темноте
	if not _player_camera_restored:
		_player_camera_restored = true
		_bar_top.offset_bottom = 0.0
		_bar_bot.offset_top = 0.0
		if is_instance_valid(_breach_light):
			_breach_light.light_energy = 0.0
		if is_instance_valid(_player) and _player.has_method("set_cinematic_lock"):
			_player.call("set_cinematic_lock", false)
		cinematic_finished.emit()

	# Фаза 5: Растухание уже на камере игрока!
	if _elapsed < t_total:
		var p3: float = clampf((_elapsed - t_switch_player) / T_FADE_IN_PLAYER, 0.0, 1.0)
		_fade_rect.color.a = 1.0 - smoothstep(0.0, 1.0, p3)
		return

	_active = false
	queue_free()


func _exit_tree() -> void:
	if _active and is_instance_valid(_player) and _player.has_method("set_cinematic_lock"):
		_player.call("set_cinematic_lock", false)
