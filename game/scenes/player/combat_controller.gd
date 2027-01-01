class_name CombatController
extends Node3D

## Управляет 4 видами оружия, перчатками, шлейфом ударов, зарядом тяжёлой атаки,
## шкалой ярости (Rage/Momentum), парированием (в т.ч. стрел лучников), казнями и метанием оружия (Q).

signal ability_triggered(ability_id: StringName, perfect: bool)
signal timing_feedback(label: String, quality: StringName)

enum CombatState {
	IDLE,
	CHARGING,
	SWINGING,
	RECOVERING,
	BLOCKING,
	EXECUTING,
	RAPIER_SLOWMO,
	INSPECTING,
}

enum AttackStyle {
	NORMAL,
	DASH_STRIKE,
	JUMP_SLAM,
	SIGNATURE_FINISHER,
	SWEET_SPOT_HEAVY,
}

const FALLEN_BLADE: WeaponData = preload("res://data/weapons/skeleton_blade.tres")
const MAX_WEAPON_SLOTS: int = 2
const BLADE_PICKUP_RANGE: float = 3.8
const BLADE_PICKUP_WORLD_MASK: int = 1
const TWO_HANDED_IDS: Array[StringName] = [&"greataxe", &"warhammer"]
const TROPHY_MAX_DURABILITY: int = 7
const ENEMY_HURTBOX_MASK: int = 64
const RAPIER_SLOWMO_SCALE: float = 0.22
const RAPIER_HOLD_THRESHOLD: float = 0.18
const RAPIER_MAX_SLOWMO_DURATION: float = 3.5

const ABILITY_DASH_STRIKE: StringName = &"dash_strike"
const ABILITY_JUMP_SLAM: StringName = &"jump_slam"
const CD_DASH_STRIKE: float = 4.0
const CD_JUMP_SLAM: float = 5.0
const CHARGE_OVERHOLD_MAX: float = 1.38

const WEAPON_SIGNATURES: Dictionary = {
	&"short_sword": {
		"id": &"sig_short_sword",
		"name": "Вихрь клинка",
		"hint": "2 удара → ритм / Зажим → зол. зона",
		"cooldown": 4.5,
		"mode": &"rhythm_or_sweet",
		"rhythm_step": 2,
		"rhythm_min": 0.12,
		"rhythm_max": 0.44,
		"sweet_min": 0.72,
		"sweet_max": 0.98,
	},
	&"greataxe": {
		"id": &"sig_greataxe",
		"name": "Волна палача",
		"hint": "Зажим ЛКМ → отпуск в зол. зоне",
		"cooldown": 6.5,
		"mode": &"sweet_spot",
		"sweet_min": 0.74,
		"sweet_max": 1.00,
	},
	&"rapier": {
		"id": &"sig_rapier",
		"name": "Фокус дуэлянта",
		"hint": "Зажим ЛКМ (3.5с) · 3-й ритм -1.5с КД",
		"cooldown": 8.0,
		"mode": &"rapier_focus",
		"rhythm_step": 2,
		"rhythm_min": 0.10,
		"rhythm_max": 0.40,
	},
	&"warhammer": {
		"id": &"sig_warhammer",
		"name": "Сейсмический удар",
		"hint": "Зажим ЛКМ → отпуск в зол. зоне",
		"cooldown": 7.0,
		"mode": &"sweet_spot",
		"sweet_min": 0.76,
		"sweet_max": 1.02,
	},
	&"skeleton_blade": {
		"id": &"sig_skeleton_blade",
		"name": "Кровавая жатва",
		"hint": "Удар → ритм-окно → ЛКМ",
		"cooldown": 3.5,
		"mode": &"rhythm_any",
		"rhythm_min": 0.11,
		"rhythm_max": 0.40,
		"sweet_min": 0.70,
		"sweet_max": 0.96,
	},
}

@export var weapons: Array[WeaponData] = []
@export var execution_heal_hp: float = 25.0
@export var execution_restore_stamina: float = 40.0
@export var parry_restore_stamina: float = 35.0
@export var block_damage_multiplier: float = 0.35
@export var block_stamina_cost: float = 18.0
@export var throw_stamina_cost: float = 16.0
@export var throw_speed: float = 24.0

@onready var weapon_mount: Node3D = $WeaponMount
@onready var left_gauntlet: Node3D = $WeaponMount/LeftGauntlet
@onready var right_gauntlet: Node3D = $WeaponMount/RightGauntlet
@onready var trail_base: Marker3D = $WeaponMount/TrailBase
@onready var trail_tip: Marker3D = $WeaponMount/TrailTip
@onready var weapon_trail: WeaponTrail = $WeaponTrail
@onready var melee_hitbox: HitboxComponent = $MeleeHitbox
@onready var melee_shape: CollisionShape3D = $MeleeHitbox/CollisionShape3D

var player: PlayerController
var gib_spawner: GibSpawner
var combat_audio: CombatAudio

var current_weapon_index: int = 0
var current_weapon: WeaponData
var state: CombatState = CombatState.IDLE

# Модификаторы от апгрейдов и проклятий Кровавого алтаря
var damage_multiplier: float = 1.0
var attack_speed_multiplier: float = 1.0
var parry_window_multiplier: float = 1.0
var dismember_chance_bonus: float = 0.0

# Шкала ярости / комбо (0.0 .. 1.0)
var rage: float = 0.0
var _rage_decay_delay: float = 0.0

var _viewmodel_instance: Node3D = null
var _mount_rest_pos: Vector3 = Vector3.ZERO
var _mount_rest_rot: Vector3 = Vector3.ZERO

var _combo_step: int = 0
var _combo_reset_timer: float = 0.0
var _charge_timer: float = 0.0
var _heavy_ready_notified: bool = false
var _state_timer: float = 0.0
var _parry_window_timer: float = 0.0
var _throw_anim_timer: float = 0.0
var _throw_key_was_down: bool = false
var _swing_is_heavy: bool = false
var _swing_style: AttackStyle = AttackStyle.NORMAL
var _swing_duration: float = 0.25
var _heavy_splash_done: bool = false
var _execution_timer: float = 0.0
var _execution_duration: float = 0.38
var _trophy_durability: int = TROPHY_MAX_DURABILITY
var _weapon_bloodiness: Dictionary = {}
var _vm_blood_mats: Array[Dictionary] = []
var _rapier_aim: Vector2 = Vector2.ZERO
var _rapier_vel: Vector2 = Vector2.ZERO
var _rapier_motion_accum: float = 0.0
var _rapier_thrust_anim: float = 0.0
var _rapier_slash_sfx_cd: float = 0.0
var _rapier_hit_cooldowns: Dictionary = {}
var _rapier_reticle: MeshInstance3D = null
var _rapier_reticle_mat: StandardMaterial3D = null
var _rapier_slowmo_elapsed: float = 0.0
var _ability_cooldowns: Dictionary = {}
var _rhythm_active: bool = false
var _rhythm_locked: bool = false
var _rhythm_elapsed: float = 0.0
var _rhythm_min: float = 0.12
var _rhythm_max: float = 0.42
var _sweet_spot_notified: bool = false
var _feedback_text: String = ""
var _feedback_quality: StringName = &"none"
var _feedback_timer: float = 0.0
var _sway_offset: Vector2 = Vector2.ZERO
var _draw_timer: float = 0.0
var _stow_timer: float = 0.0
var _pending_equip_slot: int = -1
var _rhythm_missed_late_timer: float = 0.0
var _glint_scan_timer: float = 0.0
var _nearby_pickup_node: Node3D = null
var _nearby_pickup_name: String = ""
var _nearby_pickup_world_pos: Vector3 = Vector3.ZERO
var _inspect_time: float = 0.0
var _inspect_orbit: Vector2 = Vector2.ZERO
var _recoil_pos: Vector3 = Vector3.ZERO
var _recoil_rot: Vector3 = Vector3.ZERO
var _idle_time: float = 0.0
var _walk_bob_time: float = 0.0
var _move_speed: float = 0.0
var _is_grounded: bool = true
var _strafe_input: float = 0.0
var _last_combo_used: int = 0


func _ready() -> void:
	_mount_rest_pos = weapon_mount.position
	_mount_rest_rot = weapon_mount.rotation
	melee_hitbox.hit_landed.connect(_on_hitbox_hit_landed)

	if weapon_trail != null and trail_base != null and trail_tip != null:
		weapon_trail.setup(trail_base, trail_tip)

	EventBus.upgrade_selected.connect(_on_upgrade_selected)
	EventBus.curse_applied.connect(_on_curse_applied)
	EventBus.enemy_killed.connect(_on_enemy_killed_during_slowmo)
	_apply_existing_run_modifiers()

	if weapons.is_empty():
		# Изначально у игрока только Короткий меч в слоте 1, слот 2 пустой (всего 2 слота!)
		var sword_path: String = "res://data/weapons/short_sword.tres"
		var start_sword: WeaponData = load(sword_path) as WeaponData if ResourceLoader.exists(sword_path) else null
		weapons = [start_sword, null]
	else:
		while weapons.size() < MAX_WEAPON_SLOTS:
			weapons.append(null)
		if weapons.size() > MAX_WEAPON_SLOTS:
			weapons.resize(MAX_WEAPON_SLOTS)

	if weapons[0] != null:
		_apply_equip_immediate(0, false)


func setup(owner_player: PlayerController, spawner: GibSpawner, audio: CombatAudio = null) -> void:
	player = owner_player
	gib_spawner = spawner
	combat_audio = audio
	melee_hitbox.owner_actor = owner_player


func add_look_sway(mouse_delta: Vector2) -> void:
	_sway_offset.x = clampf(_sway_offset.x - mouse_delta.x * 0.0022, -0.065, 0.065)
	_sway_offset.y = clampf(_sway_offset.y + mouse_delta.y * 0.0018, -0.05, 0.05)


func set_locomotion_state(horiz_speed: float, grounded: bool, input_vec: Vector2) -> void:
	_move_speed = horiz_speed
	_is_grounded = grounded
	_strafe_input = input_vec.x


func add_movement_impulse(pos_kick: Vector3, rot_kick: Vector3) -> void:
	_recoil_pos += pos_kick
	_recoil_rot += rot_kick


func equip_weapon(index: int, play_sfx: bool = true) -> void:
	if index < 0 or index >= MAX_WEAPON_SLOTS or index >= weapons.size():
		return
	if weapons[index] == null:
		return
	if index == current_weapon_index and _pending_equip_slot < 0 and _viewmodel_instance != null:
		return
	if state in [CombatState.SWINGING, CombatState.EXECUTING, CombatState.RAPIER_SLOWMO]:
		return
	if state == CombatState.INSPECTING:
		cancel_inspect()

	# Если в руке уже есть оружие — сначала с анимацией убираем его за спину, потом достаём новое!
	if _viewmodel_instance != null and play_sfx:
		_pending_equip_slot = index
		_stow_timer = 0.22
		_draw_timer = 0.0
		_rhythm_active = false
		_rhythm_locked = false
		if combat_audio != null:
			combat_audio.play(&"weapon_draw", -7.5, 0.08)
		return

	_apply_equip_immediate(index, play_sfx)


func _apply_equip_immediate(index: int, play_sfx: bool = true) -> void:
	if index < 0 or index >= weapons.size():
		return
	current_weapon_index = index
	current_weapon = weapons[index]
	_pending_equip_slot = -1
	_stow_timer = 0.0

	if _viewmodel_instance != null:
		_viewmodel_instance.queue_free()
		_viewmodel_instance = null
	_vm_blood_mats.clear()

	if current_weapon != null and current_weapon.viewmodel_scene != null:
		var inst: Node = current_weapon.viewmodel_scene.instantiate()
		if inst is Node3D:
			_viewmodel_instance = inst as Node3D
			weapon_mount.add_child(_viewmodel_instance)
			_cache_weapon_blood_materials(_viewmodel_instance)
			_apply_weapon_blood_visual()

	_update_hitbox_reach()
	_rhythm_active = false
	_rhythm_locked = false
	_draw_timer = 0.28
	if play_sfx and combat_audio != null:
		combat_audio.play(&"weapon_draw", -6.0, 0.06)
	if player != null and player.has_method("notify_body_weapon_changed"):
		player.notify_body_weapon_changed(current_weapon)
	EventBus.weapon_changed.emit(current_weapon)


func cycle_weapon(direction: int) -> void:
	var other: int = posmod(current_weapon_index + direction, MAX_WEAPON_SLOTS)
	if other < weapons.size() and weapons[other] != null:
		equip_weapon(other, true)


