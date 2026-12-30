extends "res://scenes/enemies/skeleton_attack_pose.gd"

const Appearance := preload("res://scenes/enemies/ember_king_model.gd")
const WRIST := Vector3(0, -0.285, -0.055)

var appearance := Appearance.new()


func _equip() -> void:
	appearance.dress(self)
	_left_step.rest = _left_step.thigh.position
	_right_step.rest = _right_step.thigh.position


func _ready() -> void:
	super._ready()
	appearance.build_mace(_sword)


func _sync_head_to_torso() -> void:
	## Привязывает позицию черепа к наклонённому торсу, чтобы голова никогда не отрывалась от шеи при наклоне!
	var torso_parent: Node3D = _torso.get_parent() as Node3D
	var head_parent: Node3D = _head.get_parent() as Node3D
	if torso_parent == null or head_parent == null:
		return
	var rel_neck: Vector3 = head_parent.position - torso_parent.position
	var world_head: Vector3 = torso_parent.position + _torso.position + _torso.basis * rel_neck
	_head.position = world_head - head_parent.position


func locomotion() -> void:
	super.locomotion()
	_sync_head_to_torso()


func update_cloak(delta: float, move_ratio: float, airborne: float = 0.0, twist_impulse: float = 0.0) -> void:
	if appearance == null or not is_instance_valid(appearance.cloak_node):
		return
	var billow: float = 0.08 + move_ratio * 0.32 + airborne * 0.52 + sin(_idle_clock * 3.8) * (0.04 + 0.06 * move_ratio)
	var sway_z: float = sin(_idle_clock * 2.9) * (0.04 + 0.07 * move_ratio) + twist_impulse * 0.28
	var k: float = 1.0 - exp(-9.0 * delta)
	appearance.cloak_node.rotation.x = lerpf(appearance.cloak_node.rotation.x, billow, k)
	appearance.cloak_node.rotation.z = lerpf(appearance.cloak_node.rotation.z, sway_z, k)


func boss_leap_slam(stage: int, progress: float) -> void:
	_bracing = true
	var p: float = clampf(progress, 0.0, 1.0)
	if stage == 0:
		# Глубокий хищный присед-телеграф перед прыжком (булава отведена за спину, рёв!)
		var c: float = smoothstep(0.0, 1.0, p)
		roar_intensity = c * 0.85
		var sink: float = -0.36 * c
		_left_step.step(0.0, c, 0.52, sink, Vector3.FORWARD, 0.0, 1.0)
		_right_step.step(0.0, c, 0.44, sink, Vector3.BACK, 0.0, 1.0)
		_pose_body(-0.42 * c)
		var shift := Vector3(0.0, sink, 0.14 * c)
		_torso.position += shift
		_torso.rotation.x -= 0.46 * c
		_sync_head_to_torso()
		_head.rotation.x += 0.34 * c
		_rotate_arm(_left, Vector3(0.75 * c, -0.28 * c, -0.45 * c))
		_rotate_arm(_right, Vector3(-0.65 * c, -0.30 * c, 0.48 * c))
		_left.position += shift
		_right.position += shift
		_blade.drag_arc(_sword, _right, self, 0.35 * c, 0.0, 0.0, 0.0)
	elif stage == 1:
		# Полёт в воздухе: ноги поджаты, булава высоко занесена над головой для сокрушительного удара!
		roar_intensity = 1.0
		_left_step.airborne(p, true)
		_right_step.airborne(p, false)
		var wind: float = smoothstep(0.0, 0.65, p)
		var plunge: float = smoothstep(0.68, 1.0, p)
		_pose_body(-0.35 * (1.0 - plunge) + 0.45 * plunge)
		var shift := Vector3(0.0, 0.08 * sin(PI * p), -0.18 * plunge)
		_torso.position += shift
		_torso.rotation.x += 0.28 * wind - 0.62 * plunge
		_sync_head_to_torso()
		_head.rotation.x += -0.18 * wind + 0.25 * plunge
		_rotate_arm(_left, Vector3(1.35 * wind - 0.9 * plunge, -0.35, -0.65))
		_rotate_arm(_right, Vector3(lerpf(2.95, 1.55, plunge), 0.15 * plunge, 0.28))
		_left.position += shift
		_right.position += shift
		_blade.drag_arc(_sword, _right, self, 1.0, plunge * 0.88, 0.0, 0.0)
	else:
		# Жёсткое приземление и удар булавой в камень с тяжёлым выдохом и отдачей
		var rec: float = smoothstep(0.28, 1.0, p)
		roar_intensity = (1.0 - rec) * 0.55
		var squash: float = 1.0 - rec
		var sink: float = -0.34 * squash
		_left_step.step(0.0, squash, 0.62, sink, Vector3.FORWARD, 0.0, 1.0)
		_right_step.step(0.0, squash, 0.36, sink, Vector3.BACK, 0.0, 1.0)
		_pose_body(0.54 * squash)
		var shift := Vector3(0.0, sink, -0.26 * squash)
		_torso.position += shift
		_torso.rotation.x -= 0.52 * squash
		_sync_head_to_torso()
		_head.rotation.x -= 0.22 * squash
		_rotate_arm(_left, Vector3(-0.32 * squash, -0.18, -0.45 * squash))
		_rotate_arm(_right, Vector3(lerpf(0.95, -0.2, rec), 0.35 * squash, 0.22))
		_left.position += shift
		_right.position += shift
		_blade.drag_arc(_sword, _right, self, 1.0, 1.0, 1.0 - rec * 0.8, rec)
	_apply_pose_blend()


