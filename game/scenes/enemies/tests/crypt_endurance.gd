extends SceneTree

# godot --headless --path game --script res://scenes/enemies/tests/crypt_endurance.gd -- 3
# The normal wave director is paused. Spawn a mixed cohort, exercise parries and
# dismemberment, kill the survivors and wait for every temporary body to expire.
const ZONES := ["ArmRight", "LegLeft", "Head", "ArmLeft", "LegRight", "Torso"]
const TICKS: int = 60
var _peak: int = 0
var _faults: int = 0
var _actors: Node3D
var _focus: Node3D
var _models: Array[PackedScene] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_faults += 1
		push_error(message)


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var cycles: int = maxi(1, args[0].to_int()) if not args.is_empty() else 1
	Engine.physics_ticks_per_second = TICKS
	seed(16233)
	var arena: Node3D = load("res://scenes/arenas/arena_crypt.tscn").instantiate()
	root.add_child(arena)
	current_scene = arena
	arena.set_physics_process(false)
	_actors = arena.get_node("Actors")
	_focus = Node3D.new()
	_actors.add_child(_focus)
	for role: String in ["swordsman", "archer"]:
		_models.append(load("res://scenes/enemies/skeleton_" + role + ".tscn"))
	for i: int in 10:
		await physics_frame
	var baseline: int = get_node_count()
	for cycle: int in cycles:
		var count: int = 10 * (1 + cycle % 3)
		await _wave(count, cycle)
		_check(get_node_count() <= baseline + 2, "Temporary nodes survived cleanup")
		print("CYCLE ", cycle + 1, " actors=", count, " peak=", _peak, " nodes=", get_node_count(),
			" objects=", Performance.get_monitor(Performance.OBJECT_COUNT),
			" memory=", OS.get_static_memory_usage(), " faults=", _faults)
		if _faults > 0:
			break
	quit(0 if _faults == 0 else 1)


func _wave(count: int, cycle: int) -> void:
	var fighters: Array[Node3D] = []
	_focus.position = Vector3(0, 0, 3.8)
	for index: int in count:
		var actor: Node3D = _models[(index + cycle) % 2].instantiate()
		actor.position = Vector3((index % 5 - 2) * 1.22, 0.04, 1.35 - floorf(index / 5.0) * 1.66)
		actor.set("target", _focus)
		actor.set("damage_multiplier", 0.0)
		actor.set("emerge_on_spawn", true)
		actor.set("rise_style", (cycle + index) % 4)
		_actors.add_child(actor)
		fighters.append(actor)
		var rig: Skeleton3D = actor.get_node("UndeadRig")
		_check(rig.get_bone_count() == 23, "Unexpected joint count")
	for frame: int in TICKS * 9:
		await physics_frame
		_focus.position.x = sin(frame * 0.019) * 2.4
		if frame == 145:
			for i: int in range(0, count, 3):
				fighters[i].call("on_parried", 0.42)
		if frame == 206:
			for i: int in range(0, count, 2):
				var hit := DamageData.new()
				hit.amount = 2.0
				hit.is_heavy = true
				hit.can_dismember = true
				var zone: String = ZONES[(floori(i / 2.0) + cycle) % ZONES.size()]
				fighters[i].get_node("Limbs/" + zone).call("receive_hit", hit)
		if frame == 412:
			# Some of the detached arm and weapon nodes have already expired.
			for fighter: Node3D in fighters:
				if is_instance_valid(fighter):
					fighter.call("on_parried", 0.52)
		if frame == 440:
			for fighter: Node3D in fighters:
				if not is_instance_valid(fighter):
					continue
				_check(fighter.global_transform.is_finite(), "Invalid transform")
				var fatal := DamageData.new()
				fatal.amount = 9999
				fatal.is_execution = randf() < 0.2
				fatal.is_heavy = randf() < 0.5
				fighter.get_node("Health").call("apply_damage", fatal)
		_peak = maxi(_peak, get_nodes_in_group(&"skeleton_bone_debris").size())
	_check(_peak <= 96, "Debris cap exceeded")
	for frame: int in TICKS * 10:
		await physics_frame
	_check(get_nodes_in_group(&"undead_fall_joint").is_empty(), "Stale joint")
	_check(get_nodes_in_group(&"skeleton_bone_debris").is_empty(), "Stale debris")
	for fighter: Node3D in fighters:
		_check(not is_instance_valid(fighter), "Dead actor still active")