func recover_thrown_weapon(data: WeaponData) -> void:
	if data == null:
		return
	_pickup_weapon_into_slots(data)


func _physics_process(_delta: float) -> void:
	_scan_nearby_pickup()
	if Input.is_action_just_pressed("interact") and state == CombatState.IDLE and _stow_timer <= 0.0:
		_try_pickup_nearby_weapon()


func _refresh_dropped_weapon_glints(delta: float) -> void:
	_glint_scan_timer -= delta
	if _glint_scan_timer <= 0.0:
		_glint_scan_timer = 0.25
		for drop: Node in get_tree().get_nodes_in_group(&"fallen_skeleton_blade"):
			var body: Node3D = drop as Node3D
			if body == null or body.is_queued_for_deletion() or body.has_meta(&"loot_glint_light"):
				continue
			var light: OmniLight3D = OmniLight3D.new()
			light.name = "LootGlint"
			light.light_color = Color(1.0, 0.84, 0.42)
			light.light_energy = 1.6
			light.omni_range = 3.2
			body.add_child(light)
			body.set_meta(&"loot_glint_light", light)
			var sparks: CPUParticles3D = CPUParticles3D.new()
			var sm: BoxMesh = BoxMesh.new()
			sm.size = Vector3(0.032, 0.032, 0.032)
			var smat: StandardMaterial3D = StandardMaterial3D.new()
			smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			smat.albedo_color = Color(1.0, 0.88, 0.48)
			smat.emission_enabled = true
			smat.emission = Color(1.0, 0.82, 0.35)
			smat.emission_energy_multiplier = 2.8
			sm.material = smat
			sparks.mesh = sm
			sparks.amount = 8
			sparks.lifetime = 0.95
			sparks.direction = Vector3.UP
			sparks.spread = 28.0
			sparks.initial_velocity_min = 0.35
			sparks.initial_velocity_max = 0.85
			sparks.gravity = Vector3(0.0, 0.15, 0.0)
			body.add_child(sparks)

	var pulse: float = 1.25 + 0.85 * sin(_idle_time * 5.2)
	for drop: Node in get_tree().get_nodes_in_group(&"fallen_skeleton_blade"):
		var body: Node3D = drop as Node3D
		if body != null and body.has_meta(&"loot_glint_light"):
			var light: OmniLight3D = body.get_meta(&"loot_glint_light") as OmniLight3D
			if is_instance_valid(light):
				light.light_energy = pulse


func _scan_nearby_pickup() -> void:
	_nearby_pickup_node = null
	_nearby_pickup_name = ""
	var arena: Node = get_tree().current_scene
	if arena == null or not is_instance_valid(player) or player.health_component.is_dead:
		return

	var player_pos: Vector3 = player.global_position + Vector3.UP * 0.9
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var best_dist: float = BLADE_PICKUP_RANGE * BLADE_PICKUP_RANGE

	for drop: Node in get_tree().get_nodes_in_group(&"fallen_skeleton_blade"):
		var body: Node3D = drop as Node3D
		if body == null or body.is_queued_for_deletion() or not arena.is_ancestor_of(body):
			continue
		var d2: float = player_pos.distance_squared_to(body.global_position)
		if d2 >= best_dist:
			continue
		var sight := PhysicsRayQueryParameters3D.create(player_pos, body.global_position + Vector3.UP * 0.15, BLADE_PICKUP_WORLD_MASK)
		if not space.intersect_ray(sight).is_empty():
			continue
		best_dist = d2
		_nearby_pickup_node = body
		_nearby_pickup_name = FALLEN_BLADE.display_name
		_nearby_pickup_world_pos = body.global_position

	for drop2: Node in get_tree().get_nodes_in_group(&"dropped_player_weapon"):
		var tw: ThrownWeapon = drop2 as ThrownWeapon
		if tw == null or tw.is_queued_for_deletion() or tw.weapon_data == null or not arena.is_ancestor_of(tw):
			continue
		var d2: float = player_pos.distance_squared_to(tw.global_position)
		if d2 >= best_dist:
			continue
		var sight := PhysicsRayQueryParameters3D.create(player_pos, tw.global_position + Vector3.UP * 0.15, BLADE_PICKUP_WORLD_MASK)
		if not space.intersect_ray(sight).is_empty():
			continue
		best_dist = d2
		_nearby_pickup_node = tw
		_nearby_pickup_name = tw.weapon_data.display_name
		_nearby_pickup_world_pos = tw.global_position


func _try_pickup_nearby_weapon() -> void:
	if not is_instance_valid(_nearby_pickup_node):
		return
	var picked_data: WeaponData = FALLEN_BLADE
	if _nearby_pickup_node is ThrownWeapon:
		picked_data = (_nearby_pickup_node as ThrownWeapon).weapon_data
	elif picked_data.id == FALLEN_BLADE.id:
		_trophy_durability = TROPHY_MAX_DURABILITY

	_nearby_pickup_node.queue_free()
	_nearby_pickup_node = null
	_pickup_weapon_into_slots(picked_data)
	player.trigger_screen_flash(Color(0.95, 0.85, 0.55), 0.14)


func _pickup_weapon_into_slots(picked_data: WeaponData) -> void:
	if picked_data == null:
		return
	while weapons.size() < MAX_WEAPON_SLOTS:
		weapons.append(null)

	# 1. Если такое же оружие уже есть в одном из слотов (например, подняли свежий фальшион) — обновляем его
	for i: int in MAX_WEAPON_SLOTS:
		if weapons[i] != null and weapons[i].id == picked_data.id:
			if picked_data.id == FALLEN_BLADE.id:
				_trophy_durability = TROPHY_MAX_DURABILITY
			equip_weapon(i, true)
			return

	# 2. Если есть пустой слот — текущее с анимацией убирается за спину, а новое кладётся в свободный слот и берётся в руку!
	for i: int in MAX_WEAPON_SLOTS:
		if weapons[i] == null:
			weapons[i] = picked_data
			equip_weapon(i, true)
			return

	# 3. Если оба слота заняты — выкидываем текущее оружие себе под ноги и берём новое в активный слот!
	var old_weapon: WeaponData = weapons[current_weapon_index]
	if old_weapon != null and get_tree().current_scene != null and player != null:
		var drop: ThrownWeapon = ThrownWeapon.new()
		get_tree().current_scene.add_child(drop)
		var drop_pos: Vector3 = player.global_position - player.global_basis.z * 0.9 + Vector3(0.0, 0.16, 0.0)
		drop.setup_drop(old_weapon, drop_pos, player, self)
	weapons[current_weapon_index] = picked_data
	if _viewmodel_instance != null:
		_pending_equip_slot = current_weapon_index
		_stow_timer = 0.20
		_draw_timer = 0.0
		if combat_audio != null:
			combat_audio.play(&"weapon_draw", -7.5, 0.08)
	else:
		_apply_equip_immediate(current_weapon_index, true)


func on_player_took_unblocked_hit() -> void:
	rage = maxf(0.0, rage - 0.45)
	if player != null:
		player.set_rage_visual(rage)


func _add_rage(amount: float) -> void:
	rage = clampf(rage + amount, 0.0, 1.0)
	_rage_decay_delay = 4.2
	if player != null:
		player.set_rage_visual(rage)


func _get_effective_damage_mult() -> float:
	return damage_multiplier * (1.0 + rage * 0.40)


func _get_effective_speed_mult() -> float:
	return attack_speed_multiplier * (1.0 + rage * 0.30)


func _update_hitbox_reach(extra_reach: float = 0.0) -> void:
	if current_weapon == null or melee_shape == null:
		return
	if melee_shape.shape is BoxShape3D:
		var box: BoxShape3D = melee_shape.shape as BoxShape3D
		var reach: float = maxf(1.4, current_weapon.reach + extra_reach)
		box.size = Vector3(1.15, 0.95, reach)
		melee_hitbox.position = Vector3(0.0, 0.0, -reach * 0.55)
	if trail_tip != null:
		var tip_y: float = 1.05 if current_weapon.id in [&"rapier", &"greataxe", &"warhammer"] else 0.90
		trail_tip.position = Vector3(0.0, tip_y, 0.0)


func _perform_heavy_aoe_splash(radius: float = 2.65, stun_enemies: bool = false) -> void:
	if player == null or current_weapon == null:
		return
	var fwd: Vector3 = -player.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var center: Vector3 = player.global_position + fwd * 1.9 + Vector3(0.0, 0.75, 0.0)

	if gib_spawner != null:
		var ring_tint: Color = Color(0.95, 0.80, 0.42, 0.94) if current_weapon.id == &"warhammer" else Color(0.84, 0.70, 0.56, 0.90)
		gib_spawner.spawn_shockwave_ring(Vector3(center.x, player.global_position.y, center.z), radius, ring_tint)
	player.add_camera_shake(0.36)

	var shape: SphereShape3D = SphereShape3D.new()
	shape.radius = radius
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, center)
	query.collision_mask = ENEMY_HURTBOX_MASK
	query.collide_with_areas = true
	query.collide_with_bodies = false

	var hits: Array[Dictionary] = get_world_3d().direct_space_state.intersect_shape(query, 16)
	var splashed: Dictionary = {}
	for h: Dictionary in hits:
		var hb: HurtboxComponent = h["collider"] as HurtboxComponent
		if hb == null or hb.owner_actor == null or hb.owner_actor == player:
			continue
		var aid: int = hb.owner_actor.get_instance_id()
		if splashed.has(aid):
			continue
		splashed[aid] = true
		var splash_dmg: DamageData = DamageData.new()
		splash_dmg.amount = current_weapon.heavy_damage * 0.62 * _get_effective_damage_mult()
		splash_dmg.knockback_force = current_weapon.knockback_force * 2.0
		splash_dmg.is_heavy = true
		splash_dmg.can_dismember = true
		splash_dmg.hit_point = hb.global_position
		splash_dmg.hit_normal = -fwd
		splash_dmg.limb_zone = hb.limb_zone
		splash_dmg.source = player
		hb.receive_hit(splash_dmg)
		if hb.owner_actor.has_method("on_parried") and (stun_enemies or current_weapon.id == &"warhammer"):
			hb.owner_actor.call("on_parried", 1.15 if stun_enemies else 0.95)
		if gib_spawner != null:
			gib_spawner.spawn_hit_sparks(hb.global_position, -fwd, Color(0.85, 0.14, 0.08), 10)


func _process(delta: float) -> void:
	if player == null:
		return

	_update_rage(delta)
	_update_weapon_blood_decay(delta)
	_update_ability_timers(delta)
	_refresh_dropped_weapon_glints(delta)

	if _stow_timer > 0.0:
		_stow_timer = maxf(0.0, _stow_timer - delta)
		if _stow_timer <= 0.0 and _pending_equip_slot >= 0:
			_apply_equip_immediate(_pending_equip_slot, true)
		_update_viewmodel_pose(delta)
		_update_left_gauntlet_pose(delta)
		return

	_handle_weapon_switch_input()

	if _throw_anim_timer > 0.0:
		_throw_anim_timer = maxf(0.0, _throw_anim_timer - delta)

	if _combo_reset_timer > 0.0:
		_combo_reset_timer -= delta
		if _combo_reset_timer <= 0.0:
			_combo_step = 0
			_rhythm_active = false
			_rhythm_locked = false

	if _parry_window_timer > 0.0:
		_parry_window_timer = maxf(0.0, _parry_window_timer - delta)

	var throw_down: bool = Input.is_action_pressed(&"weapon_throw") if InputMap.has_action(&"weapon_throw") else Input.is_physical_key_pressed(KEY_Q)
	var throw_just_pressed: bool = throw_down and not _throw_key_was_down
	_throw_key_was_down = throw_down

	if current_weapon != null:
		if throw_just_pressed and state == CombatState.IDLE:
			_try_throw_current_weapon()
		else:
			match state:
				CombatState.IDLE:
					_process_idle_input()
				CombatState.CHARGING:
					_process_charging(delta)
				CombatState.SWINGING:
					_process_swinging(delta)
				CombatState.RECOVERING:
					_process_recovering(delta)
				CombatState.BLOCKING:
					if not Input.is_action_pressed("block_parry"):
						state = CombatState.IDLE
						_parry_window_timer = 0.0
				CombatState.EXECUTING:
					_execution_timer -= delta
					if _execution_timer <= 0.0:
						state = CombatState.IDLE
						if player != null:
							player.set_execution_fov_zoom(0.0)
				CombatState.RAPIER_SLOWMO:
					_process_rapier_slowmo(delta)
				CombatState.INSPECTING:
					_process_inspecting(delta)

	_update_viewmodel_pose(delta)
	_update_left_gauntlet_pose(delta)


