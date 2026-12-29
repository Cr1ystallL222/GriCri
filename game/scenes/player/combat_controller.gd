class_name CombatController
extends Node3D

## Управляет 4 видами оружия, перчатками, шлейфом ударов, зарядом тяжёлой атаки,
## шкалой ярости (Rage/Momentum), парированием (в т.ч. стрел лучников), казнями и метанием оружия (Q).

enum CombatState {
	IDLE,
	CHARGING,
	SWINGING,
	RECOVERING,
	BLOCKING,
}

const FALLEN_BLADE: WeaponData = preload("res://data/weapons/skeleton_blade.tres")
const BLADE_PICKUP_RANGE: float = 3.4
const BLADE_PICKUP_WORLD_MASK: int = 1
const TWO_HANDED_IDS: Array[StringName] = [&"greataxe", &"warhammer"]

@export var weapons: Array[WeaponData] = []
@export var execution_heal_hp: float = 20.0
@export var execution_restore_stamina: float = 30.0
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
var _swing_duration: float = 0.25
var _sway_offset: Vector2 = Vector2.ZERO
var _draw_timer: float = 0.0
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
	_apply_existing_run_modifiers()

	if weapons.is_empty():
		var default_paths: Array[String] = [
			"res://data/weapons/short_sword.tres",
			"res://data/weapons/greataxe.tres",
			"res://data/weapons/rapier.tres",
			"res://data/weapons/warhammer.tres",
		]
		for path: String in default_paths:
			if ResourceLoader.exists(path):
				var weapon_res: WeaponData = load(path) as WeaponData
				if weapon_res != null:
					weapons.append(weapon_res)

	if not weapons.is_empty():
		equip_weapon(0, false)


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
	if index < 0 or index >= weapons.size():
		return
	if state == CombatState.SWINGING:
		return

	current_weapon_index = index
	current_weapon = weapons[index]

	if _viewmodel_instance != null:
		_viewmodel_instance.queue_free()
		_viewmodel_instance = null

	if current_weapon != null and current_weapon.viewmodel_scene != null:
		var inst: Node = current_weapon.viewmodel_scene.instantiate()
		if inst is Node3D:
			_viewmodel_instance = inst as Node3D
			weapon_mount.add_child(_viewmodel_instance)

	_update_hitbox_reach()
	_draw_timer = 0.28
	if play_sfx and combat_audio != null:
		combat_audio.play(&"weapon_draw", -6.0, 0.06)
	EventBus.weapon_changed.emit(current_weapon)


func cycle_weapon(direction: int) -> void:
	if weapons.size() <= 1:
		return
	var next_idx: int = posmod(current_weapon_index + direction, weapons.size())
	equip_weapon(next_idx)


func recover_thrown_weapon(data: WeaponData) -> void:
	if data == null:
		return
	if not weapons.has(data):
		weapons.append(data)
	if combat_audio != null:
		combat_audio.play(&"weapon_draw", -4.0, 0.05)
	if current_weapon == null:
		equip_weapon(weapons.size() - 1, false)


func _physics_process(_delta: float) -> void:
	if Input.is_action_just_pressed("interact") and state == CombatState.IDLE:
		_try_pickup_fallen_enemy_weapon()


func _try_pickup_fallen_enemy_weapon() -> void:
	var arena: Node = get_tree().current_scene
	if arena == null or not is_instance_valid(player) or player.health_component.is_dead:
		return

	var player_pos: Vector3 = player.global_position + Vector3.UP * 0.9
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var best_body: RigidBody3D
	var best_dist: float = BLADE_PICKUP_RANGE * BLADE_PICKUP_RANGE
	for drop: Node in get_tree().get_nodes_in_group(&"fallen_skeleton_blade"):
		var body: RigidBody3D = drop as RigidBody3D
		if body == null or body.is_queued_for_deletion() or not arena.is_ancestor_of(body):
			continue
		var distance: float = player_pos.distance_squared_to(body.global_position)
		if distance >= best_dist:
			continue
		var sight := PhysicsRayQueryParameters3D.create(player_pos, body.global_position, BLADE_PICKUP_WORLD_MASK)
		if not space.intersect_ray(sight).is_empty():
			continue
		best_body = body
		best_dist = distance
	if best_body == null:
		return

	var trophy_index: int = -1
	for i: int in weapons.size():
		if weapons[i] != null and weapons[i].id == FALLEN_BLADE.id:
			trophy_index = i
			break
	if trophy_index < 0:
		weapons.append(FALLEN_BLADE)
		trophy_index = weapons.size() - 1

	best_body.queue_free()
	equip_weapon(trophy_index, true)
	player.trigger_screen_flash(Color(0.95, 0.85, 0.55), 0.16)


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


