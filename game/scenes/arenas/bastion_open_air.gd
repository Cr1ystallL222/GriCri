class_name BastionOpenAir
extends Node3D

## Превращает закрытую крипту в открытый готический бастион над туманной пропастью
## (по референсу: низкие зубчатые парапеты, открытое небо, 4 угловые жаровни,
## центральный каменный медальон, северная арка со знаменем, далёкие виадуки в тумане и мёртвое дерево).

const MASONRY_SHADER := preload("res://scenes/arenas/crypt_masonry.gdshader")

var _brazier_lights: Array[OmniLight3D] = []
var _time: float = 0.0


func _ready() -> void:
	_setup_open_sky_and_moonlight()
	_convert_walls_to_parapets()
	_build_central_medallion()
	_build_north_archway_and_banner()
	_build_corner_braziers()
	_build_distant_viaducts_and_cliffs()
	_build_dead_tree_and_statue()


func _process(delta: float) -> void:
	_time += delta
	for i: int in range(_brazier_lights.size()):
		var l: OmniLight3D = _brazier_lights[i]
		if is_instance_valid(l):
			var flicker: float = sin(_time * 9.5 + i * 1.9) * 0.28 + sin(_time * 17.3 + i * 3.1) * 0.14
			l.light_energy = 3.6 + flicker


func _setup_open_sky_and_moonlight() -> void:
	var arena: Node = get_parent()
	if arena == null:
		return
	var world_env: WorldEnvironment = arena.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env != null:
		var env: Environment = Environment.new()
		var sky: Sky = Sky.new()
		var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(0.11, 0.14, 0.21, 1.0)
		sky_mat.sky_horizon_color = Color(0.24, 0.29, 0.37, 1.0)
		sky_mat.ground_bottom_color = Color(0.05, 0.07, 0.11, 1.0)
		sky_mat.ground_horizon_color = Color(0.18, 0.22, 0.29, 1.0)
		sky_mat.sky_curve = 0.18
		sky_mat.sun_angle_max = 12.0
		sky.sky_material = sky_mat

		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_sky_contribution = 0.55
		env.ambient_light_color = Color(0.42, 0.49, 0.62, 1.0)
		env.ambient_light_energy = 0.62
		env.fog_enabled = true
		env.fog_light_color = Color(0.19, 0.23, 0.31, 1.0)
		env.fog_light_energy = 0.85
		env.fog_density = 0.0135
		env.fog_aerial_perspective = 0.65
		world_env.environment = env

	# Холодный лунный направленный свет, дающий длинные драматичные тени (как на референсе)
	var moon: DirectionalLight3D = DirectionalLight3D.new()
	moon.name = "MoonLight"
	moon.light_color = Color(0.66, 0.76, 0.96, 1.0)
	moon.light_energy = 0.92
	moon.shadow_enabled = true
	moon.rotation_degrees = Vector3(-36.0, 38.0, 0.0)
	add_child(moon)


func _make_stone_mat(col: Color, tile: Vector2 = Vector2(1.4, 0.6)) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = MASONRY_SHADER
	mat.set_shader_parameter("stone", col)
	mat.set_shader_parameter("tile_size", tile)
	return mat


func _convert_walls_to_parapets() -> void:
	var geom: Node = get_parent().get_node_or_null("Geometry")
	if geom == null:
		return

	var parapet_mat: ShaderMaterial = _make_stone_mat(Color(0.36, 0.34, 0.37, 1.0), Vector2(1.4, 0.55))
	var cap_mat: StandardMaterial3D = StandardMaterial3D.new()
	cap_mat.albedo_color = Color(0.28, 0.27, 0.31, 1.0)
	cap_mat.roughness = 0.92

	# Скрываем высокие 4.8м сплошные меши стен (коллизии остаются, чтобы никто не упал в пропасть)
	for wall_name: String in ["NorthWall", "SouthWall", "WestWall", "EastWall"]:
		var wall: Node = geom.get_node_or_null(wall_name)
		if wall != null:
			var mesh: MeshInstance3D = wall.get_node_or_null("Mesh") as MeshInstance3D
			if mesh != null:
				mesh.visible = false

	# Строим низкие зубчатые готические парапеты по периметру (высота 1.1м + зубцы-мерлоны)
	var sides: Array[Dictionary] = [
		{"pos": Vector3(0.0, 0.52, -15.8), "rot_y": 0.0, "len": 32.0},
		{"pos": Vector3(0.0, 0.52, 15.8), "rot_y": 0.0, "len": 32.0},
		{"pos": Vector3(-15.8, 0.52, 0.0), "rot_y": PI * 0.5, "len": 32.0},
		{"pos": Vector3(15.8, 0.52, 0.0), "rot_y": PI * 0.5, "len": 32.0},
	]
	for s: Dictionary in sides:
		var holder: Node3D = Node3D.new()
		holder.position = s["pos"] as Vector3
		holder.rotation.y = float(s["rot_y"])
		add_child(holder)

		var base_mi: MeshInstance3D = MeshInstance3D.new()
		var base_box: BoxMesh = BoxMesh.new()
		base_box.size = Vector3(float(s["len"]), 1.04, 0.72)
		base_mi.mesh = base_box
		base_mi.material_override = parapet_mat
		holder.add_child(base_mi)

		# Зубцы-мерлоны вдоль парапета
		for i: int in range(-6, 7):
			var merlon: MeshInstance3D = MeshInstance3D.new()
			var m_box: BoxMesh = BoxMesh.new()
			m_box.size = Vector3(1.15, 0.56, 0.78)
			merlon.mesh = m_box
			merlon.material_override = cap_mat
			merlon.position = Vector3(i * 2.45, 0.78, 0.0)
			holder.add_child(merlon)


