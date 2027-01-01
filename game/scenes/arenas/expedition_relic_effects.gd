extends Node3D

signal relic_activated(id: String)

const Catalog := preload("res://data/relics/relic_catalog.gd")
const Profile := preload("res://scenes/ui/expedition_profile.gd")
const Trigger := Catalog.Trigger
const Effect := Catalog.Effect
const SLOW_MULTIPLIER: float = 0.55
const BOSS_SLOW_MULTIPLIER: float = 0.82
const HASTE_MULTIPLIER: float = 1.28

var player: PlayerController
var actors: Node3D
var _clock: float
var _haste_until: float
var _haste_on: bool
var _was_dashing: bool
var _applying_damage: bool
var _cooldown: Dictionary[String, float] = {}
var _effect_lock: Dictionary[int, float] = {}
var _slowed: Dictionary[int, float] = {}


func setup(actor: PlayerController, enemies: Node3D) -> void:
	player = actor
	actors = enemies
	EventBus.enemy_parried.connect(_on_parry)
	EventBus.enemy_dismembered.connect(_on_dismember)
	player.combat.ability_triggered.connect(_on_ability)
	player.health_component.damaged.connect(_on_player_damaged)


func register_death(enemy: Node3D, at: Vector3, execution: bool) -> void:
	# Damage from relics can finish a target, but cannot trigger another relic kill chain.
	if not _applying_damage:
		_queue(Trigger.EXECUTION if execution else Trigger.KILL, at, enemy.get_instance_id())


func _physics_process(delta: float) -> void:
	_clock += delta
	if _haste_on and _clock >= _haste_until:
		player.move_speed_multiplier /= HASTE_MULTIPLIER
		_haste_on = false
	for id: int in _slowed.keys():
		if _clock < _slowed[id]:
			continue
		var victim := instance_from_id(id) as BaseEnemy
		if is_instance_valid(victim):
			victim.move_speed_multiplier /= _slow_multiplier(victim)
		_slowed.erase(id)
	var dashing: bool = player.is_dashing()
	if dashing and not _was_dashing and not player.health_component.is_dead:
		var at: Vector3 = player.global_position
		if not _targets(at, 6.0).is_empty():
			_queue(Trigger.DASH, at)
	_was_dashing = dashing


func _on_parry(enemy: Node, point: Vector3) -> void:
	if enemy is BaseEnemy and enemy.get_parent() == actors:
		_queue(Trigger.PARRY, point, enemy.get_instance_id())


func _on_dismember(enemy: Node, _limb: StringName, point: Vector3) -> void:
	if enemy is BaseEnemy and enemy.get_parent() == actors:
		_queue(Trigger.DISMEMBER, point, enemy.get_instance_id())


func _on_player_damaged(damage: DamageData) -> void:
	var remaining: float = player.health_component.current_hp
	if remaining <= 0.0:
		return
	var threshold: float = player.health_component.max_hp * 0.30
	if remaining < threshold and remaining + damage.amount >= threshold:
		_queue(Trigger.CRISIS, player.global_position)
	_queue(Trigger.HURT, player.global_position)


func _on_ability(id: StringName, perfect: bool) -> void:
	if not perfect:
		return
	var at: Vector3 = player.global_position
	match id:
		&"dash_strike": _queue(Trigger.DASH_STRIKE, at)
		&"jump_slam": _queue(Trigger.JUMP_SLAM, at)
		_:
			if String(id).begins_with("sig_"):
				_queue(Trigger.SIGNATURE, at)


func _queue(trigger: int, at: Vector3, source: int = 0) -> void:
	# Finish the original hit before applying a second hit or changing a physics body.
	_activate.call_deferred(trigger, at, source)


func _activate(trigger: int, at: Vector3, source: int) -> void:
	if player.health_component.is_dead or player.cinematic_locked:
		return
	for effect_key: String in Catalog.EFFECT_KEYS:
		var id: String = "%s_%s" % [Catalog.TRIGGER_KEYS[trigger], effect_key]
		if Profile.count(id) == 0:
			continue
		var relic: Dictionary = Catalog.entries[id]
		var effect: int = relic["effect"]
		if _clock < _cooldown.get(id, 0.0) or _clock < _effect_lock.get(effect, 0.0):
			continue
		if _apply(effect, float(relic["power"]), at, source):
			_cooldown[id] = _clock + float(relic["cooldown"])
			_effect_lock[effect] = _clock + 1.4
			relic_activated.emit(id)
	_apply_legacy(trigger, at, source)


func _apply_legacy(trigger: int, at: Vector3, source: int) -> void:
	match trigger:
		Trigger.EXECUTION:
			if Profile.count("ashen_heart") > 0:
				player.health_component.heal(12.0)
				_pulse(at, 3.2, 20.0, Color("#ff8b4e"))
				relic_activated.emit("ashen_heart")
		Trigger.PARRY:
			if Profile.count("hollow_tooth") > 0 and _shard(at, source, 20.0):
				relic_activated.emit("hollow_tooth")
		Trigger.DASH_STRIKE:
			if Profile.count("pilgrim_spark") > 0 and _pulse(at, 2.85, 16.0, Color("#efc47e")):
				relic_activated.emit("pilgrim_spark")