func _update_hitbox_reach() -> void:
	if current_weapon == null or melee_shape == null:
		return
	if melee_shape.shape is BoxShape3D:
		var box: BoxShape3D = melee_shape.shape as BoxShape3D
		var reach: float = maxf(1.4, current_weapon.reach)
		box.size = Vector3(1.15, 0.95, reach)
		melee_hitbox.position = Vector3(0.0, 0.0, -reach * 0.55)
	if trail_tip != null:
		var tip_y: float = 1.05 if current_weapon.id in [&"rapier", &"greataxe", &"warhammer"] else 0.90
		trail_tip.position = Vector3(0.0, tip_y, 0.0)


func _process(delta: float) -> void:
	if player == null:
		return

	_update_rage(delta)
	_handle_weapon_switch_input()

	if _throw_anim_timer > 0.0:
		_throw_anim_timer = maxf(0.0, _throw_anim_timer - delta)

	if _combo_reset_timer > 0.0:
		_combo_reset_timer -= delta
		if _combo_reset_timer <= 0.0:
			_combo_step = 0

	if _parry_window_timer > 0.0:
		_parry_window_timer = maxf(0.0, _parry_window_timer - delta)

	var throw_down: bool = Input.is_physical_key_pressed(KEY_Q)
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
					_state_timer -= delta
					if _state_timer <= 0.0:
						state = CombatState.IDLE
				CombatState.BLOCKING:
					if not Input.is_action_pressed("block_parry"):
						state = CombatState.IDLE
						_parry_window_timer = 0.0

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
	elif Input.is_action_just_pressed("weapon_3"):
		equip_weapon(2)
	elif Input.is_action_just_pressed("weapon_4"):
		equip_weapon(3)


func _process_idle_input() -> void:
	if Input.is_action_just_pressed("block_parry"):
		state = CombatState.BLOCKING
		_parry_window_timer = current_weapon.parry_window * parry_window_multiplier
		return

	if Input.is_action_just_pressed("attack_primary"):
		state = CombatState.CHARGING
		_charge_timer = 0.0
		_heavy_ready_notified = false


func _process_charging(delta: float) -> void:
	if Input.is_action_just_pressed("block_parry"):
		state = CombatState.BLOCKING
		_parry_window_timer = current_weapon.parry_window * parry_window_multiplier
		return

	_charge_timer += delta
	var effective_charge: float = current_weapon.heavy_charge_time / maxf(0.4, _get_effective_speed_mult())
	if not _heavy_ready_notified and _charge_timer >= effective_charge:
		_heavy_ready_notified = true
		player.add_camera_shake(0.06)

	if not Input.is_action_pressed("attack_primary"):
		var is_heavy: bool = _charge_timer >= effective_charge
		_start_swing(is_heavy)


func _start_swing(is_heavy: bool) -> void:
	var stamina_cost: float = current_weapon.heavy_stamina_cost if is_heavy else current_weapon.light_stamina_cost
	if not player.consume_stamina(stamina_cost):
		state = CombatState.IDLE
		return

	_swing_is_heavy = is_heavy
	_last_combo_used = _combo_step
	var speed: float = maxf(0.25, current_weapon.attack_speed * _get_effective_speed_mult())
	_swing_duration = (0.38 if is_heavy else 0.26) / speed
	_state_timer = _swing_duration
	state = CombatState.SWINGING

	var base_dmg: float = current_weapon.heavy_damage if is_heavy else current_weapon.light_damage
	var dmg: DamageData = DamageData.new()
	dmg.amount = base_dmg * _get_effective_damage_mult()
	dmg.knockback_force = current_weapon.knockback_force * (1.55 if is_heavy else 1.0)
	dmg.is_heavy = is_heavy
	dmg.is_execution = false
	dmg.can_dismember = true
	dmg.source = player
	melee_hitbox.damage_data = dmg
	melee_hitbox.set_active(true)

	if weapon_trail != null:
		var trail_col: Color = Color(0.95, 0.16, 0.12, 0.85) if is_heavy else Color(0.86, 0.9, 1.0, 0.68)
		if rage >= 0.6:
			trail_col = Color(1.0, 0.24, 0.14, 0.88)
		weapon_trail.start_trail(trail_col)

	if combat_audio != null:
		combat_audio.play(&"swing_heavy" if is_heavy else &"swing_light", -5.0, 0.1)

	player.add_camera_shake(0.14 if is_heavy else 0.05)