func _build_central_medallion() -> void:
	var med_mat: StandardMaterial3D = StandardMaterial3D.new()
	med_mat.albedo_color = Color(0.27, 0.25, 0.28, 1.0)
	med_mat.roughness = 0.92

	var ring_mat: StandardMaterial3D = StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.36, 0.33, 0.35, 1.0)
	ring_mat.roughness = 0.88

	for radius: float in [3.4, 2.35, 1.25]:
		var ring: MeshInstance3D = MeshInstance3D.new()
		var torus: TorusMesh = TorusMesh.new()
		torus.inner_radius = radius - 0.14
		torus.outer_radius = radius
		torus.rings = 28
		torus.ring_segments = 6
		ring.mesh = torus
		ring.material_override = ring_mat
		ring.scale = Vector3(1.0, 0.16, 1.0)
		ring.position = Vector3(0.0, 0.02, 0.0)
		add_child(ring)

	var disc: MeshInstance3D = MeshInstance3D.new()
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 3.3
	cyl.bottom_radius = 3.4
	cyl.height = 0.028
	cyl.radial_segments = 24
	disc.mesh = cyl
	disc.material_override = med_mat
	disc.position = Vector3(0.0, 0.012, 0.0)
	add_child(disc)


func _build_north_archway_and_banner() -> void:
	var stone_mat: ShaderMaterial = _make_stone_mat(Color(0.35, 0.33, 0.36, 1.0), Vector2(1.2, 0.6))
	var arch: Node3D = Node3D.new()
	arch.position = Vector3(0.0, 0.0, -15.3)
	add_child(arch)

	# Массивные каменные пилоны готической арки
	for sx: float in [-4.0, 4.0]:
		var pillar: MeshInstance3D = MeshInstance3D.new()
		var p_box: BoxMesh = BoxMesh.new()
		p_box.size = Vector3(1.8, 7.2, 1.8)
		pillar.mesh = p_box
		pillar.material_override = stone_mat
		pillar.position = Vector3(sx, 3.6, 0.0)
		arch.add_child(pillar)

	# Верхняя перемычка арки и зубчатый карниз
	var lintel: MeshInstance3D = MeshInstance3D.new()
	var l_box: BoxMesh = BoxMesh.new()
	l_box.size = Vector3(10.6, 1.4, 1.7)
	lintel.mesh = l_box
	lintel.material_override = stone_mat
	lintel.position = Vector3(0.0, 7.4, 0.0)
	arch.add_child(lintel)

	# Багровое знамя с золотым крестом, свисающее с арки (как на референсе!)
	var banner_mat: StandardMaterial3D = StandardMaterial3D.new()
	banner_mat.albedo_color = Color(0.46, 0.09, 0.08, 1.0)
	banner_mat.roughness = 0.94
	banner_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var banner: MeshInstance3D = MeshInstance3D.new()
	var b_box: BoxMesh = BoxMesh.new()
	b_box.size = Vector3(1.9, 3.8, 0.08)
	banner.mesh = b_box
	banner.material_override = banner_mat
	banner.position = Vector3(0.0, 4.8, 0.88)
	arch.add_child(banner)

	var gold_mat: StandardMaterial3D = StandardMaterial3D.new()
	gold_mat.albedo_color = Color(0.76, 0.62, 0.34, 1.0)
	gold_mat.roughness = 0.6
	for dims: Array in [[Vector3(0.18, 2.0, 0.11), Vector3(0.0, 5.0, 0.9)], [Vector3(1.05, 0.18, 0.11), Vector3(0.0, 5.35, 0.9)]]:
		var cross: MeshInstance3D = MeshInstance3D.new()
		var c_box: BoxMesh = BoxMesh.new()
		c_box.size = dims[0] as Vector3
		cross.mesh = c_box
		cross.material_override = gold_mat
		cross.position = dims[1] as Vector3
		arch.add_child(cross)