func _apply(effect: int, power: float, at: Vector3, source: int) -> bool:
	match effect:
		Effect.HEAL:
			if player.health_component.current_hp >= player.health_component.max_hp:
				return false
			player.health_component.heal(power)
		Effect.STAMINA:
			if player.current_stamina >= player.max_stamina:
				return false
			player.restore_stamina(power)
		Effect.PULSE:
			return _pulse(at, 3.0, power, Color("#eb8c58"))
		Effect.SHARD:
			return _shard(at, source, power)
		Effect.SLOW:
			return _frost(at, power)
		Effect.STUN:
			for victim: BaseEnemy in _targets(at, 4.0):
				if not victim.data.is_boss and victim.state != BaseEnemy.State.STUNNED:
					victim.stagger(power)
					_ring(victim.global_position, 0.92, Color("#d6b7ef"), 0.32)
					return true
			return false
		Effect.HASTE:
			if not _haste_on:
				player.move_speed_multiplier *= HASTE_MULTIPLIER
				_haste_on = true
			_haste_until = maxf(_haste_until, _clock + power)
		Effect.RAGE:
			if player.combat.rage >= 1.0:
				return false
			player.combat._add_rage(power * 0.01)
		Effect.COOLDOWN:
			if player.combat._ability_cooldowns.is_empty():
				return false
			player.combat._reduce_all_cooldowns(power)
		Effect.TRAP:
			_ring(at, 2.0, Color("#b5c77a"), 1.0)
			create_tween().tween_callback(_detonate.bind(at, power)).set_delay(1.0)
	return true


func _detonate(at: Vector3, power: float) -> void:
	if not player.health_component.is_dead and not player.cinematic_locked:
		_pulse(at, 2.0, power, Color("#dce89c"))


static func _slow_multiplier(victim: BaseEnemy) -> float:
	return BOSS_SLOW_MULTIPLIER if victim.data.is_boss else SLOW_MULTIPLIER


func _frost(at: Vector3, duration: float) -> bool:
	var nearby: Array[BaseEnemy] = _targets(at, 4.0)
	for i: int in mini(nearby.size(), 2):
		var victim: BaseEnemy = nearby[i]
		var id: int = victim.get_instance_id()
		if not _slowed.has(id):
			victim.move_speed_multiplier *= _slow_multiplier(victim)
		_slowed[id] = maxf(_slowed.get(id, 0.0), _clock + duration)
		_ring(victim.global_position, 0.75, Color("#91d8ee"), 0.44)
	return not nearby.is_empty()


func _targets(at: Vector3, reach: float, excluded: int = 0) -> Array[BaseEnemy]:
	var result: Array[BaseEnemy] = []
	var origin: Vector3 = at + Vector3.UP * 0.3
	for child: Node in actors.get_children():
		var victim := child as BaseEnemy
		if victim == null or victim.get_instance_id() == excluded or victim.target != player:
			continue
		if victim.state in [BaseEnemy.State.DEAD, BaseEnemy.State.EMERGING]:
			continue
		if at.distance_squared_to(victim.global_position) > reach * reach:
			continue
		var ray := PhysicsRayQueryParameters3D.create(origin, victim.global_position + Vector3.UP * 0.62, 1)
		if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			result.append(victim)
	result.sort_custom(func(a: BaseEnemy, b: BaseEnemy) -> bool:
		return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
	return result


func _shard(at: Vector3, excluded: int, power: float) -> bool:
	var nearby: Array[BaseEnemy] = _targets(at, 5.0, excluded)
	if nearby.is_empty():
		return false
	var victim: BaseEnemy = nearby[0]
	var aim: Vector3 = victim.global_position + Vector3.UP * 0.62
	var origin: Vector3 = at + Vector3.UP * 0.3
	var trail := BoxMesh.new()
	trail.size = Vector3(0.055, 0.055, aim.distance_to(origin))
	var shard: MeshInstance3D = _prop(to_local((origin + aim) * 0.5), trail, Color("#c6d9fc"))
	if trail.size.z > 0.001:
		var direction: Vector3 = origin.direction_to(aim)
		shard.look_at(aim, Vector3.FORWARD if absf(direction.y) > 0.99 else Vector3.UP)
	create_tween().tween_callback(shard.queue_free).set_delay(0.18)
	_hit(victim, power)
	return true


func _pulse(at: Vector3, reach: float, amount: float, color: Color) -> bool:
	var nearby: Array[BaseEnemy] = _targets(at, reach)
	if nearby.is_empty():
		return false
	_ring(at, reach, color, 0.30)
	for victim: BaseEnemy in nearby:
		_hit(victim, amount)
	return true


func _ring(at: Vector3, reach: float, color: Color, duration: float) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = reach - 0.12
	torus.outer_radius = reach
	torus.rings = 24
	torus.ring_segments = 6
	var ground := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.35, at + Vector3.DOWN * 4.0, 1)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ground)
	var center: Vector3 = hit.get("position", at)
	var ring: MeshInstance3D = _prop(to_local(center + Vector3.UP * 0.13), torus, color)
	var delay: bool = duration >= 1.0
	ring.scale = Vector3(1.0, 0.24, 1.0) if delay else Vector3(0.22, 0.24, 0.22)
	var tween := create_tween().set_parallel(true)
	if not delay:
		tween.tween_property(ring, "scale", Vector3(1.0, 0.24, 1.0), duration)
	tween.tween_property(ring, "transparency", 1.0, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(ring.queue_free)


func _hit(enemy: BaseEnemy, amount: float) -> void:
	var damage := DamageData.new()
	damage.amount = amount
	damage.source = player
	damage.is_heavy = true
	damage.can_dismember = false
	damage.knockback_force = 0.0
	damage.hit_point = enemy.global_position + Vector3.UP * 0.64
	_applying_damage = true
	enemy._health.apply_damage(damage)
	_applying_damage = false


func _prop(at: Vector3, shape: Mesh, color: Color) -> MeshInstance3D:
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = color
	var item := MeshInstance3D.new()
	item.mesh = shape
	item.material_override = glow
	item.position = at
	add_child(item)
	return item