func _update_rage(delta: float) -> void:
	if rage <= 0.0:
		return
	if _rage_decay_delay > 0.0:
		_rage_decay_delay -= delta
		return
	rage = maxf(0.0, rage - delta * 0.18)
	player.set_rage_visual(rage)


func _handle_weapon_switch_input() -> void:
	if Input.is_action_just_pressed("weapon_1"):
		equip_weapon(0)
	elif Input.is_action_just_pressed("weapon_2"):
		equip_weapon(1)


func _process_recovering(delta: float) -> void:
	if Input.is_action_just_pressed("block_parry"):
		state = CombatState.BLOCKING
		_parry_window_timer = current_weapon.parry_window * parry_window_multiplier
		_rhythm_active = false
		return

	if Input.is_action_just_pressed("attack_primary") and _rhythm_active and not _rhythm_locked:
		if _is_rhythm_window_open():
			if _try_trigger_rhythm_finisher():
				return
		elif _rhythm_elapsed < _rhythm_min:
			# Спам ЛКМ до открытия ритм-окна срывает тайминг!
			_rhythm_locked = true
			_rhythm_active = false
			_push_feedback("РАНО!", &"early")

	_state_timer -= delta
	if _state_timer <= 0.0:
		state = CombatState.IDLE


func _process_idle_input() -> void:
	if _inspect_input_pressed() and current_weapon != null and _stow_timer <= 0.0:
		_enter_inspect()
		return

	if Input.is_action_just_pressed("block_parry"):
		state = CombatState.BLOCKING
		_parry_window_timer = current_weapon.parry_window * parry_window_multiplier
		_rhythm_active = false
		return

	if Input.is_action_just_pressed("attack_primary"):
		# 1. Проверка ритм-окна комбо (для меча, фальшиона и 3-го укола рапиры)
		if _rhythm_active and not _rhythm_locked:
			if _is_rhythm_window_open():
				if _try_trigger_rhythm_finisher():
					return
			elif _rhythm_elapsed < _rhythm_min:
				_rhythm_locked = true
				_rhythm_active = false
				_push_feedback("РАНО!", &"early")
		elif _rhythm_missed_late_timer > 0.0:
			_rhythm_missed_late_timer = 0.0
			_push_feedback("ПОЗДНО!", &"late")

		# 2. Рывок-выпад: строго в тайминг на выходе из дэша (нельзя просто нажать Shift+ЛКМ одновременно!)
		if player.is_dash_strike_window_open():
			player.consume_dash_timing()
			if _is_ability_ready(ABILITY_DASH_STRIKE):
				_start_ability_cooldown(ABILITY_DASH_STRIKE, CD_DASH_STRIKE)
				_push_feedback("ИДЕАЛЬНО!", &"perfect")
				ability_triggered.emit(ABILITY_DASH_STRIKE, true)
				_start_swing(false, AttackStyle.DASH_STRIKE)
				return
		elif player.is_dash_timing_too_early():
			player.consume_dash_timing()
			_push_feedback("РАНО!", &"early")
		elif player.is_dash_timing_too_late():
			player.consume_dash_timing()
			_push_feedback("ПОЗДНО!", &"late")

		# 3. Удар в падении: строго на пике прыжка / при падении (нельзя просто спамить Space+ЛКМ!)
		if player.is_jump_slam_window_open():
			player.consume_jump_timing()
			if _is_ability_ready(ABILITY_JUMP_SLAM):
				_start_ability_cooldown(ABILITY_JUMP_SLAM, CD_JUMP_SLAM)
				_push_feedback("ИДЕАЛЬНО!", &"perfect")
				ability_triggered.emit(ABILITY_JUMP_SLAM, true)
				_start_swing(true, AttackStyle.JUMP_SLAM)
				return
		elif player.is_jump_timing_too_early():
			player.consume_jump_timing()
			_push_feedback("РАНО!", &"early")
			_start_swing(false, AttackStyle.NORMAL)
			return

		state = CombatState.CHARGING
		_charge_timer = 0.0
		_heavy_ready_notified = false
		_sweet_spot_notified = false


func _inspect_input_pressed() -> bool:
	return Input.is_action_pressed(&"inspect_weapon") if InputMap.has_action(&"inspect_weapon") else Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE)


func _process_charging(delta: float) -> void:
	if Input.is_action_just_pressed("block_parry"):
		state = CombatState.BLOCKING
		_parry_window_timer = current_weapon.parry_window * parry_window_multiplier
		return

	_charge_timer += delta
	var sig: Dictionary = _get_current_signature()
	var sig_id: StringName = sig.get("id", &"") as StringName

	# Удерживаешь ЛКМ на рапире — входишь в слоу-мо фехтование, ТОЛЬКО если способность не на КД!
	if current_weapon != null and current_weapon.id == &"rapier" and _charge_timer >= RAPIER_HOLD_THRESHOLD:
		if _is_ability_ready(sig_id):
			_enter_rapier_slowmo()
			return
		elif not _heavy_ready_notified:
			_heavy_ready_notified = true
			_push_feedback("ФОКУС НА КД (%.1fс)" % _get_ability_cd(sig_id), &"cooldown")

	var effective_charge: float = current_weapon.heavy_charge_time / maxf(0.4, _get_effective_speed_mult())
	var charge_ratio: float = _charge_timer / maxf(0.05, effective_charge)
	var has_sweet: bool = sig.has("sweet_min")
	var sweet_min: float = float(sig.get("sweet_min", 0.75))
	var sweet_max: float = float(sig.get("sweet_max", 1.00))

	if has_sweet and _is_ability_ready(sig_id) and not _sweet_spot_notified and charge_ratio >= sweet_min:
		_sweet_spot_notified = true
		player.add_camera_shake(0.05)
	elif not _heavy_ready_notified and charge_ratio >= 1.0:
		_heavy_ready_notified = true
		player.add_camera_shake(0.04)

	# Авто-срыв при сильной передержке (чтобы нельзя было бесконечно бегать с зажатым топором)
	if charge_ratio >= CHARGE_OVERHOLD_MAX and current_weapon.id != &"rapier":
		if has_sweet and _is_ability_ready(sig_id):
			_push_feedback("ПОЗДНО!", &"late")
		_start_swing(true, AttackStyle.NORMAL)
		return

	if not Input.is_action_pressed("attack_primary"):
		if has_sweet and charge_ratio >= sweet_min and charge_ratio <= sweet_max:
			if _is_ability_ready(sig_id):
				_start_ability_cooldown(sig_id, float(sig.get("cooldown", 5.0)))
				_push_feedback("ИДЕАЛЬНО!", &"perfect")
				ability_triggered.emit(sig_id, true)
				var style: AttackStyle = AttackStyle.SWEET_SPOT_HEAVY if current_weapon.id in TWO_HANDED_IDS else AttackStyle.SIGNATURE_FINISHER
				_start_swing(true, style)
				return
		elif has_sweet and charge_ratio > sweet_max and _is_ability_ready(sig_id):
			_push_feedback("ПОЗДНО!", &"late")
		elif has_sweet and charge_ratio >= 0.42 and charge_ratio < sweet_min and _is_ability_ready(sig_id):
			_push_feedback("РАНО!", &"early")

		var is_heavy: bool = charge_ratio >= 0.92
		_start_swing(is_heavy, AttackStyle.NORMAL)


func _start_swing(is_heavy: bool, style: AttackStyle = AttackStyle.NORMAL) -> void:
	var stamina_cost: float = current_weapon.heavy_stamina_cost if is_heavy else current_weapon.light_stamina_cost
	if style == AttackStyle.DASH_STRIKE:
		stamina_cost = current_weapon.light_stamina_cost * 1.15
	elif style == AttackStyle.JUMP_SLAM:
		stamina_cost = current_weapon.heavy_stamina_cost * 0.9
	elif style == AttackStyle.SIGNATURE_FINISHER:
		stamina_cost = current_weapon.light_stamina_cost * 1.25
	elif style == AttackStyle.SWEET_SPOT_HEAVY:
		stamina_cost = current_weapon.heavy_stamina_cost * 0.95
	if not player.consume_stamina(stamina_cost):
		state = CombatState.IDLE
		return

	_rhythm_active = false
	_rhythm_locked = false
	_swing_is_heavy = is_heavy
	_swing_style = style
	_heavy_splash_done = false
	_last_combo_used = _combo_step
	var speed: float = maxf(0.25, current_weapon.attack_speed * _get_effective_speed_mult())
	var base_dur: float = 0.38 if is_heavy else 0.25
	if current_weapon.id == &"rapier" and not is_heavy:
		base_dur = 0.19
	elif style == AttackStyle.DASH_STRIKE:
		base_dur = 0.24
	elif style == AttackStyle.JUMP_SLAM:
		base_dur = 0.32
	elif style == AttackStyle.SIGNATURE_FINISHER:
		base_dur = 0.24
	elif style == AttackStyle.SWEET_SPOT_HEAVY:
		base_dur = 0.35
	_swing_duration = base_dur / speed
	_state_timer = _swing_duration
	state = CombatState.SWINGING

	var dmg_mult: float = 1.0
	if style == AttackStyle.DASH_STRIKE:
		dmg_mult = 1.48
		player.apply_lunge_impulse(-player.global_basis.z, 11.5, 0.16)
	elif style == AttackStyle.JUMP_SLAM:
		dmg_mult = 1.58
		player.velocity.y = minf(player.velocity.y, -7.8)
	elif style == AttackStyle.SIGNATURE_FINISHER:
		dmg_mult = 1.65 if current_weapon.id == &"short_sword" else (1.55 if current_weapon.id == &"skeleton_blade" else 1.45)
		player.apply_lunge_impulse(-player.global_basis.z, 10.5, 0.14)
	elif style == AttackStyle.SWEET_SPOT_HEAVY:
		dmg_mult = 1.32
		player.apply_lunge_impulse(-player.global_basis.z, 6.2, 0.10)
	elif current_weapon.id == &"rapier" and (_last_combo_used == 2 or is_heavy):
		player.apply_lunge_impulse(-player.global_basis.z, 9.2, 0.12)

	var base_dmg: float = current_weapon.heavy_damage if is_heavy else current_weapon.light_damage
	var dmg: DamageData = DamageData.new()
	dmg.amount = base_dmg * dmg_mult * _get_effective_damage_mult()
	dmg.knockback_force = current_weapon.knockback_force * (1.85 if (is_heavy or style in [AttackStyle.JUMP_SLAM, AttackStyle.SWEET_SPOT_HEAVY]) else 1.2)
	dmg.is_heavy = is_heavy or style in [AttackStyle.JUMP_SLAM, AttackStyle.DASH_STRIKE, AttackStyle.SIGNATURE_FINISHER, AttackStyle.SWEET_SPOT_HEAVY]
	dmg.is_execution = false
	dmg.can_dismember = true
	dmg.source = player
	melee_hitbox.damage_data = dmg
	# Расширяем дальность при выпаде из дэша, фирменном приёме или рапирном уколе
	var extra_reach: float = 0.0
	if style == AttackStyle.DASH_STRIKE:
		extra_reach = 0.65
	elif style == AttackStyle.SIGNATURE_FINISHER:
		extra_reach = 0.58
	elif style == AttackStyle.SWEET_SPOT_HEAVY:
		extra_reach = 0.35
	elif current_weapon.id == &"rapier":
		extra_reach = 0.35
	_update_hitbox_reach(extra_reach)
	melee_hitbox.set_active(true)

	if weapon_trail != null:
		var trail_col: Color = Color(0.95, 0.16, 0.12, 0.85) if is_heavy else Color(0.86, 0.9, 1.0, 0.68)
		if style == AttackStyle.DASH_STRIKE:
			trail_col = Color(1.0, 0.72, 0.22, 0.92)
		elif style == AttackStyle.JUMP_SLAM:
			trail_col = Color(1.0, 0.28, 0.08, 0.92)
		elif style == AttackStyle.SIGNATURE_FINISHER:
			trail_col = Color(1.0, 0.84, 0.26, 0.96)
		elif style == AttackStyle.SWEET_SPOT_HEAVY:
			trail_col = Color(1.0, 0.54, 0.12, 0.96)
		elif rage >= 0.6:
			trail_col = Color(1.0, 0.24, 0.14, 0.88)
		weapon_trail.start_trail(trail_col)

	if combat_audio != null:
		combat_audio.play(&"swing_heavy" if (is_heavy or style in [AttackStyle.JUMP_SLAM, AttackStyle.SWEET_SPOT_HEAVY, AttackStyle.SIGNATURE_FINISHER]) else &"swing_light", -4.5, 0.1)

	if player != null and player.has_method("notify_body_swing"):
		var s_sign: float = -1.0 if (_combo_step % 2 == 1) else 1.0
		player.notify_body_swing(s_sign, is_heavy or style in [AttackStyle.JUMP_SLAM, AttackStyle.SWEET_SPOT_HEAVY, AttackStyle.SIGNATURE_FINISHER])
	player.add_camera_shake(0.22 if style in [AttackStyle.JUMP_SLAM, AttackStyle.SWEET_SPOT_HEAVY] else (0.14 if (is_heavy or style == AttackStyle.SIGNATURE_FINISHER) else 0.06))


