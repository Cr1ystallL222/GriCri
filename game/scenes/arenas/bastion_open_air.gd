class_name BastionOpenAir
extends Node3D

## Интегрирует высокодетализированный открытый готический бастион из Blender
## (`res://assets/models/arenas/bastion_courtyard.glb`, компактный двор 20×18 м)
## в arena_crypt.tscn: заменяет старую широкую закрытую крипту, обновляет коллизии,
## навмеш, точки спавна, алтарь и добавляет живое пламя жаровен + туманную пропасть.

const BASTION_GLB_PATH: String = "res://assets/models/arenas/bastion_courtyard.glb"

var _brazier_lights: Array[OmniLight3D] = []
var _time: float = 0.0


func _ready() -> void:
	_clear_old_crypt_geometry()
	_mount_blender_bastion_glb()
	_setup_compact_collisions()
	_reposition_spawns_and_altar()
	_rebuild_compact_navmesh()
	_setup_chasm_sky_and_moonlight()
	_spawn_brazier_fires()


func _process(delta: float) -> void:
	_time += delta
	for i: int in range(_brazier_lights.size()):
		var l: OmniLight3D = _brazier_lights[i]
		if is_instance_valid(l):
			var flicker: float = sin(_time * 8.4 + i * 2.1) * 0.36 + sin(_time * 15.7 + i * 3.3) * 0.18
			l.light_energy = 4.8 + flicker


func _clear_old_crypt_geometry() -> void:
	var arena: Node = get_parent()
	if arena == null:
		return

	for group_name: String in ["Torches", "AisleFill"]:
		var n: Node = arena.get_node_or_null(group_name)
		if n is Node3D:
			(n as Node3D).visible = false

	var geom: Node = arena.get_node_or_null("Geometry")
	if geom == null:
		return

	# Скрываем старый пол-меш (коллизия пола Floor/Shape остаётся на Y=0)
	var old_floor_mesh: MeshInstance3D = geom.get_node_or_null("Floor/Mesh") as MeshInstance3D
	if old_floor_mesh != null:
		old_floor_mesh.visible = false

	# Скрываем и отключаем все старые широкие стены (32×32), перегородки, колонны, алтарь и гробницы
	var disable_nodes: Array[String] = [
		"NorthWall", "SouthWall", "WestWall", "EastWall",
		"Column1", "Column2",
		"WestScreen", "WestReturn", "EastScreen", "EastReturn",
		"BloodAltar",
		"TombFurnishings",
		"TombCollider0", "TombCollider1", "TombCollider2", "TombCollider3",
		"SpawnMarkNorthWest", "SpawnMarkSouthEast", "SpawnMarkNorthEast",
		"SpawnMarkSouthWest", "SpawnMarkNorth", "SpawnMarkSouth",
	]
	for node_name: String in disable_nodes:
		var node: Node = geom.get_node_or_null(node_name)
		if node == null:
			continue
		if node is Node3D:
			(node as Node3D).visible = false
		_disable_collisions_recursive(node)


func _disable_collisions_recursive(node: Node) -> void:
	if node is CollisionObject3D:
		(node as CollisionObject3D).collision_layer = 0
		(node as CollisionObject3D).collision_mask = 0
	for child: Node in node.get_children():
		_disable_collisions_recursive(child)


func _mount_blender_bastion_glb() -> void:
	if not ResourceLoader.exists(BASTION_GLB_PATH):
		push_error("BastionOpenAir: missing %s" % BASTION_GLB_PATH)
		return
	var packed: PackedScene = load(BASTION_GLB_PATH) as PackedScene
	if packed == null:
		push_error("BastionOpenAir: failed to load %s" % BASTION_GLB_PATH)
		return
	var inst: Node3D = packed.instantiate() as Node3D
	inst.name = "BastionBlenderModel"
	add_child(inst)