func boss_wave_slash(progress: float, swing_t: float) -> void:
	# Размашистый горизонтальный замах с проворотом корпуса на 160° для запуска веера огненных волн!
	_bracing = true
	var p: float = clampf(progress, 0.0, 1.0)
	var coil: float = smoothstep(0.0, 0.48, p) * (1.0 - smoothstep(0.48, 0.66, p))
	var sweep: float = smoothstep(0.46, 0.72, p)
	var recover: float = smoothstep(0.76, 1.0, p)
	var active: float = 1.0 - recover
	roar_intensity = sweep * (1.0 - recover) * 0.9
	var yaw_arc: float = lerpf(-1.18, 1.38, sweep) * active
	var sink: float = -0.16 * (coil + sweep * (1.0 - recover))
	_left_step.step(0.0, active, 0.52, sink, Vector3.FORWARD, 0.0, 1.0)
	_right_step.step(0.0, active, 0.36, sink, Vector3.BACK, 0.0, 1.0)
	_pose_body(yaw_arc * 0.72)
	var shift := Vector3(0.06 * yaw_arc, sink, -0.18 * sweep * active)
	_torso.position += shift
	_torso.rotation.x -= 0.24 * active
	_sync_head_to_torso()
	_head.rotation.y -= yaw_arc * 0.45
	_rotate_arm(_left, Vector3(0.65 - 0.85 * sweep, -0.35, -0.45 * active))
	_rotate_arm(_right, Vector3(1.22, yaw_arc + 0.22, 0.18))
	_left.position += shift
	_right.position += shift
	_blade.direct_blade(_sword, _right, yaw_arc, active, -0.14 + 0.18 * swing_t, true)
	_seat_hilt()
	_apply_pose_blend()