func _build_corner_braziers() -> void:
	var stone_mat: ShaderMaterial = _make_stone_mat(Color(0.32, 0.30, 0.33, 1.0))
	var iron_mat: StandardMaterial3D = StandardMaterial3D.new()
	iron_mat.albedo_color = Color(0.16, 0.15, 0.17, 1.0)
	iron_mat.metallic = 0.75
	iron_mat.roughness = 0.45

	var fire_mat: StandardMaterial3D = StandardMaterial3D.new()
	fire_mat.albedo_color = Color(1.0, 0.56, 0.16, 1.0)
	fire_mat.emission_enabled = true
	fire_mat.emission = Color(1.0, 0.42, 0.08, 1.0)
	fire_mat.emission_energy_multiplier = 3.2

	var corners: Array[Vector3] = [
		Vector3(-12.6, 0.0, -12.6),
		Vector3(12.6, 0.0, -12.6),
		Vector3(-12.6, 0.0, 12.6),
		Vector3(12.6, 0.0, 12.6),
	]
	for pos: Vector3 in corners:
		var brazier: Node3D = Node3D.new()
		brazier.position = pos
		add_child(brazier)

		var ped: MeshInstance3D = MeshInstance3D.new()
		var p_box: BoxMesh = BoxMesh.new()
		p_box.size = Vector3(1.3, 1.4, 1.3)
		ped.mesh = p_box
		ped.material_override = stone_mat
		ped.position = Vector3(0.0, 0.7, 0.0)
		brazier.add_child(ped)

		var bowl: MeshInstance3D = MeshInstance3D.new()
		var b_cyl: CylinderMesh = CylinderMesh.new()
		b_cyl.top_radius = 0.68
		b_cyl.bottom_radius = 0.38
		b_cyl.height = 0.45
		b_cyl.radial_segments = 8
		bowl.mesh = b_cyl
		bowl.material_override = iron_mat
		bowl.position = Vector3(0.0, 1.62, 0.0)
		brazier.add_child(bowl)

		var flame: MeshInstance3D = MeshInstance3D.new()
		var f_cyl: CylinderMesh = CylinderMesh.new()
		f_cyl.top_radius = 0.06
		f_cyl.bottom_radius = 0.44
		f_cyl.height = 0.78
		f_cyl.radial_segments = 6
		flame.mesh = f_cyl
		flame.material_override = fire_mat
		flame.position = Vector3(0.0, 2.1, 0.0)
		brazier.add_child(flame)

		var light: OmniLight3D = OmniLight3D.new()
		light.light_color = Color(1.0, 0.56, 0.22, 1.0)
		light.light_energy = 3.6
		light.omni_range = 17.5
		light.position = Vector3(0.0, 2.65, 0.0)
		brazier.add_child(light)
		_brazier_lights.append(light)

		# Искры огня, поднимающиеся в ночное небо
		var sparks: CPUParticles3D = CPUParticles3D.new()
		var sp_mesh: BoxMesh = BoxMesh.new()
		sp_mesh.size = Vector3(0.06, 0.06, 0.06)
		sp_mesh.material = fire_mat
		sparks.mesh = sp_mesh
		sparks.amount = 10
		sparks.lifetime = 1.6
		sparks.direction = Vector3.UP
		sparks.spread = 22.0
		sparks.initial_velocity_min = 1.1
		sparks.initial_velocity_max = 2.4
		sparks.gravity = Vector3(0.0, 0.4, 0.0)
		sparks.position = Vector3(0.0, 2.0, 0.0)
		brazier.add_child(sparks)