func _process_swinging(delta: float) -> void:
	_state_timer -= delta
	var progress: float = 1.0 - clampf(_state_timer / maxf(0.01, _swing_duration), 0.0, 1.0)
	# Пылевая ударная волна-сплэш срабатывает ТОЛЬКО при идеальном Sweet Spot ударе топора/молота или при тайминговом ударе в падении!
	if not _heavy_splash_done and progress >= 0.42:
		if _swing_style == AttackStyle.SWEET_SPOT_HEAVY:
			_heavy_splash_done = true
			var is_hammer: bool = current_weapon != null and current_weapon.id == &"warhammer"
			_perform_heavy_aoe_splash(3.15 if is_hammer else 2.85, is_hammer)
		elif _swing_style == AttackStyle.JUMP_SLAM:
			_heavy_splash_done = true
			_perform_heavy_aoe_splash(2.55, false)
	if _state_timer <= 0.0:
		melee_hitbox.set_active(false)
		_update_hitbox_reach(0.0)
		if weapon_trail != null:
			weapon_trail.stop_trail()
		var speed: float = maxf(0.25, current_weapon.attack_speed * _get_effective_speed_mult())
		_state_timer = (0.26 if _swing_is_heavy else 0.13) / speed
		state = CombatState.RECOVERING
		if _swing_style == AttackStyle.SIGNATURE_FINISHER:
			_combo_step = 0
		else:
			_combo_step = (_combo_step + 1) % 3
		_combo_reset_timer = 1.15
		_arm_rhythm_window_if_applicable()


func _try_throw_current_weapon() -> void:
	if current_weapon == null or not player.consume_stamina(throw_stamina_cost):
		return
	var root: Node = get_tree().current_scene
	if root == null:
		return

	var thrown_data: WeaponData = current_weapon
	var thrown: ThrownWeapon = ThrownWeapon.new()
	root.add_child(thrown)

	var aim_dir: Vector3 = -player.camera.global_basis.z
	var spawn_pos: Vector3 = player.camera.global_position + aim_dir * 0.75 + Vector3(0.0, -0.08, 0.0)
	thrown.setup_throw(thrown_data, spawn_pos, aim_dir, throw_speed, player, self, _get_effective_damage_mult())

	if combat_audio != null:
		combat_audio.play(&"weapon_throw", -3.0, 0.08)
	player.add_camera_shake(0.2)
	_throw_anim_timer = 0.24

	# Освобождаем текущий слот после броска и переключаемся на второй, если он занят
	weapons[current_weapon_index] = null
	if _viewmodel_instance != null:
		_viewmodel_instance.queue_free()
		_viewmodel_instance = null
	_vm_blood_mats.clear()
	current_weapon = null

	for i: int in MAX_WEAPON_SLOTS:
		if weapons[i] != null:
			_apply_equip_immediate(i, true)
			break


func is_perfect_parry_active() -> bool:
	return state == CombatState.BLOCKING and _parry_window_timer > 0.0


func is_blocking() -> bool:
	return state == CombatState.BLOCKING


func is_rapier_slowmo() -> bool:
	return state == CombatState.RAPIER_SLOWMO


func is_inspecting() -> bool:
	return state == CombatState.INSPECTING


func is_swinging() -> bool:
	return state == CombatState.SWINGING or state == CombatState.EXECUTING


func _enter_inspect() -> void:
	state = CombatState.INSPECTING
	_inspect_time = 0.0
	_inspect_orbit = Vector2.ZERO
	_rhythm_active = false
	_rhythm_locked = false
	if player != null:
		player.set_inspect_fov_zoom(-15.0)
	if combat_audio != null:
		combat_audio.play(&"weapon_draw", -11.0, 0.05)


func cancel_inspect() -> void:
	if state != CombatState.INSPECTING:
		return
	state = CombatState.IDLE
	_inspect_orbit = Vector2.ZERO
	if player != null:
		player.set_inspect_fov_zoom(0.0)


func steer_inspect(mouse_delta: Vector2) -> void:
	if state != CombatState.INSPECTING:
		return
	_inspect_orbit.x = clampf(_inspect_orbit.x + mouse_delta.x * 0.0055, -0.85, 0.85)
	_inspect_orbit.y = clampf(_inspect_orbit.y - mouse_delta.y * 0.0045, -0.55, 0.55)


func _process_inspecting(delta: float) -> void:
	if current_weapon == null or not _inspect_input_pressed():
		cancel_inspect()
		return
	if Input.is_action_just_pressed("attack_primary") or Input.is_action_just_pressed("block_parry") or Input.is_action_just_pressed("dash"):
		cancel_inspect()
		_process_idle_input()
		return
	_inspect_time += delta
	_inspect_orbit = _inspect_orbit.lerp(Vector2.ZERO, minf(1.0, delta * 1.8))


func steer_rapier_slowmo(mouse_delta: Vector2) -> void:
	if state != CombatState.RAPIER_SLOWMO:
		return
	# Плавное визуальное опережение клинка за поворотом камеры + накопление энергии взмаха
	var step: Vector2 = Vector2(mouse_delta.x * 0.0032, -mouse_delta.y * 0.0032)
	_rapier_vel = _rapier_vel.lerp(step * 34.0, 0.52)
	_rapier_aim.x = clampf(_rapier_aim.x + step.x * 0.65, -0.45, 0.45)
	_rapier_aim.y = clampf(_rapier_aim.y + step.y * 0.65, -0.35, 0.35)
	_rapier_motion_accum = minf(1.0, _rapier_motion_accum + step.length() * 2.2)


func _ensure_rapier_reticle() -> void:
	if is_instance_valid(_rapier_reticle):
		return
	var root: Node = get_tree().current_scene
	if root == null:
		return
	_rapier_reticle = MeshInstance3D.new()
	_rapier_reticle.name = "RapierFocusReticle"
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = 0.045
	sphere.height = 0.09
	sphere.radial_segments = 8
	sphere.rings = 4
	_rapier_reticle_mat = StandardMaterial3D.new()
	_rapier_reticle_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rapier_reticle_mat.no_depth_test = true
	_rapier_reticle_mat.albedo_color = Color(0.75, 0.95, 1.0)
	_rapier_reticle_mat.emission_enabled = true
	_rapier_reticle_mat.emission = Color(0.75, 0.95, 1.0)
	_rapier_reticle_mat.emission_energy_multiplier = 3.5
	_rapier_reticle.mesh = sphere
	_rapier_reticle.material_override = _rapier_reticle_mat
	_rapier_reticle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(_rapier_reticle)


func _enter_rapier_slowmo() -> void:
	state = CombatState.RAPIER_SLOWMO
	_rapier_aim = Vector2.ZERO
	_rapier_vel = Vector2.ZERO
	_rapier_motion_accum = 0.08
	_rapier_thrust_anim = 0.0
	_rapier_slash_sfx_cd = 0.0
	_rapier_slowmo_elapsed = 0.0
	_rapier_hit_cooldowns.clear()
	Engine.time_scale = RAPIER_SLOWMO_SCALE
	_ensure_rapier_reticle()
	if is_instance_valid(_rapier_reticle):
		_rapier_reticle.visible = true
	if player != null:
		player.set_execution_fov_zoom(-8.0)
		player.trigger_screen_flash(Color(0.55, 0.82, 1.0), 0.14)
	if weapon_trail != null:
		weapon_trail.start_trail(Color(0.76, 0.94, 1.0, 0.92), 0.28)
	if combat_audio != null:
		combat_audio.play(&"weapon_draw", -5.0, 0.06)
	_push_feedback("ФОКУС ДУЭЛЯНТА!", &"perfect")
	ability_triggered.emit(&"sig_rapier", true)


func cancel_rapier_slowmo(from_kill: bool = false) -> void:
	if state != CombatState.RAPIER_SLOWMO:
		return
	Engine.time_scale = 1.0
	state = CombatState.RECOVERING
	_state_timer = 0.14
	_rapier_hit_cooldowns.clear()
	_rapier_thrust_anim = 0.0
	var used_ratio: float = clampf(_rapier_slowmo_elapsed / RAPIER_MAX_SLOWMO_DURATION, 0.0, 1.0)
	var cd_time: float = 8.0 if from_kill else lerpf(4.2, 8.0, used_ratio)
	_start_ability_cooldown(&"sig_rapier", cd_time)
	_rapier_slowmo_elapsed = 0.0
	if is_instance_valid(_rapier_reticle):
		_rapier_reticle.visible = false
	if weapon_trail != null:
		weapon_trail.stop_trail()
	if player != null:
		player.set_execution_fov_zoom(0.0)
		if from_kill:
			player.trigger_screen_flash(Color(0.88, 0.10, 0.14), 0.24)
			player.add_camera_shake(0.28)


func _on_enemy_killed_during_slowmo(_enemy: Node, _is_execution: bool, _souls: int) -> void:
	if state == CombatState.RAPIER_SLOWMO:
		cancel_rapier_slowmo(true)


func _process_rapier_slowmo(delta: float) -> void:
	if not Input.is_action_pressed("attack_primary") or current_weapon == null or current_weapon.id != &"rapier":
		cancel_rapier_slowmo(false)
		return

	var real_dt: float = delta / maxf(Engine.time_scale, 0.04)
	_rapier_slowmo_elapsed += real_dt
	if _rapier_slowmo_elapsed >= RAPIER_MAX_SLOWMO_DURATION:
		cancel_rapier_slowmo(false)
		return
	# Рапира мягко возвращается в центр прицела, когда мышь останавливается
	_rapier_aim = _rapier_aim.lerp(Vector2.ZERO, minf(1.0, real_dt * 8.5))
	_rapier_vel = _rapier_vel.lerp(Vector2.ZERO, minf(1.0, real_dt * 12.0))
	_rapier_thrust_anim = maxf(0.0, _rapier_thrust_anim - real_dt * 5.8)
	_rapier_motion_accum = maxf(0.0, _rapier_motion_accum - real_dt * 0.45)
	_rapier_slash_sfx_cd = maxf(0.0, _rapier_slash_sfx_cd - real_dt)

	var keys: Array = _rapier_hit_cooldowns.keys()
	for k: Variant in keys:
		var rem: float = float(_rapier_hit_cooldowns[k]) - real_dt
		if rem <= 0.0:
			_rapier_hit_cooldowns.erase(k)
		else:
			_rapier_hit_cooldowns[k] = rem

	if _rapier_vel.length() > 0.55 and _rapier_slash_sfx_cd <= 0.0:
		_rapier_slash_sfx_cd = 0.22
		if combat_audio != null:
			combat_audio.play(&"swing_light", -7.5, 0.14)

	# Всегда обновляем 3D-метку прицела на конечности врага и наносим быстрый укол при наведении/проводке!
	_check_rapier_precision_hits()