func boss_enrage_roar(progress: float) -> void:
	# Эпический рёв перехода во 2-ю фазу: голова запрокинута, руки в стороны, корона пылает!
	_bracing = true
	var p: float = clampf(progress, 0.0, 1.0)
	var swell: float = smoothstep(0.0, 0.30, p) * (1.0 - smoothstep(0.75, 1.0, p))
	var tremor: float = sin(p * 38.0) * 0.045 * swell
	roar_intensity = swell
	var sink: float = -0.14 * swell
	_left_step.step(0.0, swell, 0.36, sink, Vector3.LEFT, 0.0, 1.0)
	_right_step.step(0.0, swell, 0.36, sink, Vector3.RIGHT, 0.0, 1.0)
	_pose_body(tremor)
	_torso.position += Vector3(0.0, sink, 0.08 * swell)
	_torso.rotation.x += 0.34 * swell
	_sync_head_to_torso()
	_head.rotation.x += 0.62 * swell + tremor
	_rotate_arm(_left, Vector3(0.45 * swell, -0.55 * swell, -1.05 * swell))
	_rotate_arm(_right, Vector3(0.75 * swell, 0.48 * swell, 0.95 * swell))
	_left.position.y += sink
	_right.position.y += sink
	_blade.direct_blade(_sword, _right, 0.55, swell, 0.65, false)
	_seat_hilt()
	_apply_pose_blend()


func rise(progress: float) -> void:
	locomotion()
	var rise_weight: float = smoothstep(0.13, 0.81, progress)
	var brace: float = 1.0 - rise_weight
	var release: float = smoothstep(0.80, 1.0, progress)
	var sink: float = -0.38 * brace
	_left_step.step(0.0, brace, 0.39, sink, Vector3.FORWARD, 0.0, 1.0)
	_right_step.step(0.0, brace, 0.26, sink, Vector3.BACK, 0.0, 1.0)
	var shift := Vector3(0.036, -0.296, -0.16) * brace
	_torso.position += shift
	_torso.rotation.x -= brace * 0.45
	_sync_head_to_torso()
	_head.rotation.x -= 0.65 * (1.0 - smoothstep(0.06, 0.55, progress))
	_right.position += shift
	_rotate_arm(_left, _left.rotation.lerp(Vector3(0.74, -0.22, -0.11), brace))
	_left.position += shift
	# Keep the mace head on the floor while the shoulders rise. Solve the
	# elbow from the shoulder and from the wrist locked to the mace handle.
	var weapon_frame: Basis = Blade.frame(Vector3(0.07, -1.0, -0.13), Vector3.RIGHT)
	var planted: Basis = weapon_frame * Blade.frame(Blade.TIP - Blade.PIVOT, Blade.hilt_frame().z).inverse()
	var planted_tip := Vector3(0.52, 0.026, -0.49)
	var planted_wrist: Vector3 = planted_tip + planted * (Blade.heel() - Blade.TIP)
	var shoulder: Vector3 = _right.transform * SHOULDER_PIVOT
	var wrist: Vector3 = planted_wrist - _right.get_parent().position
	var offset: Vector3 = wrist - shoulder
	var direction: Vector3 = offset.normalized()
	var upper: float = SHOULDER_PIVOT.length()
	var lower: float = WRIST.length()
	var reach: float = clampf(offset.length(), 0.05, upper + lower - 0.002)
	var along: float = (upper * upper - lower * lower + reach * reach) / (2.0 * reach)
	var pole: Vector3 = Vector3(0.86, -0.9, 0.10).slide(direction).normalized()
	var joint: Vector3 = shoulder + direction * along + pole * sqrt(maxf(0.0, upper * upper - along * along))
	var upper_basis := Basis(Quaternion(Vector3.DOWN, (joint - shoulder).normalized()))
	var forearm := Basis(Quaternion(WRIST.normalized(), (shoulder + direction * reach - joint).normalized()))
	var carry: Basis = _right.basis * _sword.basis
	_elbow.basis = (upper_basis.inverse() * forearm).slerp(_elbow.basis, release)
	_right.basis = upper_basis.slerp(_right.basis, release)
	_right.position = shoulder - _right.basis * SHOULDER_PIVOT
	_sword.basis = _right.basis.inverse() * planted.slerp(carry, release)
	_seat_hilt()


