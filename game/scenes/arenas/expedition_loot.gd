extends Node3D

const Catalog := preload("res://data/relics/relic_catalog.gd")
const RelicDisplay := preload("res://scenes/arenas/expedition_relic_display.gd")
const RelicEffects := preload("res://scenes/arenas/expedition_relic_effects.gd")
const Controls := preload("res://scenes/ui/expedition_controls.gd")
const Profile := preload("res://scenes/ui/expedition_profile.gd")
const Inventory := preload("res://scenes/ui/expedition_inventory.gd")
const LootModel := preload("res://scenes/arenas/expedition_loot_model.gd")
const Layout := preload("res://scenes/arenas/crypt_route_layout.gd")
const CHEST_OPEN := preload("res://assets/audio/relics/chest_open.wav")
const RELIC_REVEAL := preload("res://assets/audio/relics/relic_reveal.wav")
const DUPLICATE_SOULS: int = 5
const ENEMY_DROPS := {
	&"skeleton_swordsman": ["skeleton_blade", "bone_tonic", "bone_tonic"],
	&"skeleton_archer": ["copper_ring", "pilgrim_coat", "bone_tonic"],
	&"skeleton_dragger": ["skeleton_blade", "warden_mail", "bone_tonic"],
	&"penitent_hunter": ["rapier", "pilgrim_coat", "bone_tonic"],
	&"silence_executioner": ["greataxe", "warden_mail", "bone_tonic"],
	&"mute_bell_warden": ["warhammer", "iron_signet", "bone_tonic"],
}
const RELIC_PICKUP := preload("res://assets/audio/relics/relic_pickup.wav")

class Remains extends Node3D:
	var room: int
	var item: String

var player: PlayerController
var inventory: Inventory
var _effects: RelicEffects
var opened_chests: Dictionary[int, bool] = {}
var claimed_chests: Dictionary[int, bool] = {}
var _revealed_relics: Dictionary[int, RelicDisplay] = {}
var _remains: Array[Remains] = []
var _rng := RandomNumberGenerator.new()
var _bone := StandardMaterial3D.new()


func setup(actor: PlayerController, panel: Inventory, enemies: Node3D, seed_value: int) -> void:
	player = actor
	inventory = panel
	_rng.seed = seed_value
	_bone.albedo_color = Color("#ad9d83")
	_bone.roughness = 0.91
	_effects = RelicEffects.new()
	add_child(_effects)
	_effects.setup(actor, enemies)
	_effects.relic_activated.connect(inventory.notify_relic_activation)


func register_death(enemy: Node3D, room: int, execution: bool) -> void:
	var at: Vector3 = enemy.global_position
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.35, at + Vector3.DOWN * 5.0, 1)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		at = hit["position"]
	var item: String = _corpse_reward(enemy as BaseEnemy, room)
	_drop.call_deferred(at, room, item)
	_effects.register_death(enemy, at, execution)


func _corpse_reward(enemy: BaseEnemy, room: int) -> String:
	if enemy is EmberKing:
		return "warhammer"
	if room == 0:
		return "skeleton_blade"
	var drops: Array = ENEMY_DROPS.get(enemy.data.id, Profile.LOOT)
	return drops[_rng.randi_range(0, drops.size() - 1)]


func _drop(at: Vector3, room: int, item: String) -> void:
	var remains := Remains.new()
	remains.name = "LootableRemains"
	remains.room = room
	remains.item = item
	add_child(remains)
	remains.global_position = at + Vector3.UP * 0.033
	remains.rotation.y = _rng.randf_range(-PI, PI)
	var pictured: String = item
	var model := LootModel.new()
	model.name = "LootModel"
	remains.add_child(model)
	model.build(Profile.kind(pictured), pictured)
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
		inventory.inspect_relic("")
		inventory.set_prompt(footer)
		return
	var use: bool = Input.is_action_just_pressed(&"interact")
	if room in Layout.TREASURY_ROOMS and _interact_with_treasury(room, layout, use):
		return
	inventory.inspect_relic("")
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
		inventory.set_prompt(("%s  ·  Обыскать останки" % Controls.hint(&"interact")))
		if use:
			_search(candidate)
	else:
		inventory.set_prompt(footer)