func _check_rapier_precision_hits() -> void:
	if player == null or current_weapon == null:
		return
	var cam: Camera3D = player.camera
	var origin: Vector3 = cam.global_position
	# Строго в центр прицела камеры — идеально предсказуемо и удобно!
	var aim_dir: Vector3 = -cam.global_basis.z
	var reach: float = current_weapon.reach + 0.75
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state

	var wall_ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, origin + aim_dir * reach, 1)
	var wall_hit: Dictionary = space.intersect_ray(wall_ray)
	var max_dist: float = origin.distance_to(wall_hit["position"] as Vector3) if not wall_hit.is_empty() else reach

	var hurtbox: HurtboxComponent = null
	var hit_pos: Vector3 = origin + aim_dir * minf(max_dist, 2.2)
	var hit_normal: Vector3 = -aim_dir

	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, origin + aim_dir * max_dist, ENEMY_HURTBOX_MASK)
	ray.collide_with_areas = true
	ray.collide_with_bodies = false
	var res: Dictionary = space.intersect_ray(ray)
	if not res.is_empty() and res["collider"] is HurtboxComponent:
		hurtbox = res["collider"] as HurtboxComponent
		hit_pos = res["position"] as Vector3
		hit_normal = res["normal"] as Vector3
	else:
		# Мягкий доводчик по центру луча (2 шага по дистанции), чтобы легко ловить тонкие руки скелетов!
		var sp: SphereShape3D = SphereShape3D.new()
		sp.radius = 0.20
		var q: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
		q.shape = sp
		q.collision_mask = ENEMY_HURTBOX_MASK
		q.collide_with_areas = true
		q.collide_with_bodies = false
		for d_frac: float in [0.45, 0.78]:
			var probe: Vector3 = origin + aim_dir * (max_dist * d_frac)
			q.transform = Transform3D(Basis.IDENTITY, probe)
			var hits: Array[Dictionary] = space.intersect_shape(q, 4)
			for h: Dictionary in hits:
				if h["collider"] is HurtboxComponent:
					hurtbox = h["collider"] as HurtboxComponent
					hit_pos = hurtbox.global_position
					break
			if hurtbox != null:
				break

	# Обновляем 3D-метку прицела: ЗОЛОТО = выбить оружие (рука), КРАСНЫЙ = укол/голова, ГОЛУБОЙ = пусто
	if is_instance_valid(_rapier_reticle) and _rapier_reticle_mat != null:
		_rapier_reticle.global_position = hit_pos
		var col: Color = Color(0.65, 0.90, 1.0)
		var sc: float = 0.75
		if hurtbox != null and hurtbox.owner_actor != player:
			if hurtbox.limb_zone in [&"arm_r", &"arm_l"]:
				col = Color(1.0, 0.85, 0.25)
				sc = 1.45
			else:
				col = Color(1.0, 0.20, 0.22)
				sc = 1.25
		_rapier_reticle_mat.albedo_color = col
		_rapier_reticle_mat.emission = col
		_rapier_reticle.scale = Vector3.ONE * sc

	if hurtbox == null or hurtbox.owner_actor == null or hurtbox.owner_actor == player:
		return
	# Укол срабатывает, когда ты ведёшь прицелом по врагу!
	if _rapier_motion_accum < 0.035:
		return

	var hb_id: int = hurtbox.get_instance_id()
	if _rapier_hit_cooldowns.has(hb_id):
		return
	_rapier_hit_cooldowns[hb_id] = 0.14
	_rapier_motion_accum = 0.0
	_rapier_thrust_anim = 1.0

	var is_weapon_arm: bool = hurtbox.limb_zone in [&"arm_r", &"arm_l"]
	var is_head: bool = hurtbox.limb_zone == &"head"
	var dmg_amt: float = (34.0 if is_head else (24.0 if is_weapon_arm else 22.0)) * _get_effective_damage_mult()

	var dmg: DamageData = DamageData.new()
	dmg.amount = dmg_amt
	dmg.knockback_force = 2.5
	dmg.is_heavy = is_weapon_arm or is_head
	dmg.is_execution = false
	dmg.can_dismember = is_weapon_arm or is_head
	dmg.hit_point = hit_pos
	dmg.hit_normal = hit_normal
	dmg.limb_zone = hurtbox.limb_zone
	dmg.source = player
	hurtbox.receive_hit(dmg)

	_add_rage(0.14)
	_add_weapon_blood(0.24)
	add_movement_impulse(Vector3(0.0, 0.0, 0.07), Vector3(0.08, randf_range(-0.07, 0.07), 0.0))
	player.add_camera_shake(0.16 if is_weapon_arm else 0.08)

	if combat_audio != null:
		if is_weapon_arm:
			combat_audio.play(&"parry_clang", -2.5, 0.10)
			combat_audio.play(&"hit_heavy", -4.0, 0.08)
		else:
			combat_audio.play(&"hit_flesh", -2.5, 0.12)

	if gib_spawner != null:
		if is_weapon_arm:
			gib_spawner.spawn_parry_flash(hit_pos)
		else:
			gib_spawner.spawn_hit_sparks(hit_pos, hit_normal, Color(0.75, 0.05, 0.06), 12)
		gib_spawner.spawn_blood_decal(hit_pos, 0.70)


func _exit_tree() -> void:
	if Engine.time_scale != 1.0:
		Engine.time_scale = 1.0
	if is_instance_valid(_rapier_reticle):
		_rapier_reticle.queue_free()


func try_parry_incoming(damage_data: DamageData) -> bool:
	if not is_perfect_parry_active() or current_weapon == null:
		return false

	_parry_window_timer = 0.0
	player.restore_stamina(parry_restore_stamina)
	player.trigger_hitstop(0.085)
	player.add_camera_shake(0.32)
	player.trigger_screen_flash(Color(1.0, 0.86, 0.42), 0.35)
	add_movement_impulse(Vector3(0.05, 0.06, 0.14), Vector3(0.35, -0.25, 0.25))
	_add_rage(0.32)
	_reduce_all_cooldowns(1.5)
	_push_feedback("ПАРИРОВАНИЕ! КД -1.5с", &"perfect")

	var attacker: Node = damage_data.source
	var is_ranged_arrow: bool = false
	if attacker == null:
		is_ranged_arrow = true
	elif attacker is Node3D:
		var dist: float = player.global_position.distance_to((attacker as Node3D).global_position)
		is_ranged_arrow = dist > 3.8

	if is_ranged_arrow:
		_spawn_reflected_arrow(attacker)
		if combat_audio != null:
			combat_audio.play(&"arrow_deflect", -1.5, 0.06)
			combat_audio.play(&"parry_clang", -4.5, 0.08)
	else:
		if combat_audio != null:
			combat_audio.play(&"parry_clang", -2.0, 0.05)
		if attacker != null and attacker.has_method("on_parried"):
			attacker.call("on_parried", current_weapon.parry_stun_duration)

	var spark_pos: Vector3 = damage_data.hit_point
	if spark_pos == Vector3.ZERO:
		spark_pos = weapon_mount.global_position
	if gib_spawner != null:
		gib_spawner.spawn_parry_flash(spark_pos)

	EventBus.enemy_parried.emit(attacker, spark_pos)
	return true


func _spawn_reflected_arrow(attacker: Node) -> void:
	var root: Node = get_tree().current_scene
	if root == null:
		return
	var origin: Vector3 = player.camera.global_position - player.camera.global_basis.z * 0.7
	var dir: Vector3 = -player.camera.global_basis.z
	if attacker is Node3D and is_instance_valid(attacker):
		var target_pos: Vector3 = (attacker as Node3D).global_position + Vector3(0.0, 1.15, 0.0)
		dir = (target_pos - origin).normalized()

	var arrow: ReflectedArrow = ReflectedArrow.new()
	root.add_child(arrow)
	arrow.launch(origin, dir, 28.0, player, 55.0 * _get_effective_damage_mult())


func _on_hitbox_hit_landed(hurtbox: HurtboxComponent, damage_data: DamageData) -> void:
	var target: Node = hurtbox.owner_actor
	var is_stunned_target: bool = _is_target_stunned(target)

	if is_stunned_target and not damage_data.is_execution:
		# Для БОССА парирование + добивание НЕ ваншотит его, а наносит мощный бонусный рипост-удар!
		if _is_target_boss(target):
			melee_hitbox.set_active(false)
			var riposte_dmg: DamageData = DamageData.new()
			riposte_dmg.amount = current_weapon.light_damage * 2.35 * _get_effective_damage_mult()
			riposte_dmg.knockback_force = current_weapon.knockback_force * 1.4
			riposte_dmg.is_heavy = true
			riposte_dmg.is_execution = true
			riposte_dmg.can_dismember = false
			riposte_dmg.hit_point = damage_data.hit_point
			riposte_dmg.hit_normal = damage_data.hit_normal
			riposte_dmg.limb_zone = hurtbox.limb_zone
			riposte_dmg.source = player
			hurtbox.receive_hit(riposte_dmg)
			# Выводим босса из оглушения после рипоста, чтобы нельзя было бесконечно бить в стан!
			if target.has_method("finish_parry_stun"):
				target.call("finish_parry_stun")
			player.heal_from_execution(14.0, 26.0)
			player.add_camera_shake(0.38)
			player.trigger_hitstop(0.085)
			player.trigger_screen_flash(Color(1.0, 0.72, 0.28), 0.26)
			_add_rage(0.30)
			_add_weapon_blood(0.45)
			if combat_audio != null:
				combat_audio.play(&"hit_heavy", -1.5, 0.06)
				combat_audio.play(&"parry_clang", -4.0, 0.08)
			if gib_spawner != null:
				gib_spawner.spawn_parry_flash(damage_data.hit_point)
			_consume_trophy_durability(damage_data.hit_point, hurtbox)
			return

		# Для обычных врагов — кинематографичная брутальная казнь (рывок, зум FOV, слоу-мо, кровь!)
		melee_hitbox.set_active(false)
		state = CombatState.EXECUTING
		_execution_timer = _execution_duration
		if weapon_trail != null:
			weapon_trail.stop_trail()

		var exec_dmg: DamageData = DamageData.new()
		exec_dmg.amount = current_weapon.execution_damage * _get_effective_damage_mult()
		exec_dmg.knockback_force = current_weapon.knockback_force * 2.2
		exec_dmg.is_heavy = true
		exec_dmg.is_execution = true
		exec_dmg.can_dismember = true
		exec_dmg.hit_point = damage_data.hit_point
		exec_dmg.hit_normal = damage_data.hit_normal
		exec_dmg.limb_zone = hurtbox.limb_zone
		exec_dmg.source = player
		hurtbox.receive_hit(exec_dmg)

		player.apply_lunge_impulse(-player.global_basis.z, 7.5, 0.14)
		player.set_execution_fov_zoom(-14.0)
		player.heal_from_execution(execution_heal_hp, execution_restore_stamina)
		player.add_camera_shake(0.58)
		player.trigger_screen_flash(Color(0.88, 0.06, 0.06), 0.42)
		_trigger_execution_slowmo()
		_add_rage(0.42)
		_add_weapon_blood(0.70)
		if combat_audio != null:
			combat_audio.play(&"execution_crunch", -1.0, 0.06)
		if gib_spawner != null:
			gib_spawner.spawn_hit_sparks(damage_data.hit_point, damage_data.hit_normal, Color(0.85, 0.04, 0.05), 30)
			gib_spawner.spawn_blood_decal(damage_data.hit_point, 1.65)
		EventBus.enemy_dismembered.emit(target, hurtbox.limb_zone, damage_data.hit_point)
		_consume_trophy_durability(damage_data.hit_point, hurtbox)
		return

	# Обычное или тяжёлое попадание
	_add_rage(0.24 if damage_data.is_heavy else 0.14)
	_add_weapon_blood(0.45 if damage_data.is_heavy else 0.26)
	add_movement_impulse(Vector3(0.0, -0.03, 0.08), Vector3(0.18 if damage_data.is_heavy else 0.09, 0.0, 0.0))
	var hitstop_time: float = 0.06 if damage_data.is_heavy else 0.03
	player.trigger_hitstop(hitstop_time)
	player.add_camera_shake(0.32 if damage_data.is_heavy else 0.16)

	if combat_audio != null:
		combat_audio.play(&"hit_heavy" if damage_data.is_heavy else &"hit_flesh", -3.0, 0.1)

	if gib_spawner != null:
		gib_spawner.spawn_hit_sparks(damage_data.hit_point, damage_data.hit_normal)
		gib_spawner.spawn_blood_decal(damage_data.hit_point, 1.05 if damage_data.is_heavy else 0.65)

	if hurtbox.dismemberable and damage_data.can_dismember:
		var sig_bonus: float = 0.35 if _swing_style in [AttackStyle.SIGNATURE_FINISHER, AttackStyle.SWEET_SPOT_HEAVY] else 0.0
		var chance: float = (current_weapon.dismember_chance + dismember_chance_bonus + sig_bonus) * (1.6 if damage_data.is_heavy else 1.0)
		if randf() <= clampf(chance, 0.0, 1.0):
			EventBus.enemy_dismembered.emit(target, hurtbox.limb_zone, damage_data.hit_point)

	_consume_trophy_durability(damage_data.hit_point, hurtbox)


func _trigger_execution_slowmo() -> void:
	Engine.time_scale = 0.24
	get_tree().create_timer(0.16, true, false, true).timeout.connect(func() -> void:
		Engine.time_scale = 1.0
	)


static func _is_fragile_trophy(weapon: WeaponData) -> bool:
	return weapon != null and weapon.id == FALLEN_BLADE.id and not weapon.has_meta(&"expedition_falchion")


