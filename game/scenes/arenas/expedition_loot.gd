extends Node3D

const Profile := preload("res://scenes/ui/expedition_profile.gd")
const Inventory := preload("res://scenes/ui/expedition_inventory.gd")
const Layout := preload("res://scenes/arenas/crypt_route_layout.gd")

class Remains extends Node3D:
	var room: int
	var item: String

var player: PlayerController
var inventory: Inventory
var actors: Node3D
var opened_chests: Dictionary[int, bool] = {}
var _remains: Array[Remains] = []
var _rng := RandomNumberGenerator.new()
var _bone := StandardMaterial3D.new()
var _canvas := StandardMaterial3D.new()
var _brass := StandardMaterial3D.new()


func setup(actor: PlayerController, panel: Inventory, enemies: Node3D, seed_value: int) -> void:
	player = actor
	inventory = panel
	actors = enemies
	_rng.seed = seed_value
	_bone.albedo_color = Color("#ad9d83")
	_bone.roughness = 0.91
	_canvas.albedo_color = Color("#514237")
	_canvas.roughness = 1.0
	_brass.albedo_color = Color("#d4a774")
	_brass.emission_enabled = true
	_brass.emission = Color("#d4a774")
	_brass.emission_energy_multiplier = 0.38
	EventBus.enemy_parried.connect(_on_parry)
	player.combat.ability_triggered.connect(_on_ability)


func register_death(enemy: Node3D, room: int, execution: bool) -> void:
	var at: Vector3 = enemy.global_position
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.35, at + Vector3.DOWN * 5.0, 1)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		at = hit["position"]
	var item: String = "warhammer" if enemy is EmberKing else Profile.LOOT[_rng.randi_range(0, Profile.LOOT.size() - 1)]
	_drop.call_deferred(at, room, item)
	if execution and Profile.count("ashen_heart") > 0:
		_execute_ember.call_deferred(at)


func _drop(at: Vector3, room: int, item: String) -> void:
	var remains := Remains.new()
	remains.name = "LootableRemains"
	remains.room = room
	remains.item = item
	add_child(remains)
	remains.global_position = at + Vector3.UP * 0.033
	remains.rotation.y = _rng.randf_range(-PI, PI)
	var sack := SphereMesh.new()
	sack.radius = 0.22
	sack.height = 0.31
	sack.radial_segments = 8
	sack.rings = 4
	_prop(remains, Vector3(0, 0.14, 0), sack, _canvas).scale = Vector3(1.0, 0.8, 0.75)
	var clasp := BoxMesh.new()
	clasp.size = Vector3(0.115, 0.052, 0.1)
	_prop(remains, Vector3(0, 0.255, 0.018), clasp, _brass)
	for i: int in 3:
		var bone := CylinderMesh.new()
		bone.top_radius = 0.032
		bone.bottom_radius = 0.045
		bone.radial_segments = 6
		bone.height = 0.31 + i * 0.036
		var splinter: MeshInstance3D = _prop(remains,
			Vector3(-0.31 + i * 0.26, 0.048, 0.28 - 0.14 * i), bone, _bone)
		splinter.rotation = Vector3(PI * 0.5, 0.7 - 0.55 * i, 0.05)
	_remains.append(remains)


func update_interaction(room: int, cleared: bool, layout: Layout, footer: String) -> void:
	if player.health_component.is_dead or player.cinematic_locked:
		inventory.set_prompt(footer)
		return
	var use: bool = Input.is_action_just_pressed(&"interact")
	if room in Layout.TREASURY_ROOMS and not opened_chests.has(room):
		var marker: Marker3D = layout.treasury_markers[room]
		if _can_reach(marker.global_position + Vector3.UP * 1.18, 2.85):
			inventory.set_prompt("E  ·  Открыть реликварий")
			if use:
				_open_chest(room, layout)
			return
	var candidate: Remains
	var best: float = 2.55
	if cleared:
		for remains: Remains in _remains:
			if remains.room != room:
				continue
			var target: Vector3 = remains.global_position + Vector3.UP * 0.26
			if _can_reach(target, best):
				best = player.global_position.distance_to(target)
				candidate = remains
	if candidate != null:
		inventory.set_prompt("E  ·  Обыскать останки")
		if use:
			_search(candidate)
	else:
		inventory.set_prompt(footer)


