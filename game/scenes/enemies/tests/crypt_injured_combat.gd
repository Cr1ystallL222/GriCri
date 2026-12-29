extends SceneTree

var _faults: int = 0
var _arena: Node3D
var _player: CharacterBody3D
var _health: HealthComponent


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_faults += 1
		push_error(message)


func _run() -> void:
	_arena = (load("res://scenes/arenas/arena_crypt.tscn") as PackedScene).instantiate()
	root.add_child(_arena)
	current_scene = _arena
	_arena.set_physics_process(false)
	_player = _arena.get_node("Actors/Player")
	_player.set_physics_process(false)
	_health = _player.get_node("HealthComponent")
	for tick: int in 8:
		await physics_frame
	for role: String in ["swordsman", "archer"]:
		await _fight(role, ["ArmLeft"], false)
		await _fight(role, ["ArmRight"], false, true)
		await _fight(role, ["LegLeft"], true)
		await _fight(role, ["ArmRight", "LegRight"], true)
		await _fight(role, ["ArmRight", "ArmLeft", "LegLeft"], true)
		await _fight(role, ["LegRight"], true, false, 0.86)
	# Let the last detached weapon finish its landing sound before teardown.
	await create_timer(0.6).timeout
	_arena.queue_free()
	await process_frame
	await create_timer(0.25).timeout
	quit(0 if _faults == 0 else 1)


func _fight(role: String, cuts: Array[String], crawling: bool, interrupt: bool = false, start_distance: float = 2.35) -> void:
	var scene: PackedScene = load("res://scenes/enemies/skeleton_" + role + ".tscn")
	var enemy: CharacterBody3D = scene.instantiate()
	var actors: Node3D = _player.get_parent()
	_player.global_position = Vector3(0, 0.02, 2.8)
	enemy.position = actors.to_local(_player.global_position + Vector3.FORWARD * start_distance)
	enemy.rotation.y = 0.0 if start_distance < 1.0 else PI
	enemy.set("target", _player)
	actors.add_child(enemy)
	_health.reset_health()
	var initial_distance: float = enemy.global_position.distance_to(_player.global_position)
	var label: String = role + " " + str(cuts)
	if interrupt:
		for tick: int in 300:
			await physics_frame
			if enemy.call("is_parryable"):
				break
		_check(enemy.call("is_parryable"), label + " did not start its original windup")
	var weapon: WeaponData = load("res://data/weapons/short_sword.tres")
	if cuts == ["ArmRight"]:
		var light := DamageData.new()
		light.amount = weapon.light_damage
		light.can_dismember = true
		var arm: HurtboxComponent = enemy.get_node("Limbs/ArmRight")
		arm.receive_hit(light)
		_check(arm.visible, label + " lost its arm to a light strike")
	var limb_damage := DamageData.new()
	limb_damage.amount = weapon.heavy_damage if cuts.size() == 1 else 2.0
	limb_damage.can_dismember = true
	limb_damage.is_heavy = true
	for cut: String in cuts:
		var limb: HurtboxComponent = enemy.get_node("Limbs/" + cut)
		limb.receive_hit(limb_damage)
		_check(not limb.visible, "Limb still attached after " + cut)
	if interrupt:
		_check(not enemy.call("is_parryable"), label + " failed to interrupt the original attack")
	var enemy_health: HealthComponent = enemy.get_node("Health")
	_check(not enemy_health.is_dead, label + " died before it could fight back")
	var audio_root: Node = enemy.get_node("CombatAudio")
	var attack_audio: AudioStreamPlayer3D = audio_root.get_node("Attack")
	var bone_audio: AudioStreamPlayer3D = audio_root.get("_crawl_bone")
	var armor_audio: AudioStreamPlayer3D = audio_root.get("_crawl_armor")
	var scrape_seen: bool = false
	var windup_sound_seen: bool = false
	var parried: bool = false
	var lunge: float = 0.0
	var min_sole: float = INF
	var max_sole: float = -INF
	var windup: bool = false
	for tick: int in 660:
		await physics_frame
		if crawling:
			if bone_audio.playing and armor_audio.playing:
				scrape_seen = true
			if attack_audio.playing and attack_audio.stream.resource_path.ends_with("/crawl_windup.wav"):
				_check(int(enemy.get("state")) in [2, 3], label + " played its lunge cue outside windup or attack")
				windup_sound_seen = true
		if enemy.call("is_parryable") and not parried and (not crawling or windup_sound_seen):
			windup = true
			enemy.call("on_parried", 0.36)
			if not enemy.call("is_parry_stunned"):
				_check(false, label + " could not be parried")
			parried = true
			_check(not attack_audio.playing, label + " kept playing its windup after a parry")
		if crawling:
			var travel: Vector3 = enemy.get_position_delta()
			if int(enemy.get("state")) == 3:
				lunge += Vector2(travel.x, travel.z).length()
			if cuts == ["LegLeft"] and float(enemy.get("_crawl")) >= 1.0:
				var limbs: Node3D = enemy.get_node("Limbs")
				var sole: Vector3 = limbs.get("_right_step").contact_point()
				min_sole = minf(min_sole, sole.y)
				max_sole = maxf(max_sole, sole.y)
		if _health.current_hp < _health.max_hp:
			break
	var hitbox: Area3D = enemy.get_node("Hitbox")
	var hp_lost: float = _health.max_hp - _health.current_hp
	_check(hp_lost > 0.0, label + " did not damage the player")
	_check(windup, label + " did not telegraph its attack")
	_check(enemy.get("_crawling") == crawling, label + " has an incorrect movement mode")
	if crawling:
		if start_distance > 1.0:
			_check(enemy.global_position.distance_to(_player.global_position) < initial_distance - 0.8, label + " did not crawl toward the player")
			_check(scrape_seen, label + " did not play its scrape while pulling forward")
		_check(windup_sound_seen, label + " did not play its lunge warning")
		_check(lunge > 0.04, label + " did not drive forward before contact")
		_check(hitbox.position.y < 0.5, label + " attacked at standing height")
	if cuts == ["LegLeft"]:
		_check(min_sole >= -0.035 and max_sole <= 0.12, label + " dragged the remaining boot away from the floor")
	var sword: bool = role == "swordsman" and not crawling and cuts == ["ArmLeft"]
	_check(enemy.call("_uses_close_attack") != sword, label + " selected the wrong attack")
	for node: Node in actors.get_children():
		var script: Script = node.get_script()
		_check(script == null or not script.resource_path.ends_with("/enemy_projectile.gd"), label + " fired a projectile")
	print(label, " parried=", parried, " hp_lost=", hp_lost, " hit_height=", hitbox.position.y, " lunge=", lunge, " scrape=", scrape_seen, " cue=", windup_sound_seen)
	enemy.queue_free()
	for debris: Node in get_nodes_in_group("skeleton_bone_debris"):
		debris.queue_free()
	await process_frame
	await process_frame