func throne_awaken(progress: float) -> void:
	## Величественная 3-фазная анимация пробуждения на троне:
	##  0.00..0.38: Король СИДИТ на троне, булава стоит рядом справа -> поднимает голову и хватает булаву!
	##  0.38..0.78: Опираясь на булаву, тяжело поднимается с трона и сходит вперёд на ступени.
	##  0.78..1.00: Выпрямляется в полный 3.7 м рост, берёт булаву наперевес и взревывает.
	locomotion()
	var p: float = clampf(progress, 0.0, 1.0)
	var head_lift: float = smoothstep(0.05, 0.30, p)
	var grab_reach: float = smoothstep(0.14, 0.38, p)
	var stand_up: float = smoothstep(0.38, 0.80, p)
	var equip_mace: float = smoothstep(0.76, 1.00, p)
	var sit_w: float = 1.0 - stand_up

	# Сидячая посадка ног (бёдра вперёд, колени согнуты ~82°) -> плавное выпрямление в стойку!
	var hip_sink: float = -0.34 * sit_w
	_left_step.step(0.0, sit_w, 0.56, hip_sink, Vector3.FORWARD, 0.0, 1.0)
	_right_step.step(0.0, sit_w, 0.48, hip_sink, Vector3.FORWARD, 0.0, 1.0)

	var lean_fwd: float = smoothstep(0.32, 0.56, p) * (1.0 - smoothstep(0.56, 0.84, p))
	var shift := Vector3(0.0, -0.30 * sit_w, 0.14 * sit_w - 0.18 * lean_fwd)
	_torso.position += shift
	_torso.rotation.x += 0.14 * sit_w - 0.42 * lean_fwd
	_torso.rotation.y += -0.26 * grab_reach * (1.0 - equip_mace)
	_sync_head_to_torso()
	_head.rotation.x += lerpf(-0.52, 0.12, head_lift) * (1.0 - equip_mace * 0.5)
	_head.rotation.y += -0.22 * grab_reach * (1.0 - stand_up)

	# Левая рука лежит на подлокотнике трона -> отталкивается -> опускается в боевую стойку
	# ВАЖНО: _rotate_arm вызывается ДО _left.position += shift, иначе _rotate_arm сбрасывает shift и рука парит в воздухе!
	_rotate_arm(_left, _left.rotation.lerp(Vector3(0.42 - 0.20 * lean_fwd, -0.14, -0.16), sit_w), 1.0 - sit_w)
	_left.position += shift
	if is_instance_valid(_bow_elbow):
		_bow_elbow.rotation.x = lerpf(_bow_elbow.rotation.x, 1.05, sit_w)

	# Правая рука: сначала на правом подлокотнике, затем тянется вбок к стоящей рядом булаве, хватает и поднимает её!
	_right.position += shift
	var weapon_frame: Basis = Blade.frame(Vector3(0.05, -1.0, -0.08), Vector3.RIGHT)
	var resting_mace: Basis = weapon_frame * Blade.frame(Blade.TIP - Blade.PIVOT, Blade.hilt_frame().z).inverse()
	# Булава стоит вертикально справа от трона, чуть впереди подлокотника
	var mace_tip := Vector3(0.64, 0.02, -0.26)
	var mace_grip: Vector3 = mace_tip + resting_mace * (Blade.heel() - Blade.TIP)
	var shoulder: Vector3 = _right.transform * SHOULDER_PIVOT
	var wrist_target: Vector3 = mace_grip - _right.get_parent().position
	var offset: Vector3 = wrist_target - shoulder
	var direction: Vector3 = offset.normalized()
	var upper: float = SHOULDER_PIVOT.length()
	var lower: float = WRIST.length()
	var reach: float = clampf(offset.length(), 0.05, upper + lower - 0.002)
	var along: float = (upper * upper - lower * lower + reach * reach) / (2.0 * reach)
	var pole: Vector3 = Vector3(0.92, -0.75, 0.12).slide(direction).normalized()
	var joint: Vector3 = shoulder + direction * along + pole * sqrt(maxf(0.0, upper * upper - along * along))
	var upper_grab := Basis(Quaternion(Vector3.DOWN, (joint - shoulder).normalized()))
	var forearm_grab := Basis(Quaternion(WRIST.normalized(), (shoulder + direction * reach - joint).normalized()))

	# Поза расслабленной правой руки на подлокотнике до захвата булавы
	var rest_arm_rot := Vector3(0.46, 0.14, 0.24)
	var rest_basis := Basis.from_euler(rest_arm_rot)
	var hand_on_mace: float = grab_reach * (1.0 - equip_mace)
	var idle_carry: Basis = _right.basis * _sword.basis

	if grab_reach < 0.99 and equip_mace <= 0.01:
		# До захвата: рука плавно тянется от подлокотника к стоящей рядом булаве, булава НЕПОДВИЖНО стоит у трона!
		_right.basis = rest_basis.slerp(upper_grab, grab_reach)
		_elbow.basis = Basis.IDENTITY.slerp(upper_grab.inverse() * forearm_grab, grab_reach)
		_right.position = shoulder - _right.basis * SHOULDER_PIVOT
		# Ставим булаву строго в точке опоры у трона независимо от руки!
		_sword.basis = _right.basis.inverse() * resting_mace
		var world_heel: Vector3 = mace_grip - _right.get_parent().position - _right.position
		_sword.position = _right.basis.inverse() * world_heel - _sword.basis * Blade.heel()
	else:
		# После захвата: рука крепко держит булаву, опирается при подъёме с трона, затем срывает в боевую стойку!
		_elbow.basis = (upper_grab.inverse() * forearm_grab).slerp(_elbow.basis, equip_mace)
		_right.basis = upper_grab.slerp(_right.basis, equip_mace)
		_right.position = shoulder - _right.basis * SHOULDER_PIVOT
		_sword.basis = _right.basis.inverse() * resting_mace.slerp(idle_carry, equip_mace)
		_seat_hilt()
	roar_intensity = smoothstep(0.78, 0.88, p) * (1.0 - smoothstep(0.93, 1.0, p)) * 0.95
	if hand_on_mace > 0.0:
		pass