func _setup_compact_collisions() -> void:
	var col_root: StaticBody3D = StaticBody3D.new()
	col_root.name = "BastionCollisions"
	col_root.collision_layer = 1
	col_root.collision_mask = 0
	add_child(col_root)

	# Компактные границы двора 20×18 м (парапеты X=±10.2, Z=±9.2) + 4 постамента жаровен + мёртвое дерево
	var boxes: Array[Array] = [
		[Vector3(0.0, 2.2, -7.85), Vector3(21.4, 4.4, 1.0)],   # Северная граница у ступеней арки
		[Vector3(0.0, 2.2,  9.10), Vector3(21.4, 4.4, 1.0)],   # Южный парапет
		[Vector3(-10.1, 2.2, 0.0), Vector3(1.0, 4.4, 19.2)],   # Западный парапет
		[Vector3( 10.1, 2.2, 0.0), Vector3(1.0, 4.4, 19.2)],   # Восточный парапет
		# Постаменты 4 угловых жаровен
		[Vector3(-4.8, 0.9, -7.6), Vector3(1.5, 1.8, 1.5)],
		[Vector3( 4.8, 0.9, -7.6), Vector3(1.5, 1.8, 1.5)],
		[Vector3(-8.3, 0.9,  7.4), Vector3(1.5, 1.8, 1.5)],
		[Vector3( 8.3, 0.9,  7.4), Vector3(1.5, 1.8, 1.5)],
		# Ствол мёртвого дерева в СЗ углу
		[Vector3(-8.9, 1.5, -7.9), Vector3(1.3, 3.0, 1.3)],
	]
	for b: Array in boxes:
		var cs: CollisionShape3D = CollisionShape3D.new()
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = b[1] as Vector3
		cs.shape = shape
		cs.position = b[0] as Vector3
		col_root.add_child(cs)


func _reposition_spawns_and_altar() -> void:
	var arena: Node = get_parent()
	if arena == null:
		return

	# Старт игрока на южной стороне двора лицом к медальону, арке со знаменем и бою!
	var player_spawn: Marker3D = arena.get_node_or_null("PlayerSpawn") as Marker3D
	if player_spawn != null:
		player_spawn.position = Vector3(0.0, 0.04, 5.4)

	# Компактные точки спавна врагов строго внутри нового двора 20×18 м (без старых гробниц!)
	var spawn_root: Node = arena.get_node_or_null("SpawnPoints")
	if spawn_root == null:
		return

	var compact_coords: Array[Vector3] = [
		Vector3(-5.8, 0.04, -4.8),
		Vector3( 5.8, 0.04, -4.8),
		Vector3(-6.2, 0.04,  0.0),
		Vector3( 6.2, 0.04,  0.0),
		Vector3(-5.4, 0.04,  4.4),
		Vector3( 5.4, 0.04,  4.4),
		Vector3( 0.0, 0.04, -4.4),
		Vector3( 0.0, 0.04,  4.6),
		Vector3(-2.8, 0.04, -2.6),
		Vector3( 2.8, 0.04, -2.6),
		Vector3(-3.0, 0.04,  2.4),
		Vector3( 3.0, 0.04,  2.4),
		Vector3( 0.0, 0.04,  0.0),
	]
	var markers: Array[Node] = spawn_root.get_children()
	for i: int in range(markers.size()):
		var m: Marker3D = markers[i] as Marker3D
		if m == null:
			continue
		if m.has_meta("grave"):
			m.remove_meta("grave")
		m.position = compact_coords[i % compact_coords.size()]


func _rebuild_compact_navmesh() -> void:
	var nav_region: NavigationRegion3D = get_parent().get_node_or_null("NavigationRegion3D") as NavigationRegion3D
	if nav_region == null:
		return
	var nav: NavigationMesh = NavigationMesh.new()
	nav.agent_height = 1.8
	nav.agent_radius = 0.45
	# Чистый открытый прямоугольник двора (-8.4..+8.4 по X, -6.2..+7.4 по Z) — враги ходят идеально без застреваний!
	nav.vertices = PackedVector3Array([
		Vector3(-8.4, 0.02, -6.2),
		Vector3( 8.4, 0.02, -6.2),
		Vector3( 8.4, 0.02,  7.4),
		Vector3(-8.4, 0.02,  7.4),
	])
	nav.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	nav_region.navigation_mesh = nav