func _consume_trophy_durability(hit_pos: Vector3, hurtbox: HurtboxComponent) -> void:
	if not _is_fragile_trophy(current_weapon):
		return
	_trophy_durability -= 1
	if _trophy_durability > 0:
		if _trophy_durability <= 2 and gib_spawner != null:
			# Искры-предупреждение: проклятый клинок на грани разрушения!
			gib_spawner.spawn_hit_sparks(weapon_mount.global_position, Vector3.UP, Color(1.0, 0.85, 0.4), 10)
		return

	# Хрупкий трофейный фальшион эффектно разлетается стальными осколками с бонусным крит-уроном!
	if is_instance_valid(hurtbox):
		var shatter_dmg: DamageData = DamageData.new()
		shatter_dmg.amount = 28.0 * _get_effective_damage_mult()
		shatter_dmg.is_heavy = true
		shatter_dmg.can_dismember = true
		shatter_dmg.hit_point = hit_pos
		shatter_dmg.hit_normal = player.camera.global_basis.z if player != null else Vector3.BACK
		shatter_dmg.limb_zone = hurtbox.limb_zone
		shatter_dmg.source = player
		hurtbox.receive_hit(shatter_dmg)

	if gib_spawner != null and player != null:
		gib_spawner.spawn_weapon_shatter(hit_pos, -player.camera.global_basis.z)
	if combat_audio != null:
		combat_audio.play(&"parry_clang", -1.5, 0.14)
		combat_audio.play(&"hit_heavy", -2.0, 0.10)
	if player != null:
		player.add_camera_shake(0.45)
		player.trigger_screen_flash(Color(1.0, 0.82, 0.45), 0.28)

	melee_hitbox.set_active(false)
	if weapon_trail != null:
		weapon_trail.stop_trail()
	weapons[current_weapon_index] = null
	if _viewmodel_instance != null:
		_viewmodel_instance.queue_free()
		_viewmodel_instance = null
	_vm_blood_mats.clear()
	current_weapon = null
	state = CombatState.IDLE
	for i: int in MAX_WEAPON_SLOTS:
		if weapons[i] != null:
			_apply_equip_immediate(i, true)
			break


