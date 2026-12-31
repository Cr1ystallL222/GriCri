extends SceneTree
## Run with godot --headless --path game --script res://scenes/arenas/tests/crypt_route_layout_test.gd.

const Layout := preload("res://scenes/arenas/crypt_route_layout.gd")
const SEEDS: Array[int] = [103, 104, 109, 120, 124, 125, 126, 130, 147, 168, 189, 210]

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for seed_value: int in SEEDS:
		var layout := Layout.new()
		root.add_child(layout)
		var navigation := NavigationRegion3D.new()
		var spawns := Node3D.new()
		layout.add_child(navigation)
		layout.add_child(spawns)
		layout.build(navigation, spawns, seed_value)
		_check(layout.passages.size() == 16, seed_value, "missing passage")
		_check(Layout.SHRINE_EDGE not in layout.exits_from(0), seed_value, "shrine advances the main route")
		_check(layout.treasury_markers.size() == 2, seed_value, "treasury limit")
		for i: int in Layout.TREASURY_EDGES.size():
			var edge: int = Layout.TREASURY_EDGES[i]
			var link: Layout.Passage = layout.passages[edge]
			_check(link.rooms.y == Layout.TREASURY_ROOMS[i], seed_value, "wrong treasury destination")
			_check(edge not in layout.exits_from(link.rooms.x), seed_value, "treasury advances the main route")
		_check(layout.passages[Layout.SHOP_EDGE].rooms == Vector2i(Layout.SHRINE, Layout.SHOP),
			seed_value, "shop has no separate corridor")
		_check(is_instance_valid(layout.shop_marker), seed_value, "shop has no interaction marker")
		_check(Layout.SHOP_EDGE not in layout.exits_from(Layout.SHRINE), seed_value, "shop advances combat")
		_check_mounts(layout, seed_value)
		var reached: Dictionary[Vector2i, bool] = _connected_cells(navigation.navigation_mesh)
		var side_passages: int = 0
		for link: Layout.Passage in layout.passages:
			if link.direction.x != 0 and link.rooms.y <= Layout.THRONE:
				side_passages += 1
			var offset: Vector2i = link.source - layout.centers[link.rooms.x]
			var off_center: int = offset.y if link.direction.x != 0 else offset.x
			_check(absi(off_center) >= 2, seed_value, "centered door in %s" % str(link.rooms))
			_check(layout.themes[link.rooms.x] != layout.themes[link.rooms.y], seed_value,
				"repeated theme in adjacent rooms %s" % str(link.rooms))
			for point: Vector3 in link.waypoints:
				var cell := Vector2i(floori(point.x), floori(point.z))
				_check(reached.has(cell), seed_value, "unreachable cell %s in %s" % [cell, link.rooms])
		_check(side_passages == 6, seed_value, "main route lost its side entrances")
		for spawn: Marker3D in spawns.get_children():
			_check(int(spawn.get_meta(&"room")) <= Layout.THRONE, seed_value, "combat spawn in an optional room")
		layout.queue_free()
		await process_frame
	print("Crypt route layout: %d seeds, %d failures." % [SEEDS.size(), _failures])
	quit(0 if _failures == 0 else 1)


func _check_mounts(layout: Layout, seed_value: int) -> void:
	for link: Layout.Passage in layout.passages:
		for gate: StaticBody3D in link.gates:
			var jambs: int = 0
			for member: Node in gate.get_parent().get_children():
				var mesh := member as MeshInstance3D
				if mesh == null or not mesh.mesh is BoxMesh:
					continue
				var bounds: AABB = mesh.mesh.get_aabb()
				if is_zero_approx(mesh.position.y + bounds.position.y) and bounds.size.y >= 4.36:
					jambs += 1
			_check(jambs == 2, seed_value, "gate chamber has no pair of floor supports")
	var lanterns: Array[Node] = layout.find_children("CorridorLantern*", "Node3D", false, false)
	_check(lanterns.size() >= layout.passages.size(), seed_value, "passages lost their corridor lighting")
	for beam: Node3D in lanterns:
		for side: int in [-1, 1]:
			var edge: Vector3 = beam.position + beam.basis.x * (Layout.HALL_WIDTH * 0.5 * side)
			var outward: Vector3 = beam.basis.x * side
			var inside: Vector3 = edge - outward * 0.28
			var outside: Vector3 = edge + outward * 0.28
			_check(layout._corridor_cells.has(Vector2i(floori(inside.x), floori(inside.z)))
				and not layout._corridor_cells.has(Vector2i(floori(outside.x), floori(outside.z))),
				seed_value, "corridor lantern beam misses its wall")


func _connected_cells(mesh: NavigationMesh) -> Dictionary[Vector2i, bool]:
	var vertices: PackedVector3Array = mesh.vertices
	var cells: Dictionary[Vector2i, bool] = {}
	for i: int in mesh.get_polygon_count():
		# Each cell has one quad with its lower-left vertex first.
		var at: Vector3 = vertices[mesh.get_polygon(i)[0]]
		cells[Vector2i(at.x, at.z)] = true
	var reached: Dictionary[Vector2i, bool] = {}
	if not cells.has(Vector2i.ZERO):
		return reached
	reached[Vector2i.ZERO] = true
	var pending: Array[Vector2i] = [Vector2i.ZERO]
	var cursor: int = 0
	while cursor < pending.size():
		var at: Vector2i = pending[cursor]
		cursor += 1
		for offset: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = at + offset
			if cells.has(next) and not reached.has(next):
				reached[next] = true
				pending.append(next)
	return reached


func _check(condition: bool, seed_value: int, issue: String) -> void:
	if not condition:
		_failures += 1
		push_error("Seed %d: %s" % [seed_value, issue])
