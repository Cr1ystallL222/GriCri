extends SceneTree

# Run in a rendered window. Pass -- stationary to compare identical formations.
const SAMPLES: int = 220


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var room: Node3D = load("res://scenes/arenas/arena_crypt.tscn").instantiate()
	root.add_child(room)
	current_scene = room
	room.set_physics_process(false)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var player: Node3D = room.get_node("Actors/Player")
	player.position = Vector3(0, 0.03, 5.5)
	var moving: bool = not OS.get_cmdline_user_args().has("stationary")
	print("RENDER ", root.size, " ", RenderingServer.get_video_adapter_name(), " moving=", moving)
	seed(82926)
	load("res://scenes/enemies/skeleton_armor.gd")._next.assign([0, 5])
	var actors: Array[Node3D] = []
	var scenes: Array[PackedScene] = [
		load("res://scenes/enemies/skeleton_swordsman.tscn"),
		load("res://scenes/enemies/skeleton_archer.tscn"),
	]
	var target := Node3D.new()
	room.add_child(target)
	target.position = player.position
	for count: int in [10, 20, 30]:
		for i: int in range(actors.size(), count):
			var mob: Node3D = scenes[i % 2].instantiate()
			mob.position = Vector3((i % 5 - 2) * 1.32, 0, -floorf(i / 5.0) * 2.12 + 1.6)
			mob.rotation.y = PI
			if moving:
				mob.set("target", target)
			mob.set("damage_multiplier", 0.0)
			room.add_child(mob)
			actors.append(mob)
		for frame: int in 100:
			await process_frame
		var times: Array[float] = []
		var last: int = Time.get_ticks_usec()
		var total: float = 0.0
		for frame: int in SAMPLES:
			await process_frame
			var now: int = Time.get_ticks_usec()
			var duration: float = (now - last) * 0.001
			times.append(duration)
			total += duration
			last = now
		times.sort()
		print("BENCH ", count, " mean_ms=", snappedf(total / SAMPLES, 0.01),
			" fps=", snappedf(1000.0 * SAMPLES / total, 0.1),
			" p95_ms=", snappedf(times[floori(SAMPLES * 0.95)], 0.01),
			" draw=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			" primitives=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	for actor: Node3D in actors:
		actor.queue_free()
	await create_timer(2.0).timeout
	quit()