func _setup_chasm_sky_and_moonlight() -> void:
	var arena: Node = get_parent()
	if arena == null:
		return
	var world_env: WorldEnvironment = arena.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env != null:
		var env: Environment = Environment.new()
		var sky: Sky = Sky.new()
		var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(0.20, 0.24, 0.32, 1.0)
		sky_mat.sky_horizon_color = Color(0.32, 0.36, 0.45, 1.0)
		sky_mat.ground_bottom_color = Color(0.12, 0.15, 0.21, 1.0)
		sky_mat.ground_horizon_color = Color(0.29, 0.34, 0.42, 1.0)
		sky_mat.sky_curve = 0.20
		sky.sky_material = sky_mat

		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_sky_contribution = 0.65
		env.ambient_light_color = Color(0.48, 0.54, 0.66, 1.0)
		env.ambient_light_energy = 0.72
		env.fog_enabled = true
		env.fog_light_color = Color(0.27, 0.31, 0.40, 1.0)
		env.fog_light_energy = 0.95
		env.fog_density = 0.017
		env.fog_aerial_perspective = 0.74
		world_env.environment = env

	var moon: DirectionalLight3D = DirectionalLight3D.new()
	moon.name = "OvercastChasmLight"
	moon.light_color = Color(0.74, 0.81, 0.96, 1.0)
	moon.light_energy = 0.95
	moon.shadow_enabled = true
	moon.rotation_degrees = Vector3(-44.0, 36.0, 0.0)
	add_child(moon)


func _spawn_brazier_fires() -> void:
	var core_mat: StandardMaterial3D = StandardMaterial3D.new()
	core_mat.albedo_color = Color(1.0, 0.82, 0.32, 1.0)
	core_mat.emission_enabled = true
	core_mat.emission = Color(1.0, 0.65, 0.18, 1.0)
	core_mat.emission_energy_multiplier = 4.2
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var outer_mat: StandardMaterial3D = StandardMaterial3D.new()
	outer_mat.albedo_color = Color(1.0, 0.38, 0.06, 0.78)
	outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	outer_mat.emission_enabled = true
	outer_mat.emission = Color(1.0, 0.32, 0.04, 1.0)
	outer_mat.emission_energy_multiplier = 2.8
	outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Точные мировые координаты 6 чаш жаровен из Blender (Godot Z = -Blender Y)
	var braziers: Array[Array] = [
		[Vector3(-4.8, 1.85, -7.6), 1.0, true],
		[Vector3( 4.8, 1.85, -7.6), 1.0, true],
		[Vector3(-8.3, 1.85,  7.4), 1.0, true],
		[Vector3( 8.3, 1.85,  7.4), 1.0, true],
		[Vector3( 2.8, 1.92, -17.5), 0.82, false],
		[Vector3(-2.8, 1.92, -25.5), 0.82, false],
	]
	for entry: Array in braziers:
		var pos: Vector3 = entry[0] as Vector3
		var sc: float = float(entry[1])
		var has_light: bool = bool(entry[2])

		var holder: Node3D = Node3D.new()
		holder.position = pos
		holder.scale = Vector3.ONE * sc
		add_child(holder)

		# Многослойное пламя + восходящие искры
		for fl: Array in [[0.24, 0.56, 0.20, core_mat], [0.36, 0.80, 0.28, outer_mat]]:
			var mi: MeshInstance3D = MeshInstance3D.new()
			var cyl: CylinderMesh = CylinderMesh.new()
			cyl.top_radius = 0.02
			cyl.bottom_radius = float(fl[0])
			cyl.height = float(fl[1])
			cyl.radial_segments = 6
			mi.mesh = cyl
			mi.material_override = fl[3] as Material
			mi.position = Vector3(0.0, float(fl[2]), 0.0)
			holder.add_child(mi)

		var sparks: CPUParticles3D = CPUParticles3D.new()
		var sp_mesh: BoxMesh = BoxMesh.new()
		sp_mesh.size = Vector3(0.045, 0.045, 0.045)
		sp_mesh.material = core_mat
		sparks.mesh = sp_mesh
		sparks.amount = 16
		sparks.lifetime = 1.7
		sparks.direction = Vector3.UP
		sparks.spread = 24.0
		sparks.initial_velocity_min = 1.0
		sparks.initial_velocity_max = 2.4
		sparks.gravity = Vector3(0.0, 0.35, 0.0)
		sparks.position = Vector3(0.0, 0.25, 0.0)
		holder.add_child(sparks)

		if has_light:
			var light: OmniLight3D = OmniLight3D.new()
			light.light_color = Color(1.0, 0.55, 0.19, 1.0)
			light.light_energy = 4.8
			light.omni_range = 16.5
			light.omni_attenuation = 1.25
			light.position = Vector3(0.0, 0.85, 0.0)
			holder.add_child(light)
			_brazier_lights.append(light)