func boss_pillar_cast(progress: float) -> void:
	## 3-я способность Короля Тлеющих Углей («Пепельные Гейзеры»):
	## поднимает булаву вертикально, затем со всей силы втыкает её в каменный пол, вызывая огненные столбы!
	_bracing = true
	var p: float = clampf(progress, 0.0, 1.0)
	var lift: float = smoothstep(0.0, 0.36, p) * (1.0 - smoothstep(0.36, 0.50, p))
	var slam: float = smoothstep(0.38, 0.52, p) * (1.0 - smoothstep(0.80, 1.0, p))
	var hold: float = smoothstep(0.48, 0.82, p) * (1.0 - smoothstep(0.82, 1.0, p))
	var active: float = 1.0 - smoothstep(0.84, 1.0, p)
	roar_intensity = maxf(lift * 0.65, slam * 0.95)
	var sink: float = -0.24 * slam - 0.14 * hold
	_left_step.step(0.0, active, 0.48, sink, Vector3.FORWARD, 0.0, 1.0)
	_right_step.step(0.0, active, 0.40, sink, Vector3.BACK, 0.0, 1.0)
	_pose_body(0.28 * slam)
	var shift := Vector3(0.0, sink, -0.16 * slam)
	_torso.position += shift
	_torso.rotation.x += 0.24 * lift - 0.36 * slam
	_sync_head_to_torso()
	_head.rotation.x += 0.32 * lift - 0.18 * slam
	_rotate_arm(_left, Vector3(1.45 * lift - 0.25 * slam, -0.35 * active, -0.78 * lift - 0.25 * slam), 1.0 - active)
	_left.position += shift
	_rotate_arm(_right, Vector3(lerpf(2.75, 0.85, smoothstep(0.34, 0.54, p)), 0.12 * active, 0.18 * active), 1.0 - active)
	_right.position += shift
	_blade.drag_arc(_sword, _right, self, clampf(lift + slam, 0.0, 1.0), slam, hold, smoothstep(0.82, 1.0, p))
	_apply_pose_blend()
