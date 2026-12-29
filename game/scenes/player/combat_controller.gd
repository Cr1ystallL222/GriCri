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
@onready var left_gauntlet: Node3D = $LeftGauntlet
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
	_sway_offset.x = clampf(_sway_offset.x - mouse_delta.x * 0.0018, -0.055, 0.055)
	_sway_offset.y = clampf(_sway_offset.y + mouse_delta.y * 0.0014, -0.04, 0.04)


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
		if combat_audio != null:
			combat_audio.play(&"charge_ready", -4.5, 0.04)
		player.add_camera_shake(0.08)

	if not Input.is_action_pressed("attack_primary"):
		var is_heavy: bool = _charge_timer >= effective_charge
		_start_swing(is_heavy)


func _start_swing(is_heavy: bool) -> void:
	var stamina_cost: float = current_weapon.heavy_stamina_cost if is_heavy else current_weapon.light_stamina_cost
	if not player.consume_stamina(stamina_cost):
		state = CombatState.IDLE
		return

	_swing_is_heavy = is_heavy
	var speed: float = maxf(0.25, current_weapon.attack_speed * _get_effective_speed_mult())
	_swing_duration = (0.34 if is_heavy else 0.22) / speed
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


func _update_viewmodel_pose(delta: float) -> void:
	_sway_offset = _sway_offset.lerp(Vector2.ZERO, minf(1.0, delta * 10.0))

	var target_pos: Vector3 = _mount_rest_pos + Vector3(_sway_offset.x, _sway_offset.y, 0.0)
	var target_rot: Vector3 = _mount_rest_rot + Vector3(-0.22, 0.12, 0.08)

	if _throw_anim_timer > 0.0:
		target_pos += Vector3(-0.12, 0.06, -0.35)
		target_rot += Vector3(-0.8, 0.0, 0.0)
	elif current_weapon != null:
		match state:
			CombatState.CHARGING:
				var effective_charge: float = current_weapon.heavy_charge_time / maxf(0.4, _get_effective_speed_mult())
				var t: float = clampf(_charge_timer / maxf(0.05, effective_charge), 0.0, 1.0)
				if current_weapon.id == &"rapier":
					target_pos += Vector3(0.04 * t, 0.02 * t, 0.24 * t)
					target_rot = Vector3(-1.35 * t - 0.2, 0.05, 0.0)
				else:
					target_pos += Vector3(0.08 * t, 0.24 * t, 0.12 * t)
					target_rot += Vector3(0.65 * t, -0.15 * t, -0.22 * t)
				# Дрожь полностью заряженного тяжёлого удара
				if _heavy_ready_notified:
					target_pos += Vector3(randf_range(-0.012, 0.012), randf_range(-0.012, 0.012), 0.0)
			CombatState.SWINGING:
				var progress: float = 1.0 - clampf(_state_timer / maxf(0.01, _swing_duration), 0.0, 1.0)
				var arc: float = sin(progress * PI)
				if current_weapon.id == &"rapier":
					var thrust_dist: float = 0.58 if _swing_is_heavy else 0.42
					target_pos += Vector3(-0.18 * arc, 0.04 * arc, -thrust_dist * arc)
					target_rot = Vector3(-1.48, 0.0, 0.12 * (1.0 - arc))
				elif _swing_is_heavy:
					var cleave: float = lerpf(0.55, -1.65, clampf(progress * 1.25, 0.0, 1.0))
					target_pos += Vector3(-0.24 * progress, lerpf(0.2, -0.22, progress), -0.34 * arc)
					target_rot = Vector3(cleave, 0.0, 0.18 * (1.0 - progress))
				else:
					var dir: float = 1.0 if (_combo_step % 2 == 0) else -1.0
					var sweep: float = lerpf(-0.9, 1.0, clampf(progress * 1.2, 0.0, 1.0))
					target_pos += Vector3(-0.38 * dir * sweep * 0.5, -0.06 * arc, -0.26 * arc)
					target_rot = Vector3(-1.05 * arc - 0.35, 0.35 * dir * sweep, 1.05 * dir * sweep)
			CombatState.BLOCKING:
				target_pos = Vector3(-0.08, -0.14, -0.44)
				target_rot = Vector3(-0.2, 0.35, 1.15)
			CombatState.RECOVERING:
				target_pos += Vector3(0.0, -0.06, 0.05)
				target_rot += Vector3(-0.18, 0.0, 0.0)

	var lerp_speed: float = 28.0 if state == CombatState.SWINGING else 14.0
	weapon_mount.position = weapon_mount.position.lerp(target_pos, minf(1.0, delta * lerp_speed))
	weapon_mount.rotation = weapon_mount.rotation.lerp(target_rot, minf(1.0, delta * lerp_speed))


func _update_left_gauntlet_pose(delta: float) -> void:
	if left_gauntlet == null:
		return

	var is_two_handed: bool = current_weapon != null and current_weapon.id in TWO_HANDED_IDS
	# Для одноручного оружия левая рука опущена чуть ниже края экрана, чтобы не мешать обзору
	var target_pos: Vector3 = Vector3(-0.34, -0.56, -0.44) + Vector3(_sway_offset.x * 0.7, _sway_offset.y * 0.7, 0.0)
	var target_rot: Vector3 = Vector3(0.08, -0.15, -0.12)

	if _throw_anim_timer > 0.0:
		target_pos = Vector3(-0.22, -0.34, -0.58)
		target_rot = Vector3(-0.15, -0.2, 0.05)
	elif state == CombatState.BLOCKING:
		target_pos = Vector3(-0.20, -0.28, -0.48)
		target_rot = Vector3(-0.12, -0.35, -0.28)
	elif is_two_handed:
		# Левая латная перчатка обхватывает нижнюю часть древка топора / молота
		target_pos = weapon_mount.position + Vector3(-0.02, -0.26, 0.02)
		target_rot = weapon_mount.rotation + Vector3(0.05, -0.18, 0.0)

	left_gauntlet.position = left_gauntlet.position.lerp(target_pos, minf(1.0, delta * 16.0))
	left_gauntlet.rotation = left_gauntlet.rotation.lerp(target_rot, minf(1.0, delta * 16.0))
