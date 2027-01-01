class_name ThrownWeapon
extends Node3D

## Брошенное игроком оружие (клавиша Q): вращается в полёте, наносит сокрушительный
## урон и стан при попадании, втыкается в поверхность и может быть подобрано обратно.

const WORLD_MASK: int = 1
const ENEMY_HURTBOX_MASK: int = 64

var weapon_data: WeaponData
var source_player: PlayerController
var combat_controller: CombatController
var velocity: Vector3 = Vector3.ZERO
var damage_multiplier: float = 1.0

var _lodged: bool = false
var _hit_enemy: bool = false
var _age: float = 0.0
var _visual_pivot: Node3D
var _beacon: OmniLight3D


func setup_throw(
	data: WeaponData,
	origin: Vector3,
	direction: Vector3,
	speed: float,
	owner_player: PlayerController,
	controller: CombatController,
	dmg_mult: float
) -> void:
	weapon_data = data
	add_to_group(&"loose_player_weapon")
	source_player = owner_player
	combat_controller = controller
	damage_multiplier = dmg_mult
	global_position = origin
	velocity = direction.normalized() * speed

	_visual_pivot = Node3D.new()
	add_child(_visual_pivot)

	if weapon_data != null and weapon_data.viewmodel_scene != null:
		var inst: Node = weapon_data.viewmodel_scene.instantiate()
		if inst is Node3D:
			_visual_pivot.add_child(inst as Node3D)

	_beacon = OmniLight3D.new()
	_beacon.light_color = Color(1.0, 0.76, 0.35)
	_beacon.light_energy = 1.2
	_beacon.omni_range = 3.2
	add_child(_beacon)

	if not velocity.is_zero_approx():
		var up: Vector3 = Vector3.FORWARD if absf(direction.normalized().dot(Vector3.UP)) > 0.98 else Vector3.UP
		look_at(origin + direction.normalized(), up)


func setup_drop(
	data: WeaponData,
	pos: Vector3,
	owner_player: PlayerController,
	controller: CombatController
) -> void:
	weapon_data = data
	add_to_group(&"loose_player_weapon")
	source_player = owner_player
	combat_controller = controller
	global_position = pos
	_visual_pivot = Node3D.new()
	add_child(_visual_pivot)
	if weapon_data != null and weapon_data.viewmodel_scene != null:
		var inst: Node = weapon_data.viewmodel_scene.instantiate()
		if inst is Node3D:
			_visual_pivot.add_child(inst as Node3D)
			(inst as Node3D).rotation_degrees = Vector3(90.0, randf_range(-40.0, 40.0), 0.0)
	_beacon = OmniLight3D.new()
	_beacon.light_color = Color(1.0, 0.80, 0.38)
	_beacon.light_energy = 1.6
	_beacon.omni_range = 3.6
	add_child(_beacon)
	_lodge(pos)


func _physics_process(delta: float) -> void:
	_age += delta
	if _lodged:
		_check_pickup()
		return

	if _age >= 5.0:
		_lodge(global_position)
		return

	# Вращение брошенного оружия вокруг оси X
	if _visual_pivot != null:
		_visual_pivot.rotate_x(-18.0 * delta)

	var start: Vector3 = global_position
	velocity.y -= 13.5 * delta
	var end: Vector3 = start + velocity * delta

	var mask: int = WORLD_MASK if _hit_enemy else WORLD_MASK | ENEMY_HURTBOX_MASK
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(start, end, mask)
	query.collide_with_areas = true
	query.hit_from_inside = true
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)

	if hit.is_empty():
		global_position = end
		return

	var hit_pos: Vector3 = hit["position"] as Vector3
	var hit_normal: Vector3 = hit["normal"] as Vector3
	var hurtbox: HurtboxComponent = hit["collider"] as HurtboxComponent

	if hurtbox != null:
		_hit_enemy = true
		var is_cursed_trophy: bool = weapon_data != null and weapon_data.id == &"skeleton_blade" and not weapon_data.has_meta(&"expedition_falchion")
		_apply_enemy_hit(hurtbox, hit_pos, hit_normal, is_cursed_trophy)
		if is_cursed_trophy:
			if is_instance_valid(source_player) and source_player.gib_spawner != null:
				source_player.gib_spawner.spawn_weapon_shatter(hit_pos, velocity.normalized())
			queue_free()
			return
		# Отскакивает чуть вверх и падает на землю рядом для подбора
		global_position = hit_pos + hit_normal * 0.25
		velocity = (hit_normal * 2.2) + Vector3(0.0, 2.5, 0.0)
		return

	_lodge(hit_pos + hit_normal * 0.15)


func _apply_enemy_hit(hurtbox: HurtboxComponent, hit_pos: Vector3, hit_normal: Vector3, shatter_crit: bool = false) -> void:
	var dmg: DamageData = DamageData.new()
	var base: float = weapon_data.heavy_damage * (2.0 if shatter_crit else 1.45) if weapon_data != null else 65.0
	dmg.amount = base * damage_multiplier
	dmg.knockback_force = (weapon_data.knockback_force if weapon_data != null else 8.0) * (2.2 if shatter_crit else 1.8)
	dmg.hit_point = hit_pos
	dmg.hit_normal = hit_normal
	dmg.is_heavy = true
	dmg.can_dismember = true
	dmg.source = source_player
	hurtbox.receive_hit(dmg)

	var target := hurtbox.owner_actor as BaseEnemy
	if target != null and not target.data.is_boss:
		target.stagger(1.8 if shatter_crit else 1.4)

	if is_instance_valid(source_player):
		source_player.trigger_hitstop(0.085 if shatter_crit else 0.065)
		source_player.add_camera_shake(0.48 if shatter_crit else 0.35)
		if source_player.combat_audio != null:
			source_player.combat_audio.play(&"hit_heavy", -1.5, 0.08)
			if shatter_crit:
				source_player.combat_audio.play(&"parry_clang", -2.0, 0.12)
		if source_player.gib_spawner != null:
			source_player.gib_spawner.spawn_hit_sparks(hit_pos, hit_normal, Color(0.8, 0.06, 0.06), 22 if shatter_crit else 18)
			source_player.gib_spawner.spawn_blood_decal(hit_pos, 1.25 if shatter_crit else 0.9)


func _lodge(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	_lodged = true
	_age = 0.0
	if not is_in_group(&"dropped_player_weapon"):
		add_to_group(&"dropped_player_weapon")


func _check_pickup() -> void:
	if not is_instance_valid(source_player) or not is_instance_valid(combat_controller):
		queue_free()
		return

	# Яркое мерцающее свечение, чтобы оружие было отлично видно в тёмной крипте
	if _beacon != null:
		_beacon.light_energy = 1.35 + 0.85 * sin(_age * 5.2)