func _build_distant_viaducts_and_cliffs() -> void:
	var cliff_mat: StandardMaterial3D = StandardMaterial3D.new()
	cliff_mat.albedo_color = Color(0.16, 0.18, 0.24, 1.0)
	cliff_mat.roughness = 0.96

	# Каменный фундамент бастиона, уходящий глубоко в туманную пропасть
	var base: MeshInstance3D = MeshInstance3D.new()
	var b_box: BoxMesh = BoxMesh.new()
	b_box.size = Vector3(33.2, 34.0, 33.2)
	base.mesh = b_box
	base.material_override = cliff_mat
	base.position = Vector3(0.0, -18.0, 0.0)
	add_child(base)

	# Далёкие готические виадуки и опоры мостов в пропасти (с севера, запада и востока)
	var bridges: Array[Dictionary] = [
		{"pos": Vector3(0.0, -0.8, -36.0), "size": Vector3(9.0, 1.4, 40.0)},
		{"pos": Vector3(-34.0, -3.5, -18.0), "size": Vector3(34.0, 1.6, 7.5)},
		{"pos": Vector3(36.0, -4.5, 8.0), "size": Vector3(36.0, 1.6, 7.5)},
	]
	for br: Dictionary in bridges:
		var deck: MeshInstance3D = MeshInstance3D.new()
		var d_box: BoxMesh = BoxMesh.new()
		d_box.size = br["size"] as Vector3
		deck.mesh = d_box
		deck.material_override = cliff_mat
		deck.position = br["pos"] as Vector3
		add_child(deck)

	# Массивные опоры-башни в тумане пропасти
	var towers: Array[Vector3] = [
		Vector3(-28.0, -12.0, -30.0),
		Vector3(28.0, -14.0, -32.0),
		Vector3(-34.0, -16.0, 16.0),
		Vector3(34.0, -15.0, 22.0),
		Vector3(0.0, -18.0, -46.0),
	]
	for tp: Vector3 in towers:
		var tower: MeshInstance3D = MeshInstance3D.new()
		var t_box: BoxMesh = BoxMesh.new()
		t_box.size = Vector3(5.5, 36.0, 5.5)
		tower.mesh = t_box
		tower.material_override = cliff_mat
		tower.position = tp
		add_child(tower)


func _build_dead_tree_and_statue() -> void:
	var bark_mat: StandardMaterial3D = StandardMaterial3D.new()
	bark_mat.albedo_color = Color(0.14, 0.11, 0.10, 1.0)
	bark_mat.roughness = 0.96

	# Искривлённое мёртвое дерево у северо-западного парапета (как на референсе!)
	var tree: Node3D = Node3D.new()
	tree.position = Vector3(-13.8, 0.0, -14.0)
	add_child(tree)

	var branches: Array[Array] = [
		[Vector3(0.0, 2.2, 0.0), Vector3(0.12, 0.0, -0.15), 0.34, 0.20, 4.6],
		[Vector3(-0.7, 4.4, 0.4), Vector3(0.45, 0.3, 0.55), 0.16, 0.04, 3.2],
		[Vector3(0.9, 4.8, -0.2), Vector3(-0.35, -0.2, -0.62), 0.15, 0.04, 3.0],
		[Vector3(0.2, 5.2, 0.7), Vector3(0.55, 0.1, -0.22), 0.12, 0.03, 2.6],
	]
	for br: Array in branches:
		var mi: MeshInstance3D = MeshInstance3D.new()
		var cyl: CylinderMesh = CylinderMesh.new()
		cyl.bottom_radius = float(br[2])
		cyl.top_radius = float(br[3])
		cyl.height = float(br[4])
		cyl.radial_segments = 6
		mi.mesh = cyl
		mi.material_override = bark_mat
		mi.position = br[0] as Vector3
		mi.rotation = br[1] as Vector3
		tree.add_child(mi)

	# Каменная статуя стража в капюшоне на западном парапете (как на референсе!)
	var statue_mat: StandardMaterial3D = StandardMaterial3D.new()
	statue_mat.albedo_color = Color(0.26, 0.25, 0.28, 1.0)
	statue_mat.roughness = 0.92
	var statue: Node3D = Node3D.new()
	statue.position = Vector3(-15.7, 1.1, -4.5)
	add_child(statue)

	var robe: MeshInstance3D = MeshInstance3D.new()
	var r_cyl: CylinderMesh = CylinderMesh.new()
	r_cyl.bottom_radius = 0.52
	r_cyl.top_radius = 0.34
	r_cyl.height = 2.6
	r_cyl.radial_segments = 7
	robe.mesh = r_cyl
	robe.material_override = statue_mat
	robe.position = Vector3(0.0, 1.3, 0.0)
	statue.add_child(robe)

	var hood: MeshInstance3D = MeshInstance3D.new()
	var h_cyl: CylinderMesh = CylinderMesh.new()
	h_cyl.bottom_radius = 0.30
	h_cyl.top_radius = 0.10
	h_cyl.height = 0.65
	h_cyl.radial_segments = 6
	hood.mesh = h_cyl
	hood.material_override = statue_mat
	hood.position = Vector3(0.0, 2.85, 0.0)
	statue.add_child(hood)