func _process_swinging(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		melee_hitbox.set_active(false)
		if weapon_trail != null:
			weapon_trail.stop_trail()
		var speed: float = maxf(0.25, current_weapon.attack_speed * _get_effective_speed_mult())
		_state_timer = (0.28 if _swing_is_heavy else 0.14) / speed
		state = CombatState.RECOVERING
		_combo_step = (_combo_step + 1) % 3
		_combo_reset_timer = 1.05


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

	# Убираем брошенное оружие из инвентаря до подбора и переключаемся на следующее
	weapons.remove_at(current_weapon_index)
	if _viewmodel_instance != null:
		_viewmodel_instance.queue_free()
		_viewmodel_instance = null
	current_weapon = null

	if not weapons.is_empty():
		var next_idx: int = mini(current_weapon_index, weapons.size() - 1)
		equip_weapon(next_idx, false)


func is_perfect_parry_active() -> bool:
	return state == CombatState.BLOCKING and _parry_window_timer > 0.0


func is_blocking() -> bool:
	return state == CombatState.BLOCKING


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
		gib_spawner.spawn_hit_sparks(spark_pos, Vector3.UP, Color(1.0, 0.88, 0.4), 18)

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
		var exec_dmg: DamageData = DamageData.new()
		exec_dmg.amount = current_weapon.execution_damage * _get_effective_damage_mult()
		exec_dmg.knockback_force = current_weapon.knockback_force * 2.0
		exec_dmg.is_heavy = true
		exec_dmg.is_execution = true
		exec_dmg.can_dismember = true
		exec_dmg.hit_point = damage_data.hit_point
		exec_dmg.hit_normal = damage_data.hit_normal
		exec_dmg.limb_zone = hurtbox.limb_zone
		exec_dmg.source = player
		hurtbox.receive_hit(exec_dmg)

		player.heal_from_execution(execution_heal_hp, execution_restore_stamina)
		player.trigger_hitstop(0.095)
		player.add_camera_shake(0.5)
		player.trigger_screen_flash(Color(0.85, 0.08, 0.08), 0.32)
		_add_rage(0.38)
		if combat_audio != null:
			combat_audio.play(&"execution_crunch", -1.5, 0.06)
		EventBus.enemy_dismembered.emit(target, hurtbox.limb_zone, damage_data.hit_point)
		return

	# Обычное или тяжёлое попадание
	_add_rage(0.24 if damage_data.is_heavy else 0.14)
	add_movement_impulse(Vector3(0.0, -0.03, 0.08), Vector3(0.18 if damage_data.is_heavy else 0.09, 0.0, 0.0))
	var hitstop_time: float = 0.06 if damage_data.is_heavy else 0.03
	player.trigger_hitstop(hitstop_time)
	player.add_camera_shake(0.32 if damage_data.is_heavy else 0.16)

	if combat_audio != null:
		combat_audio.play(&"hit_heavy" if damage_data.is_heavy else &"hit_flesh", -3.0, 0.1)

	if gib_spawner != null:
		gib_spawner.spawn_hit_sparks(damage_data.hit_point, damage_data.hit_normal)

	if hurtbox.dismemberable and damage_data.can_dismember:
		var chance: float = (current_weapon.dismember_chance + dismember_chance_bonus) * (1.6 if damage_data.is_heavy else 1.0)
		if randf() <= clampf(chance, 0.0, 1.0):
			EventBus.enemy_dismembered.emit(target, hurtbox.limb_zone, damage_data.hit_point)


func _is_target_stunned(target: Node) -> bool:
	if target == null:
		return false
	if target.has_method("is_parry_stunned"):
		return bool(target.call("is_parry_stunned"))
	var stunned_prop: Variant = target.get("is_stunned")
	if stunned_prop is bool:
		return stunned_prop
	return false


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

	# Анимация доставания оружия снизу
	if _draw_timer > 0.0:
		var dt: float = _draw_timer / 0.28
		var ease_d: float = dt * dt
		target_pos += Vector3(0.06 * ease_d, -0.42 * ease_d, 0.12 * ease_d)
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
				if _heavy_ready_notified:
					target_pos += Vector3(randf_range(-0.009, 0.009), randf_range(-0.009, 0.009), 0.0)
				pos_speed = 11.0
				rot_speed = 11.0
			CombatState.SWINGING:
				var p: float = 1.0 - clampf(_state_timer / maxf(0.01, _swing_duration), 0.0, 1.0)
				# Все углы строго в анатомическом диапазоне (X: -0.95..+0.35, Y: -0.35..+0.35, Z: -0.55..+0.65),
				# чтобы предплечье никогда не заворачивалось локтем в камеру!
				if current_weapon.id == &"rapier":
					if p < 0.18:
						var w: float = p / 0.18
						target_pos += Vector3(0.04 * w, -0.04 * w, 0.12 * w)
						target_rot = Vector3(-0.78, 0.04, 0.05)
					else:
						var s: float = _ease_out_expo((p - 0.18) / 0.82)
						var retract: float = clampf((p - 0.68) / 0.32, 0.0, 1.0)
						var ext: float = s * (1.0 - retract * 0.5)
						var thrust_dist: float = 0.52 if _swing_is_heavy else 0.40
						target_pos += Vector3(-0.14 * ext, -0.06 * ext, -thrust_dist * ext)
						target_rot = Vector3(-0.96, 0.02, 0.08 * (1.0 - ext))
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