func _open_chest(room: int, layout: Layout) -> void:
	if opened_chests.has(room):
		return
	opened_chests[room] = true
	var lid: Node3D = layout.treasury_lids[room]
	create_tween().tween_property(lid, "rotation:x", 1.28, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var start: int = _rng.randi_range(0, Profile.RELICS.size() - 1)
	for i: int in Profile.RELICS.size():
		var id: String = Profile.RELICS[(start + i) % Profile.RELICS.size()]
		if Profile.give(id):
			inventory.refresh_profile()
			inventory.announce("Реликвия  ·  %s" % Profile.title(id))
			return
	SaveManager.add_souls(45)
	EventBus.souls_changed.emit(GameManager.get_total_souls())
	inventory.announce("Из реликвария получено 45 душ")


func _search(remains: Remains) -> void:
	if not _remains.has(remains):
		return
	var item: String = remains.item
	if not Profile.give(item):
		item = "bone_tonic"
		Profile.give(item)
	_remains.erase(remains)
	remains.queue_free()
	inventory.announce("Добыча  ·  %s" % Profile.title(item))


func _can_reach(point: Vector3, reach: float) -> bool:
	if player.global_position.distance_squared_to(point) > reach * reach:
		return false
	var from: Vector3 = player.global_position + Vector3.UP * 0.92
	return _clear_path(from, point)


func _clear_path(from: Vector3, point: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from, point, 1)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _on_parry(enemy: Node, point: Vector3) -> void:
	if Profile.count("hollow_tooth") > 0 and enemy is BaseEnemy:
		_ricochet.call_deferred(enemy, point)


func _on_ability(id: StringName, perfect: bool) -> void:
	if perfect and id == &"dash_strike" and Profile.count("pilgrim_spark") > 0:
		_dash_wave.call_deferred()


func _execute_ember(at: Vector3) -> void:
	if player.health_component.is_dead:
		return
	player.health_component.heal(12.0)
	_pulse(at, 3.2, 20.0, Color("#ff8b4e"))


func _dash_wave() -> void:
	if not player.health_component.is_dead:
		_pulse(player.global_position, 2.85, 16.0, Color("#efc47e"))


func _ricochet(enemy: BaseEnemy, point: Vector3) -> void:
	if not is_instance_valid(enemy) or player.health_component.is_dead:
		return
	var nearest: BaseEnemy
	var best: float = 25.0
	for child: Node in actors.get_children():
		var victim := child as BaseEnemy
		if not _is_target(victim) or victim == enemy:
			continue
		var aim: Vector3 = victim.global_position + Vector3.UP * 0.66
		var distance: float = aim.distance_squared_to(point)
		if distance < best and _clear_path(point, aim):
			best = distance
			nearest = victim
	if nearest != null:
		var aim: Vector3 = nearest.global_position + Vector3.UP * 0.66
		var trail := BoxMesh.new()
		trail.size = Vector3(0.055, 0.055, sqrt(best))
		var shard: MeshInstance3D = _prop(self, to_local((point + aim) * 0.5), trail, _glow(Color("#c6d9fc")))
		if best > 0.001:
			shard.look_at(aim, Vector3.FORWARD if absf(shard.global_position.direction_to(aim).dot(Vector3.UP)) > 0.99 else Vector3.UP)
		create_tween().tween_callback(shard.queue_free).set_delay(0.18)
		_hit(nearest, 20.0)


func _pulse(at: Vector3, reach: float, amount: float, color: Color) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = reach - 0.17
	torus.outer_radius = reach
	torus.rings = 24
	torus.ring_segments = 6
	var ring: MeshInstance3D = _prop(self, to_local(at + Vector3.UP * 0.15), torus, _glow(color))
	ring.scale = Vector3(0.18, 0.36, 0.18)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(ring, "scale", Vector3(1.0, 0.36, 1.0), 0.28)
	tween.tween_property(ring, "transparency", 1.0, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(ring.queue_free)
	var origin: Vector3 = at + Vector3.UP * 0.5
	for child: Node in actors.get_children():
		var victim := child as BaseEnemy
		if not _is_target(victim):
			continue
		if at.distance_squared_to(victim.global_position) <= reach * reach and _clear_path(origin, victim.global_position + Vector3.UP * 0.55):
			_hit(victim, amount)


func _hit(enemy: BaseEnemy, amount: float) -> void:
	var damage := DamageData.new()
	damage.amount = amount
	damage.source = player
	damage.can_dismember = false
	damage.knockback_force = 0.0
	damage.hit_point = enemy.global_position + Vector3.UP * 0.64
	enemy._health.apply_damage(damage)


static func _is_target(victim: BaseEnemy) -> bool:
	return is_instance_valid(victim) and victim.state not in [BaseEnemy.State.DEAD, BaseEnemy.State.IDLE]


static func _glow(color: Color) -> StandardMaterial3D:
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = color
	return glow


static func _prop(parent: Node3D, at: Vector3, body_mesh: Mesh, surface: Material) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = body_mesh
	item.material_override = surface
	item.position = at
	parent.add_child(item)
	return item