func _cache_weapon_blood_materials(root_node: Node3D) -> void:
	_vm_blood_mats.clear()
	for child: Node in root_node.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var lower_name: String = mi.name.to_lower()
		# Кровью покрываются только клинки/бойки/гарды (не кожаные рукояти и древки)
		if "grip" in lower_name or "shaft" in lower_name or "leather" in lower_name:
			continue
		for surf_idx: int in range(mi.mesh.get_surface_count()):
			var base_mat: Material = mi.get_active_material(surf_idx)
			if base_mat is StandardMaterial3D:
				var dup: StandardMaterial3D = (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				mi.set_surface_override_material(surf_idx, dup)
				_vm_blood_mats.append({
					"mat": dup,
					"orig_color": dup.albedo_color,
					"orig_rough": dup.roughness,
				})


func _add_weapon_blood(amount: float) -> void:
	if current_weapon == null:
		return
	var cur: float = float(_weapon_bloodiness.get(current_weapon.id, 0.0))
	_weapon_bloodiness[current_weapon.id] = clampf(cur + amount, 0.0, 1.0)
	_apply_weapon_blood_visual()


func _update_weapon_blood_decay(delta: float) -> void:
	if current_weapon == null:
		return
	var cur: float = float(_weapon_bloodiness.get(current_weapon.id, 0.0))
	if cur <= 0.0:
		return
	_weapon_bloodiness[current_weapon.id] = maxf(0.0, cur - delta * 0.025)
	_apply_weapon_blood_visual()


func _apply_weapon_blood_visual() -> void:
	if current_weapon == null or _vm_blood_mats.is_empty():
		return
	var blood: float = clampf(float(_weapon_bloodiness.get(current_weapon.id, 0.0)), 0.0, 1.0)
	var blood_tint: Color = Color(0.42, 0.035, 0.04, 1.0)
	for entry: Dictionary in _vm_blood_mats:
		var mat: StandardMaterial3D = entry["mat"] as StandardMaterial3D
		if mat == null:
			continue
		var orig_c: Color = entry["orig_color"] as Color
		var orig_r: float = float(entry["orig_rough"])
		mat.albedo_color = orig_c.lerp(blood_tint, blood * 0.72)
		mat.roughness = lerpf(orig_r, 0.18, blood * 0.55)


func _is_target_stunned(target: Node) -> bool:
	if target == null:
		return false
	if target.has_method("is_parry_stunned"):
		return bool(target.call("is_parry_stunned"))
	var stunned_prop: Variant = target.get("is_stunned")
	if stunned_prop is bool:
		return stunned_prop
	return false


func _is_target_boss(target: Node) -> bool:
	if target == null:
		return false
	var d: Variant = target.get("data")
	if d is EnemyData and (d as EnemyData).is_boss:
		return true
	return target.get_class() == &"EmberKing" or target.is_in_group(&"boss")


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
	if mods.has("player_damage_multiplier"):
		damage_multiplier *= float(mods["player_damage_multiplier"])
	if mods.has("player_attack_speed_multiplier"):
		attack_speed_multiplier *= float(mods["player_attack_speed_multiplier"])
	if mods.has("player_parry_window_multiplier"):
		parry_window_multiplier *= float(mods["player_parry_window_multiplier"])
	if mods.has("player_dismember_chance_bonus"):
		dismember_chance_bonus += float(mods["player_dismember_chance_bonus"])


func _ease_out_expo(t: float) -> float:
	if t >= 1.0:
		return 1.0
	return 1.0 - pow(2.0, -10.0 * t)


func _ease_in_out_cubic(t: float) -> float:
	if t < 0.5:
		return 4.0 * t * t * t
	return 1.0 - pow(-2.0 * t + 2.0, 3.0) * 0.5


func _update_viewmodel_pose(delta: float) -> void:
	_idle_time += delta
	_sway_offset = _sway_offset.lerp(Vector2.ZERO, minf(1.0, delta * 9.0))
	_recoil_pos = _recoil_pos.lerp(Vector3.ZERO, minf(1.0, delta * 11.0))
	_recoil_rot = _recoil_rot.lerp(Vector3.ZERO, minf(1.0, delta * 11.0))
	if _draw_timer > 0.0:
		_draw_timer = maxf(0.0, _draw_timer - delta)

	# Дыхание + фигура-восьмёрка при ходьбе
	var breathe_y: float = sin(_idle_time * 2.1) * 0.008
	var breathe_rot: float = cos(_idle_time * 2.1) * 0.015
	var walk_offset: Vector3 = Vector3.ZERO
	var walk_rot: Vector3 = Vector3.ZERO
	if _is_grounded and _move_speed > 0.4:
		var speed_factor: float = clampf(_move_speed / 6.2, 0.0, 1.3)
		_walk_bob_time += delta * (7.5 + speed_factor * 2.5)
		walk_offset = Vector3(
			cos(_walk_bob_time * 0.5) * 0.022 * speed_factor,
			absf(sin(_walk_bob_time * 0.5)) * -0.026 * speed_factor,
			0.0
		)
		walk_rot = Vector3(
			sin(_walk_bob_time) * 0.025 * speed_factor,
			0.0,
			cos(_walk_bob_time * 0.5) * 0.03 * speed_factor - _strafe_input * 0.055
		)

	var is_two_handed: bool = current_weapon != null and current_weapon.id in TWO_HANDED_IDS
	# Для двуручного топора/молота держим чуть правее прицела, чтобы лезвие не перекрывало центр экрана!
	var base_pos: Vector3 = _mount_rest_pos + (Vector3(-0.02, -0.18, -0.06) if is_two_handed else Vector3.ZERO)
	var base_rot: Vector3 = _mount_rest_rot + (Vector3(-0.22, 0.14, 0.14) if is_two_handed else Vector3(-0.20, 0.10, 0.07))

	var target_pos: Vector3 = base_pos + walk_offset + Vector3(_sway_offset.x, _sway_offset.y + breathe_y, 0.0) + _recoil_pos
	var target_rot: Vector3 = base_rot + walk_rot + Vector3(breathe_rot, _sway_offset.x * 1.4, -_sway_offset.x * 1.8) + _recoil_rot

	# Анимация убирания текущего оружия за спину (при подборе нового или переключении слота)
	if _stow_timer > 0.0:
		var sp: float = 1.0 - clampf(_stow_timer / 0.22, 0.0, 1.0)
		var ease_s: float = sp * sp
		target_pos += Vector3(0.32 * ease_s, 0.24 * ease_s, 0.34 * ease_s)
		target_rot += Vector3(0.88 * ease_s, -0.58 * ease_s, -0.52 * ease_s)
	# Анимация доставания нового оружия (из-за спины или с пола в руку)
	elif _draw_timer > 0.0:
		var dt: float = _draw_timer / 0.28
		var ease_d: float = dt * dt
		target_pos += Vector3(0.08 * ease_d, -0.44 * ease_d, 0.14 * ease_d)
		target_rot += Vector3(-0.75 * ease_d, 0.25 * ease_d, -0.3 * ease_d)

	var pos_speed: float = 15.0
	var rot_speed: float = 15.0

	if _throw_anim_timer > 0.0:
		var tp: float = 1.0 - (_throw_anim_timer / 0.24)
		var snap: float = _ease_out_expo(tp)
		target_pos += Vector3(-0.10 * snap, 0.02, -0.28 * snap)
		target_rot = Vector3(-0.55 * snap, 0.08, 0.0)
		pos_speed = 28.0
		rot_speed = 28.0
	elif current_weapon != null:
		match state:
			CombatState.CHARGING:
				var effective_charge: float = current_weapon.heavy_charge_time / maxf(0.4, _get_effective_speed_mult())
				var raw_t: float = clampf(_charge_timer / maxf(0.05, effective_charge), 0.0, 1.0)
				var t: float = _ease_in_out_cubic(raw_t)
				if current_weapon.id == &"rapier":
					target_pos += Vector3(0.05 * t, -0.04 * t, 0.18 * t)
					target_rot = Vector3(lerpf(-0.22, -0.82, t), 0.05 * t, 0.05 * t)
				else:
					target_pos += Vector3(0.10 * t, 0.18 * t, 0.10 * t)
					target_rot = Vector3(lerpf(-0.22, 0.32, t), -0.14 * t, -0.22 * t)
				if _heavy_ready_notified or _sweet_spot_notified:
					target_pos += Vector3(randf_range(-0.009, 0.009), randf_range(-0.009, 0.009), 0.0)
				pos_speed = 11.0
				rot_speed = 11.0
			CombatState.SWINGING:
				var p: float = 1.0 - clampf(_state_timer / maxf(0.01, _swing_duration), 0.0, 1.0)
				# Все углы строго в анатомическом диапазоне (X: -0.95..+0.35, Y: -0.35..+0.35, Z: -0.55..+0.65),
				# чтобы предплечье никогда не заворачивалось локтем в камеру!
				if _swing_style == AttackStyle.DASH_STRIKE:
					# Стремительный выпад из дэша — длинный прокол/рассечение строго вперёд!
					var s: float = _ease_out_expo(clampf(p / 0.65, 0.0, 1.0))
					var ret: float = clampf((p - 0.65) / 0.35, 0.0, 1.0)
					var ext: float = s * (1.0 - ret * 0.45)
					target_pos += Vector3(-0.16 * ext, -0.05 * ext, -0.52 * ext)
					target_rot = Vector3(lerpf(-0.25, -0.92, ext), 0.12 * ext, 0.22 * ext)
				elif _swing_style == AttackStyle.SIGNATURE_FINISHER:
					# Фирменный тайминговый финишёр — резкий рассекающий выпад с доворотом клинка!
					var s: float = _ease_out_expo(clampf(p / 0.56, 0.0, 1.0))
					var follow: float = clampf((p - 0.56) / 0.44, 0.0, 1.0)
					target_pos += Vector3(lerpf(0.18, -0.34, s) + follow * 0.12, lerpf(0.12, -0.14, s), -0.46 * sin(s * PI))
					target_rot = Vector3(lerpf(0.24, -0.90, s), lerpf(-0.26, 0.32, s), lerpf(-0.38, 0.54, s))
				elif _swing_style == AttackStyle.JUMP_SLAM or _swing_style == AttackStyle.SWEET_SPOT_HEAVY:
					# Сокрушительный вертикальный удар в падении или идеальный Sweet Spot сверху-вниз!
					var s: float = _ease_out_expo(clampf(p / 0.58, 0.0, 1.0))
					target_pos += Vector3(lerpf(0.06, -0.14, s), lerpf(0.28, -0.32, s), -0.34 * sin(s * PI))
					target_rot = Vector3(lerpf(0.38, -0.96, s), 0.04, 0.08 * s)
				elif current_weapon.id == &"rapier":
					# 3 разных фехтовальных выпада рапирой (верхний -> нижний финт -> длинный пробой!)
					if p < 0.16:
						var w: float = p / 0.16
						var y_off: float = -0.10 if _last_combo_used == 1 else (0.04 if _last_combo_used == 0 else -0.03)
						target_pos += Vector3(0.05 * w, y_off * w, 0.14 * w)
						target_rot = Vector3(-0.80, 0.06 * (-1.0 if _last_combo_used == 1 else 1.0), 0.06)
					else:
						var s: float = _ease_out_expo((p - 0.16) / 0.84)
						var retract: float = clampf((p - 0.66) / 0.34, 0.0, 1.0)
						var ext: float = s * (1.0 - retract * 0.52)
						var thrust_dist: float = 0.58 if (_swing_is_heavy or _last_combo_used == 2) else 0.42
						var x_bias: float = -0.18 if _last_combo_used == 1 else -0.12
						var y_bias: float = -0.12 if _last_combo_used == 1 else -0.04
						target_pos += Vector3(x_bias * ext, y_bias * ext, -thrust_dist * ext)
						target_rot = Vector3(-0.96, 0.03, 0.12 * (1.0 - ext))
				elif _swing_is_heavy:
					# Тяжёлый рубящий удар сверху-вниз строго лезвием вперёд
					var snap: float = _ease_out_expo(clampf(p / 0.68, 0.0, 1.0))
					var follow: float = clampf((p - 0.68) / 0.32, 0.0, 1.0)
					target_pos += Vector3(lerpf(0.10, -0.18, snap), lerpf(0.18, -0.22, snap), -0.28 * sin(snap * PI))
					target_rot = Vector3(lerpf(0.32, -0.88, snap) + follow * 0.10, lerpf(-0.12, 0.10, snap), lerpf(-0.20, 0.14, snap))
				else:
					# 3 чистых, анатомически правильных удара в комбо (лезвие всегда ведёт удар)
					if _last_combo_used == 0:
						# Удар 1: диагональный рез справа-сверху налево-вниз
						if p < 0.16:
							var w: float = p / 0.16
							target_pos += Vector3(0.12 * w, 0.10 * w, 0.05 * w)
							target_rot = Vector3(lerpf(-0.22, 0.12, w), -0.20 * w, -0.32 * w)
						else:
							var s: float = _ease_out_expo((p - 0.16) / 0.84)
							target_pos += Vector3(lerpf(0.12, -0.36, s), lerpf(0.10, -0.14, s), -0.24 * sin(s * PI))
							target_rot = Vector3(lerpf(0.12, -0.72, s), lerpf(-0.20, 0.32, s), lerpf(-0.32, 0.58, s))
					elif _last_combo_used == 1:
						# Удар 2: обратный диагональный рез слева-снизу направо-вверх
						if p < 0.16:
							var w: float = p / 0.16
							target_pos += Vector3(-0.30 * w, -0.10 * w, 0.04 * w)
							target_rot = Vector3(lerpf(-0.22, -0.45, w), 0.28 * w, 0.52 * w)
						else:
							var s: float = _ease_out_expo((p - 0.16) / 0.84)
							target_pos += Vector3(lerpf(-0.30, 0.18, s), lerpf(-0.10, 0.08, s), -0.22 * sin(s * PI))
							target_rot = Vector3(lerpf(-0.45, -0.55, s), lerpf(0.28, -0.28, s), lerpf(0.52, -0.45, s))
					else:
						# Удар 3: финишёр сверху по центру
						if p < 0.18:
							var w: float = p / 0.18
							target_pos += Vector3(0.02 * w, 0.16 * w, 0.06 * w)
							target_rot = Vector3(lerpf(-0.22, 0.26, w), 0.0, -0.08 * w)
						else:
							var s: float = _ease_out_expo((p - 0.18) / 0.82)
							target_pos += Vector3(-0.14 * s, lerpf(0.16, -0.18, s), -0.26 * sin(s * PI))
							target_rot = Vector3(lerpf(0.26, -0.82, s), 0.08 * s, 0.12 * s)
				pos_speed = 34.0
				rot_speed = 34.0
			CombatState.BLOCKING:
				# Чистая диагональная гарда перед собой
				target_pos = Vector3(-0.08, -0.16, -0.46) + _recoil_pos
				target_rot = Vector3(-0.14, 0.24, 0.68) + _recoil_rot
				pos_speed = 22.0
				rot_speed = 22.0
			CombatState.INSPECTING:
				# Статичный, чистый осмотр оружия на удержание СКМ:
				# предмет и камера зафиксированы, рука естественно уходит за нижний правый край экрана (обрез не виден!).
				var breathe_i: float = sin(_inspect_time * 1.65) * 0.005
				if is_two_handed:
					target_pos = Vector3(0.16, -0.34 + breathe_i, -0.52)
					target_rot = Vector3(-0.24, 0.34, 0.44)
				else:
					target_pos = Vector3(0.14, -0.26 + breathe_i, -0.44)
					target_rot = Vector3(-0.28, 0.38, 0.34)
				pos_speed = 9.0
				rot_speed = 9.0
			CombatState.RAPIER_SLOWMO:
				# Рапира держится в боевой дуэльной стойке у центра прицела и стремительно выбрасывается в укол!
				var real_dt_vm: float = delta / maxf(Engine.time_scale, 0.04)
				var dart: float = sin(_rapier_thrust_anim * PI) * 0.44 + clampf(_rapier_vel.length() * 0.14, 0.0, 0.18)
				target_pos = Vector3(
					0.12 + _rapier_aim.x * 0.24 - dart * 0.20,
					-0.16 + _rapier_aim.y * 0.18 + dart * 0.06,
					-0.58 - dart
				) + _recoil_pos
				target_rot = Vector3(
					-0.96 + _rapier_aim.y * 0.28 - _rapier_vel.y * 0.08,
					-_rapier_aim.x * 0.34 - _rapier_vel.x * 0.10,
					-_rapier_aim.x * 0.30 - _rapier_vel.x * 0.16
				) + _recoil_rot
				weapon_mount.position = weapon_mount.position.lerp(target_pos, minf(1.0, real_dt_vm * 28.0))
				weapon_mount.rotation = weapon_mount.rotation.lerp(target_rot, minf(1.0, real_dt_vm * 28.0))
				return
			CombatState.EXECUTING:
				# Брутальная финальная анимация казни: глубокий добивающий выпад и резкое выдёргивание клинка!
				var ep: float = 1.0 - clampf(_execution_timer / maxf(0.01, _execution_duration), 0.0, 1.0)
				if ep < 0.45:
					var plunge: float = _ease_out_expo(ep / 0.45)
					target_pos += Vector3(-0.22 * plunge, -0.16 * plunge, -0.46 * plunge)
					target_rot = Vector3(lerpf(0.28, -0.95, plunge), 0.16 * plunge, 0.28 * plunge)
				else:
					var rip: float = _ease_in_out_cubic((ep - 0.45) / 0.55)
					target_pos += Vector3(lerpf(-0.22, 0.14, rip), lerpf(-0.16, 0.08, rip), lerpf(-0.46, 0.04, rip))
					target_rot = Vector3(lerpf(-0.95, -0.20, rip), lerpf(0.16, -0.14, rip), lerpf(0.28, -0.18, rip))
				pos_speed = 36.0
				rot_speed = 36.0
			CombatState.RECOVERING:
				target_pos += Vector3(-0.03, -0.05, 0.04)
				target_rot += Vector3(-0.12, 0.04, 0.05)
				pos_speed = 11.0
				rot_speed = 11.0

	weapon_mount.position = weapon_mount.position.lerp(target_pos, minf(1.0, delta * pos_speed))
	weapon_mount.rotation = weapon_mount.rotation.lerp(target_rot, minf(1.0, delta * rot_speed))


func _update_left_gauntlet_pose(delta: float) -> void:
	var is_two_handed: bool = current_weapon != null and current_weapon.id in TWO_HANDED_IDS

	# Правая ведущая рука: на двуручном топоре/молоте держит высоко у навершия (Y=+0.22),
	# на одноручном мече/рапире — по центру рукояти (Y=-0.07).
	if right_gauntlet != null:
		var r_target: Vector3 = Vector3(0.0, 0.22, 0.0) if is_two_handed else Vector3(0.0, -0.07, 0.0)
		right_gauntlet.position = right_gauntlet.position.lerp(r_target, minf(1.0, delta * 24.0))

	if left_gauntlet == null:
		return

	if is_two_handed:
		# Широкий двуручный хват: левая рука держит низ древка (Y=-0.18), правая — верх (Y=+0.22)
		left_gauntlet.visible = true
		var target_pos: Vector3 = Vector3(0.0, -0.18, 0.0)
		var target_rot: Vector3 = Vector3(0.0, 0.0, 0.0)
		left_gauntlet.position = left_gauntlet.position.lerp(target_pos, minf(1.0, delta * 24.0))
		left_gauntlet.rotation = left_gauntlet.rotation.lerp(target_rot, minf(1.0, delta * 24.0))
	elif state == CombatState.BLOCKING:
		# При блоке одноручным оружием левая латная перчатка подпирает гарду / прикрывает стойку
		left_gauntlet.visible = true
		var target_pos: Vector3 = Vector3(-0.08, -0.18, 0.06)
		var target_rot: Vector3 = Vector3(0.18, -0.35, -0.12)
		left_gauntlet.position = left_gauntlet.position.lerp(target_pos, minf(1.0, delta * 22.0))
		left_gauntlet.rotation = left_gauntlet.rotation.lerp(target_rot, minf(1.0, delta * 22.0))
	else:
		# Для одноручного меча / рапиры в обычной стойке левая рука убрана, чтобы не болталась в кадре
		left_gauntlet.visible = false


# --- Система таймингов, ритм-окон и КД способностей оружия ---

func _get_current_signature() -> Dictionary:
	if current_weapon == null:
		return {}
	if WEAPON_SIGNATURES.has(current_weapon.id):
		return WEAPON_SIGNATURES[current_weapon.id] as Dictionary
	return WEAPON_SIGNATURES[&"short_sword"] as Dictionary


func _is_ability_ready(ability_id: StringName) -> bool:
	return float(_ability_cooldowns.get(ability_id, 0.0)) <= 0.001


func _get_ability_cd(ability_id: StringName) -> float:
	return maxf(0.0, float(_ability_cooldowns.get(ability_id, 0.0)))


func _start_ability_cooldown(ability_id: StringName, duration: float) -> void:
	if ability_id == &"" or duration <= 0.0:
		return
	_ability_cooldowns[ability_id] = duration


func _reduce_all_cooldowns(amount: float) -> void:
	if amount <= 0.0:
		return
	var keys: Array = _ability_cooldowns.keys()
	for k: Variant in keys:
		var rem: float = float(_ability_cooldowns[k]) - amount
		if rem <= 0.0:
			_ability_cooldowns.erase(k)
		else:
			_ability_cooldowns[k] = rem


func _push_feedback(text: String, quality: StringName) -> void:
	_feedback_text = text
	_feedback_quality = quality
	_feedback_timer = 0.95
	timing_feedback.emit(text, quality)


func _update_ability_timers(delta: float) -> void:
	var real_dt: float = delta / maxf(Engine.time_scale, 0.04)
	if _feedback_timer > 0.0:
		_feedback_timer = maxf(0.0, _feedback_timer - real_dt)
		if _feedback_timer <= 0.0:
			_feedback_text = ""
			_feedback_quality = &"none"

	# КД способностей тикают в игровом времени (не откатываются бесплатно во время слоу-мо рапиры)
	var keys: Array = _ability_cooldowns.keys()
	for k: Variant in keys:
		var rem: float = float(_ability_cooldowns[k]) - delta
		if rem <= 0.0:
			_ability_cooldowns.erase(k)
		else:
			_ability_cooldowns[k] = rem

	if _rhythm_missed_late_timer > 0.0:
		_rhythm_missed_late_timer = maxf(0.0, _rhythm_missed_late_timer - delta)

	if _rhythm_active:
		_rhythm_elapsed += delta
		if _rhythm_elapsed > _rhythm_max:
			_rhythm_active = false
			_rhythm_locked = false
			_rhythm_missed_late_timer = 0.28


func _arm_rhythm_window_if_applicable() -> void:
	_rhythm_active = false
	_rhythm_locked = false
	if current_weapon == null or _swing_style == AttackStyle.SIGNATURE_FINISHER:
		return
	var sig: Dictionary = _get_current_signature()
	var mode: StringName = sig.get("mode", &"") as StringName
	var should_arm: bool = false
	if mode == &"rhythm_any":
		should_arm = true
	elif mode in [&"rhythm_or_sweet", &"rapier_focus"]:
		var target_step: int = int(sig.get("rhythm_step", 2))
		should_arm = (_combo_step == target_step)
	if not should_arm:
		return

	# Для рапиры ритм-укол активен всегда (он сокращает КД слоу-мо!), для остальных — когда способность готова
	var sig_id: StringName = sig.get("id", &"") as StringName
	if mode != &"rapier_focus" and not _is_ability_ready(sig_id):
		return

	_rhythm_active = true
	_rhythm_elapsed = 0.0
	_rhythm_min = float(sig.get("rhythm_min", 0.12))
	_rhythm_max = float(sig.get("rhythm_max", 0.42))


func _is_rhythm_window_open() -> bool:
	return _rhythm_active and not _rhythm_locked and _rhythm_elapsed >= _rhythm_min and _rhythm_elapsed <= _rhythm_max


func _try_trigger_rhythm_finisher() -> bool:
	if current_weapon == null:
		return false
	var sig: Dictionary = _get_current_signature()
	var sig_id: StringName = sig.get("id", &"") as StringName
	var mode: StringName = sig.get("mode", &"") as StringName

	if mode == &"rapier_focus":
		_rhythm_active = false
		_rhythm_locked = false
		# Идеальный 3-й укол рапиры откатывает КД слоу-мо на 1.5с!
		var prev_cd: float = _get_ability_cd(sig_id)
		if prev_cd > 0.0:
			_ability_cooldowns[sig_id] = maxf(0.0, prev_cd - 1.5)
			if float(_ability_cooldowns[sig_id]) <= 0.001:
				_ability_cooldowns.erase(sig_id)
		_push_feedback("ИДЕАЛЬНО!", &"perfect")
		ability_triggered.emit(&"rapier_rhythm_thrust", true)
		_start_swing(false, AttackStyle.SIGNATURE_FINISHER)
		return true

	if not _is_ability_ready(sig_id):
		_rhythm_active = false
		return false

	_rhythm_active = false
	_rhythm_locked = false
	_start_ability_cooldown(sig_id, float(sig.get("cooldown", 4.5)))
	_push_feedback("ИДЕАЛЬНО!", &"perfect")
	ability_triggered.emit(sig_id, true)
	_start_swing(false, AttackStyle.SIGNATURE_FINISHER)
	return true


func get_ability_hud_snapshot() -> Dictionary:
	var sig: Dictionary = _get_current_signature()
	var sig_id: StringName = sig.get("id", &"") as StringName
	var sig_cd_total: float = float(sig.get("cooldown", 5.0))
	var sig_cd_rem: float = _get_ability_cd(sig_id)
	var dash_cd_rem: float = _get_ability_cd(ABILITY_DASH_STRIKE)
	var jump_cd_rem: float = _get_ability_cd(ABILITY_JUMP_SLAM)

	var dash_window_open: bool = player != null and player.is_dash_strike_window_open() and dash_cd_rem <= 0.001
	var jump_window_open: bool = player != null and player.is_jump_slam_window_open() and jump_cd_rem <= 0.001
	var rhythm_open: bool = _is_rhythm_window_open()
	var is_slowmo: bool = (state == CombatState.RAPIER_SLOWMO)
	var slowmo_ratio: float = clampf(1.0 - (_rapier_slowmo_elapsed / RAPIER_MAX_SLOWMO_DURATION), 0.0, 1.0) if is_slowmo else 0.0

	# Определяем активную полоску тайминга под прицелом (приоритет: слоу-мо -> зарядка -> ритм -> рывок -> прыжок)
	var bar_visible: bool = false
	var bar_mode: StringName = &"none"
	var bar_label: String = ""
	var bar_progress: float = 0.0
	var bar_sweet_min: float = 0.0
	var bar_sweet_max: float = 0.0
	var bar_in_sweet: bool = false
	var bar_overcharged: bool = false
	var bar_on_cd: bool = false

	if is_slowmo:
		bar_visible = true
		bar_mode = &"rapier_focus"
		bar_label = "ФОКУС ДУЭЛЯНТА (ВЕДИ ПРИЦЕЛОМ)"
		bar_progress = slowmo_ratio
		bar_in_sweet = true
	elif state == CombatState.CHARGING and current_weapon != null:
		var effective_charge: float = current_weapon.heavy_charge_time / maxf(0.4, _get_effective_speed_mult())
		var ratio: float = _charge_timer / maxf(0.05, effective_charge)
		bar_visible = true
		bar_mode = &"charge_sweet_spot"
		bar_progress = clampf(ratio / 1.20, 0.0, 1.0)
		if sig.has("sweet_min"):
			var s_min: float = float(sig.get("sweet_min", 0.74))
			var s_max: float = float(sig.get("sweet_max", 1.00))
			bar_sweet_min = clampf(s_min / 1.20, 0.0, 1.0)
			bar_sweet_max = clampf(s_max / 1.20, 0.0, 1.0)
			bar_on_cd = sig_cd_rem > 0.001
			bar_in_sweet = (not bar_on_cd) and ratio >= s_min and ratio <= s_max
			bar_overcharged = ratio > s_max
			if bar_on_cd:
				bar_label = "ЗАРЯД (%s НА КД)" % str(sig.get("name", "")).to_upper()
			elif bar_in_sweet:
				bar_label = "ОТПУСТИ ЛКМ СЕЙЧАС!"
			elif bar_overcharged:
				bar_label = "ПЕРЕДЕРЖКА!"
			else:
				bar_label = "ЗАРЯД — ЛОВИ ЗОЛОТУЮ ЗОНУ"
		else:
			bar_label = "ФОКУС НА КД (%.1fс)" % sig_cd_rem if (current_weapon.id == &"rapier" and sig_cd_rem > 0.001) else "ЗАРЯД УДАРА"
			bar_on_cd = current_weapon.id == &"rapier" and sig_cd_rem > 0.001
	elif _rhythm_active and not _rhythm_locked:
		bar_visible = true
		bar_mode = &"rhythm_window"
		bar_progress = clampf(_rhythm_elapsed / maxf(0.05, _rhythm_max), 0.0, 1.0)
		bar_sweet_min = clampf(_rhythm_min / maxf(0.05, _rhythm_max), 0.0, 1.0)
		bar_sweet_max = 1.0
		bar_in_sweet = rhythm_open
		bar_label = "РИТМ-ОКНО! ЖМИ ЛКМ" if rhythm_open else "ЖДИ РИТМ..."
	elif player != null and (player.is_dash_strike_window_open() or player.is_dash_timing_too_early()) and dash_cd_rem <= 0.001:
		bar_visible = true
		bar_mode = &"dash_window"
		bar_progress = player.get_dash_window_progress()
		bar_sweet_min = 0.45
		bar_sweet_max = 1.0
		bar_in_sweet = dash_window_open
		bar_label = "ВЫХОД ИЗ РЫВКА! ЖМИ ЛКМ" if dash_window_open else "РЫВОК — ЖДИ ОКНО..."
	elif player != null and not player.is_on_floor() and (player.is_jump_slam_window_open() or player.is_jump_timing_too_early()) and jump_cd_rem <= 0.001:
		bar_visible = true
		bar_mode = &"jump_window"
		bar_progress = player.get_jump_window_progress()
		bar_sweet_min = 0.56
		bar_sweet_max = 1.0
		bar_in_sweet = jump_window_open
		bar_label = "ПИК ПРЫЖКА! ЖМИ ЛКМ" if jump_window_open else "ВЗЛЁТ — ЖДИ ПИК..."

	var slots_info: Array[Dictionary] = []
	for i: int in MAX_WEAPON_SLOTS:
		var w: WeaponData = weapons[i] if i < weapons.size() else null
		var extra: String = ""
		if _is_fragile_trophy(w):
			extra = " (%d/%d)" % [_trophy_durability, TROPHY_MAX_DURABILITY]
		slots_info.append({
			"slot": i + 1,
			"equipped": i == current_weapon_index and w != null,
			"empty": w == null,
			"id": w.id if w != null else &"",
			"name": (w.display_name + extra) if w != null else "Пусто",
		})

	var inspect_info: Dictionary = {"active": false}
	if current_weapon != null:
		var cat: String = "Одноручное оружие"
		if current_weapon.id in TWO_HANDED_IDS:
			cat = "Двуручное тяжёлое оружие"
		elif _is_fragile_trophy(current_weapon):
			cat = "Трофейное · Прочность %d / %d" % [_trophy_durability, TROPHY_MAX_DURABILITY]
		elif current_weapon.id == &"rapier":
			cat = "Дуэльное колющее оружие"
		inspect_info = {
			"active": state == CombatState.INSPECTING,
			"name": current_weapon.display_name,
			"category": cat,
			"description": current_weapon.description,
			"signature_name": str(sig.get("name", "Приём")),
			"signature_hint": str(sig.get("hint", "")),
			"signature_cd": sig_cd_total,
			"light_damage": roundf(current_weapon.light_damage * _get_effective_damage_mult()),
			"heavy_damage": roundf(current_weapon.heavy_damage * _get_effective_damage_mult()),
			"execution_damage": roundf(current_weapon.execution_damage * _get_effective_damage_mult()),
			"attack_speed": current_weapon.attack_speed * _get_effective_speed_mult(),
			"reach": current_weapon.reach,
			"dismember_pct": clampf((current_weapon.dismember_chance + dismember_chance_bonus) * 100.0, 0.0, 100.0),
			"parry_window": current_weapon.parry_window * parry_window_multiplier,
			"parry_stun": current_weapon.parry_stun_duration,
			"knockback": current_weapon.knockback_force,
			"stamina_light": current_weapon.light_stamina_cost,
			"stamina_heavy": current_weapon.heavy_stamina_cost,
			"bloodiness": float(_weapon_bloodiness.get(current_weapon.id, 0.0)),
		}

	return {
		"weapon_id": current_weapon.id if current_weapon != null else &"",
		"weapon_name": current_weapon.display_name if current_weapon != null else "",
		"weapon_slots": slots_info,
		"inspect": inspect_info,
		"pickup_prompt": {
			"visible": is_instance_valid(_nearby_pickup_node) and state == CombatState.IDLE and _stow_timer <= 0.0,
			"text": "[E] Поднять %s" % _nearby_pickup_name if not _nearby_pickup_name.is_empty() else "",
			"world_pos": _nearby_pickup_world_pos,
		},
		"signature": {
			"id": sig_id,
			"name": str(sig.get("name", "Приём")),
			"hint": str(sig.get("hint", "")),
			"cooldown_remaining": sig_cd_rem,
			"cooldown_total": sig_cd_total,
			"ready": sig_cd_rem <= 0.001,
			"window_active": rhythm_open or bar_in_sweet and bar_mode == &"charge_sweet_spot",
			"active": is_slowmo,
			"active_ratio": slowmo_ratio,
		},
		"dash_strike": {
			"id": ABILITY_DASH_STRIKE,
			"name": "Рывок-выпад",
			"hint": "Shift → выход → ЛКМ",
			"cooldown_remaining": dash_cd_rem,
			"cooldown_total": CD_DASH_STRIKE,
			"ready": dash_cd_rem <= 0.001,
			"window_active": dash_window_open,
			"active": false,
			"active_ratio": 0.0,
		},
		"jump_slam": {
			"id": ABILITY_JUMP_SLAM,
			"name": "Удар в падении",
			"hint": "Пробел → пик → ЛКМ",
			"cooldown_remaining": jump_cd_rem,
			"cooldown_total": CD_JUMP_SLAM,
			"ready": jump_cd_rem <= 0.001,
			"window_active": jump_window_open,
			"active": false,
			"active_ratio": 0.0,
		},
		"timing_bar": {
			"visible": bar_visible,
			"mode": bar_mode,
			"label": bar_label,
			"progress": bar_progress,
			"sweet_min": bar_sweet_min,
			"sweet_max": bar_sweet_max,
			"in_sweet_spot": bar_in_sweet,
			"overcharged": bar_overcharged,
			"on_cooldown": bar_on_cd,
		},
		"feedback": {
			"text": _feedback_text,
			"quality": _feedback_quality,
			"alpha": clampf(_feedback_timer / 0.35, 0.0, 1.0),
		},
	}