func _interact_with_treasury(room: int, layout: Layout, use: bool) -> bool:
	var marker: Marker3D = layout.treasury_markers[room]
	if not opened_chests.has(room):
		if not _can_reach(marker.global_position + Vector3.UP * 1.18, 2.85):
			return false
		inventory.set_prompt(("%s  ·  Открыть реликварий" % Controls.hint(&"interact")))
		if use:
			_open_chest(room, layout)
		return true
	var revealed: RelicDisplay = _revealed_relics.get(room)
	if revealed == null:
		return false
	var eyes: Vector3 = player.global_position + Vector3.UP * 1.48
	var item_at: Vector3 = marker.global_position + Vector3.UP * RelicDisplay.HEIGHT
	if eyes.distance_squared_to(item_at) > 3.0 * 3.0 or not _clear_path(eyes, item_at):
		return false
	var ready: bool = revealed.can_collect()
	inventory.set_prompt(("%s  ·  Забрать реликвию" % Controls.hint(&"interact")) if ready else "Реликвия поднимается")
	inventory.inspect_relic(revealed.relic_id)
	if use and ready:
		_claim_relic(room, revealed)
	return true


func _open_chest(room: int, layout: Layout) -> void:
	if opened_chests.has(room):
		return
	opened_chests[room] = true
	var lid: Node3D = layout.treasury_lids[room]
	var marker: Marker3D = layout.treasury_markers[room]
	_play_cue(marker, CHEST_OPEN, 0.79, -3.0)
	create_tween().tween_property(lid, "rotation:x", 1.28, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var available: Array[String] = []
	var starter_relics: Array[String] = []
	var reserved: Array[String] = []
	for revealed: RelicDisplay in _revealed_relics.values():
		reserved.append(revealed.relic_id)
	for id: String in Catalog.entries:
		if Profile.count(id) == 0 and not id in reserved:
			available.append(id)
			var relic: Dictionary = Catalog.entries[id]
			if int(relic["trigger"]) in Catalog.STARTER_TRIGGERS and id not in Catalog.LEGACY \
					and int(relic["effect"]) != Catalog.Effect.SHARD:
				starter_relics.append(id)
	if room == Layout.TREASURY_ROOMS[0] and not starter_relics.is_empty():
		available = starter_relics
	if not available.is_empty():
		var id: String = available[_rng.randi_range(0, available.size() - 1)]
		var display := RelicDisplay.new()
		display.name = "RevealedRelic"
		marker.add_child(display)
		display.present(id)
		create_tween().tween_callback(_play_cue.bind(marker, RELIC_REVEAL, 1.33, -5.0)).set_delay(RelicDisplay.RISE_DELAY)
		_revealed_relics[room] = display
		inventory.inspect_relic(id)
		inventory.set_prompt("Реликвия поднимается")
		return
	claimed_chests[room] = true
	_reward_souls()


func _claim_relic(room: int, revealed: RelicDisplay) -> void:
	_revealed_relics.erase(room)
	claimed_chests[room] = true
	inventory.inspect_relic("")
	inventory.set_prompt("")
	if Profile.give(revealed.relic_id):
		_play_cue(revealed.get_parent_node_3d(), RELIC_PICKUP, RelicDisplay.HEIGHT, -2.0)
		inventory.refresh_profile()
		inventory.announce("Реликвия  ·  %s" % Profile.title(revealed.relic_id))
	else:
		_reward_souls()
	revealed.queue_free()


func _play_cue(anchor: Node3D, stream: AudioStream, height: float, volume: float) -> void:
	var sound := AudioStreamPlayer3D.new()
	sound.stream = stream
	sound.unit_size = 3.4
	sound.max_distance = 13.0
	sound.volume_db = volume
	sound.position.y = height
	anchor.add_child(sound)
	sound.finished.connect(sound.queue_free)
	sound.play()


func _reward_souls() -> void:
	SaveManager.add_souls(45)
	EventBus.souls_changed.emit(GameManager.get_total_souls())
	inventory.announce("Из реликвария получено 45 душ")


func _search(remains: Remains) -> void:
	if not _remains.has(remains):
		return
	var item: String = remains.item
	_remains.erase(remains)
	remains.queue_free()
	if Profile.give(item):
		inventory.announce("Добыча  ·  %s" % Profile.title(item))
	else:
		GameManager.run_souls += DUPLICATE_SOULS
		EventBus.souls_changed.emit(GameManager.get_total_souls())
		inventory.announce("Дубликат снаряжения  ·  +%d душ" % DUPLICATE_SOULS)


func _can_reach(point: Vector3, reach: float) -> bool:
	if player.global_position.distance_squared_to(point) > reach * reach:
		return false
	var from: Vector3 = player.global_position + Vector3.UP * 0.92
	return _clear_path(from, point)


func _clear_path(from: Vector3, point: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from, point, 1)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


static func _prop(parent: Node3D, at: Vector3, body_mesh: Mesh, surface: Material) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = body_mesh
	item.material_override = surface
	item.position = at
	parent.add_child(item)
	return item
