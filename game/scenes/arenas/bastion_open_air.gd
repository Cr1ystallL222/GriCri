class_name BastionOpenAir
extends Node3D

## Открытый готический бастион над туманной пропастью (по референсу):
## - полностью открытый каменный двор без старых внутренних перегородок и висящих факелов;
## - холодное пасмурное небо и туманная сине-серая пропасть с многоарочными готическими виадуками;
## - зубчатые парапеты, северная каменная арка со ступенями и багровым знаменем;
## - центральный резной каменный медальон-компас;
## - 4 ярусные жаровни с тёплым золотистым огнём (контраст тёплого и холодного света);
## - скрученное мёртвое дерево, статуя стража в капюшоне с посохом, сухая трава и ящики у стен.

const MASONRY_SHADER := preload("res://scenes/arenas/crypt_masonry.gdshader")

var _brazier_lights: Array[OmniLight3D] = []
var _time: float = 0.0


func _ready() -> void:
	_clear_old_indoor_clutter()
	_setup_overcast_chasm_sky()
	_build_bastion_parapets()
	_build_central_compass_medallion()
	_build_north_gate_arch_and_bridge()
	_build_corner_braziers()
	_build_arched_viaducts_in_mist()
	_build_gnarled_dead_tree()
	_build_hooded_guardian_statue()
	_build_perimeter_grass_and_crates()


func _process(delta: float) -> void:
	_time += delta
	for i: int in range(_brazier_lights.size()):
		var l: OmniLight3D = _brazier_lights[i]
		if is_instance_valid(l):
			var flicker: float = sin(_time * 8.7 + i * 2.1) * 0.32 + sin(_time * 16.4 + i * 3.7) * 0.16
			l.light_energy = 4.4 + flicker


func _clear_old_indoor_clutter() -> void:
	var arena: Node = get_parent()
	if arena == null:
		return

	# Убираем старые висящие настенные факелы и синие внутренние подсветки коридоров
	for node_name: String in ["Torches", "AisleFill"]:
		var n: Node = arena.get_node_or_null(node_name)
		if n is Node3D:
			(n as Node3D).visible = false

	var geom: Node = arena.get_node_or_null("Geometry")
	if geom == null:
		return

	# Скрываем старые высокие стены (оставляя их невидимый коллайдер границы, чтобы не падать в пропасть)
	for wall_name: String in ["NorthWall", "SouthWall", "WestWall", "EastWall"]:
		var w: Node = geom.get_node_or_null(wall_name)
		if w != null:
			var m: MeshInstance3D = w.get_node_or_null("Mesh") as MeshInstance3D
			if m != null:
				m.visible = false

	# Убираем внутренние перегородки, центральные колонны и старые гробницы — двор открыт как на фото!
	var hide_and_disable: Array[String] = [
		"Column1", "Column2",
		"WestScreen", "WestReturn", "EastScreen", "EastReturn",
		"TombFurnishings",
		"TombCollider0", "TombCollider1", "TombCollider2", "TombCollider3",
		"SpawnMarkNorthWest", "SpawnMarkSouthEast", "SpawnMarkNorthEast",
		"SpawnMarkSouthWest", "SpawnMarkNorth", "SpawnMarkSouth",
	]
	for item_name: String in hide_and_disable:
		var node: Node = geom.get_node_or_null(item_name)
		if node is Node3D:
			(node as Node3D).visible = false
		if node is CollisionObject3D:
			(node as CollisionObject3D).collision_layer = 0
			(node as CollisionObject3D).collision_mask = 0

	# Обновляем тон каменных плит пола под выветренный тёмно-серый камень с референса
	var floor_mesh: MeshInstance3D = geom.get_node_or_null("Floor/Mesh") as MeshInstance3D
	if floor_mesh != null:
		floor_mesh.material_override = _make_stone_mat(Color(0.30, 0.285, 0.295, 1.0), Vector2(1.85, 1.55))


func _setup_overcast_chasm_sky() -> void:
	var arena: Node = get_parent()
	if arena == null:
		return
	var world_env: WorldEnvironment = arena.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env != null:
		var env: Environment = Environment.new()
		var sky: Sky = Sky.new()
		var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
		# Точная палитра пасмурной сине-серой дымки пропасти с референса
		sky_mat.sky_top_color = Color(0.22, 0.26, 0.34, 1.0)
		sky_mat.sky_horizon_color = Color(0.34, 0.38, 0.46, 1.0)
		sky_mat.ground_bottom_color = Color(0.14, 0.17, 0.23, 1.0)
		sky_mat.ground_horizon_color = Color(0.30, 0.35, 0.43, 1.0)
		sky_mat.sky_curve = 0.22
		sky.sky_material = sky_mat

		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_sky_contribution = 0.65
		env.ambient_light_color = Color(0.48, 0.54, 0.66, 1.0)
		env.ambient_light_energy = 0.72
		env.fog_enabled = true
		env.fog_light_color = Color(0.28, 0.32, 0.40, 1.0)
		env.fog_light_energy = 0.95
		env.fog_density = 0.0155
		env.fog_aerial_perspective = 0.72
		world_env.environment = env

	# Холодный направленный свет неба с длинными мягкими тенями по двору
	var sky_light: DirectionalLight3D = DirectionalLight3D.new()
	sky_light.name = "OvercastSkyLight"
	sky_light.light_color = Color(0.74, 0.80, 0.94, 1.0)
	sky_light.light_energy = 0.95
	sky_light.shadow_enabled = true
	sky_light.rotation_degrees = Vector3(-42.0, 34.0, 0.0)
	add_child(sky_light)


func _make_stone_mat(col: Color, tile: Vector2 = Vector2(1.4, 0.6)) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = MASONRY_SHADER
	mat.set_shader_parameter("stone", col)
	mat.set_shader_parameter("tile_size", tile)
	return mat


func _make_solid_mat(col: Color, rough: float = 0.92, met: float = 0.0) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = rough
	mat.metallic = met
	return mat


func _add_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _build_bastion_parapets() -> void:
	var stone_mat: ShaderMaterial = _make_stone_mat(Color(0.36, 0.34, 0.36, 1.0), Vector2(1.3, 0.55))
	var trim_mat: StandardMaterial3D = _make_solid_mat(Color(0.28, 0.27, 0.30, 1.0), 0.9)
	var cliff_mat: ShaderMaterial = _make_stone_mat(Color(0.22, 0.23, 0.28, 1.0), Vector2(2.6, 1.8))

	# Массивное каменное основание бастиона с контрфорсами, уходящее в пропасть
	_add_box(self, Vector3(0.0, -16.5, 0.0), Vector3(33.4, 32.0, 33.4), cliff_mat)
	for side_x: float in [-16.6, 16.6]:
		for z: float in [-12.0, -4.0, 4.0, 12.0]:
			_add_box(self, Vector3(side_x, -12.0, z), Vector3(1.6, 25.0, 1.8), cliff_mat)
	for side_z: float in [-16.6, 16.6]:
		for x: float in [-12.0, -4.0, 4.0, 12.0]:
			_add_box(self, Vector3(x, -12.0, side_z), Vector3(1.8, 25.0, 1.6), cliff_mat)

	# 4 угловых массивных бастионных столба
	for cx: float in [-15.8, 15.8]:
		for cz: float in [-15.8, 15.8]:
			_add_box(self, Vector3(cx, 1.05, cz), Vector3(2.2, 2.1, 2.2), stone_mat)
			_add_box(self, Vector3(cx, 2.18, cz), Vector3(2.45, 0.22, 2.45), trim_mat)

	# Низкие зубчатые парапеты по периметру (северная сторона с проходом под аркой!)
	var sides: Array[Dictionary] = [
		{"pos": Vector3(0.0, 0.0, -15.8), "rot_y": 0.0, "gap": 4.2},
		{"pos": Vector3(0.0, 0.0, 15.8), "rot_y": 0.0, "gap": 0.0},
		{"pos": Vector3(-15.8, 0.0, 0.0), "rot_y": PI * 0.5, "gap": 0.0},
		{"pos": Vector3(15.8, 0.0, 0.0), "rot_y": PI * 0.5, "gap": 0.0},
	]
	for s: Dictionary in sides:
		var holder: Node3D = Node3D.new()
		holder.position = s["pos"] as Vector3
		holder.rotation.y = float(s["rot_y"])
		add_child(holder)

		var gap: float = float(s["gap"])
		if gap > 0.0:
			var seg_len: float = 15.0 - gap
			_add_box(holder, Vector3(-(gap + seg_len * 0.5), 0.55, 0.0), Vector3(seg_len, 1.1, 0.95), stone_mat)
			_add_box(holder, Vector3((gap + seg_len * 0.5), 0.55, 0.0), Vector3(seg_len, 1.1, 0.95), stone_mat)
		else:
			_add_box(holder, Vector3(0.0, 0.55, 0.0), Vector3(30.4, 1.1, 0.95), stone_mat)
			_add_box(holder, Vector3(0.0, 1.14, 0.0), Vector3(30.6, 0.14, 1.12), trim_mat)

		# Зубцы-мерлоны с фасками
		for i: int in range(-6, 7):
			var mx: float = i * 2.35
			if gap > 0.0 and absf(mx) < gap + 0.8:
				continue
			_add_box(holder, Vector3(mx, 1.48, 0.0), Vector3(1.18, 0.58, 0.96), stone_mat)
			_add_box(holder, Vector3(mx, 1.81, 0.0), Vector3(1.30, 0.12, 1.08), trim_mat)


func _build_central_compass_medallion() -> void:
	var dark_stone: StandardMaterial3D = _make_solid_mat(Color(0.24, 0.23, 0.26, 1.0), 0.94)
	var ridge_stone: StandardMaterial3D = _make_solid_mat(Color(0.36, 0.34, 0.36, 1.0), 0.88)

	# Круглая плита медальона вровень с полом
	var disc: MeshInstance3D = MeshInstance3D.new()
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 3.55
	cyl.bottom_radius = 3.65
	cyl.height = 0.032
	cyl.radial_segments = 32
	disc.mesh = cyl
	disc.material_override = dark_stone
	disc.position = Vector3(0.0, 0.014, 0.0)
	add_child(disc)

	# 3 концентрических резных кольца
	for r: float in [3.52, 2.55, 1.42]:
		var ring: MeshInstance3D = MeshInstance3D.new()
		var torus: TorusMesh = TorusMesh.new()
		torus.inner_radius = r - 0.14
		torus.outer_radius = r
		torus.rings = 32
		torus.ring_segments = 6
		ring.mesh = torus
		ring.material_override = ridge_stone
		ring.scale = Vector3(1.0, 0.18, 1.0)
		ring.position = Vector3(0.0, 0.024, 0.0)
		add_child(ring)

	# 8-лучевая каменная звезда-компас в центре медальона (как на референсе!)
	for k: int in range(4):
		var ang: float = k * (PI * 0.25)
		var ray_len: float = 4.6 if (k % 2 == 0) else 3.4
		_add_box(self, Vector3(0.0, 0.026, 0.0), Vector3(0.24, 0.022, ray_len), ridge_stone, Vector3(0.0, ang, 0.0))


func _build_north_gate_arch_and_bridge() -> void:
	var stone_mat: ShaderMaterial = _make_stone_mat(Color(0.37, 0.34, 0.35, 1.0), Vector2(1.15, 0.55))
	var trim_mat: StandardMaterial3D = _make_solid_mat(Color(0.28, 0.26, 0.29, 1.0), 0.9)
	var gate: Node3D = Node3D.new()
	gate.position = Vector3(0.0, 0.0, -15.4)
	add_child(gate)

	# 3 широкие каменные ступени к арке (как на фото)
	for step_i: int in range(3):
		var sy: float = 0.12 + step_i * 0.14
		var sz: float = 2.6 - step_i * 0.72
		_add_box(gate, Vector3(0.0, sy * 0.5, sz), Vector3(8.4, sy, 0.78), stone_mat)

	# Мощные ступенчатые пилоны арки с контрфорсами
	for sx: float in [-4.2, 4.2]:
		_add_box(gate, Vector3(sx, 3.6, 0.0), Vector3(2.2, 7.2, 2.2), stone_mat)
		_add_box(gate, Vector3(sx, 0.45, 0.0), Vector3(2.65, 0.9, 2.65), trim_mat)
		_add_box(gate, Vector3(sx, 7.35, 0.0), Vector3(2.55, 0.38, 2.55), trim_mat)
		# Внутренние полуколонны
		_add_box(gate, Vector3(sx * 0.74, 2.8, 0.0), Vector3(0.85, 5.6, 1.55), trim_mat)

	# Настоящая изогнутая каменная арка из 9 клинчатых блоков (вуссуаров)!
	var arch_center_y: float = 4.9
	var arch_r: float = 3.25
	for i: int in range(9):
		var t: float = float(i) / 8.0
		var a: float = lerpf(-PI * 0.46, PI * 0.46, t)
		var bx: float = sin(a) * arch_r
		var by: float = arch_center_y + cos(a) * arch_r * 0.72
		_add_box(gate, Vector3(bx, by, 0.0), Vector3(1.15, 0.82, 1.75), stone_mat, Vector3(0.0, 0.0, -a * 0.85))

	# Верхний массивный антаблемент и зубцы над аркой
	_add_box(gate, Vector3(0.0, 7.85, 0.0), Vector3(11.4, 1.15, 2.1), stone_mat)
	_add_box(gate, Vector3(0.0, 8.55, 0.0), Vector3(11.8, 0.25, 2.3), trim_mat)
	for mx: float in [-4.5, -2.25, 0.0, 2.25, 4.5]:
		_add_box(gate, Vector3(mx, 8.95, 0.0), Vector3(1.1, 0.65, 1.8), stone_mat)

	# Багровое знамя с золотым крестом, свисающее с арки (заострённый край)
	var banner_mat: StandardMaterial3D = _make_solid_mat(Color(0.45, 0.09, 0.08, 1.0), 0.94)
	banner_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add_box(gate, Vector3(0.0, 5.2, 1.05), Vector3(1.75, 3.2, 0.06), banner_mat)
	_add_box(gate, Vector3(0.0, 3.35, 1.05), Vector3(1.1, 0.85, 0.06), banner_mat, Vector3(0.0, 0.0, PI * 0.25))

	var gold_mat: StandardMaterial3D = _make_solid_mat(Color(0.76, 0.64, 0.36, 1.0), 0.55, 0.35)
	_add_box(gate, Vector3(0.0, 5.25, 1.10), Vector3(0.16, 1.9, 0.04), gold_mat)
	_add_box(gate, Vector3(0.0, 5.60, 1.10), Vector3(0.95, 0.16, 0.04), gold_mat)

	# Мост-дорога за северной аркой, уходящий в туман с двумя дальними жаровнями!
	_add_box(gate, Vector3(0.0, -0.35, -18.0), Vector3(8.8, 1.2, 34.0), stone_mat)
	for sx: float in [-4.2, 4.2]:
		_add_box(gate, Vector3(sx, 0.72, -18.0), Vector3(0.75, 1.0, 34.0), stone_mat)
	for bz: float in [-12.0, -24.0]:
		_spawn_brazier_at(Vector3(3.3, 0.25, -15.4 + bz), 0.82, false)


func _build_corner_braziers() -> void:
	# 2 у ступеней северной арки + 2 по южным углам двора (как на референсе!)
	var main_braziers: Array[Vector3] = [
		Vector3(-6.2, 0.0, -13.2),
		Vector3(6.2, 0.0, -13.2),
		Vector3(-11.8, 0.0, 11.4),
		Vector3(11.8, 0.0, 11.4),
	]
	for pos: Vector3 in main_braziers:
		_spawn_brazier_at(pos, 1.0, true)


func _spawn_brazier_at(pos: Vector3, sc: float, add_light: bool) -> void:
	var stone_mat: ShaderMaterial = _make_stone_mat(Color(0.35, 0.32, 0.33, 1.0))
	var iron_mat: StandardMaterial3D = _make_solid_mat(Color(0.15, 0.14, 0.16, 1.0), 0.48, 0.75)
	var fire_core: StandardMaterial3D = _make_solid_mat(Color(1.0, 0.76, 0.28, 1.0), 0.2)
	fire_core.emission_enabled = true
	fire_core.emission = Color(1.0, 0.62, 0.16, 1.0)
	fire_core.emission_energy_multiplier = 3.6

	var fire_outer: StandardMaterial3D = _make_solid_mat(Color(1.0, 0.38, 0.08, 0.82), 0.3)
	fire_outer.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fire_outer.emission_enabled = true
	fire_outer.emission = Color(1.0, 0.32, 0.05, 1.0)
	fire_outer.emission_energy_multiplier = 2.4

	var b: Node3D = Node3D.new()
	b.position = pos
	b.scale = Vector3.ONE * sc
	add_child(b)

	# Ступенчатый каменный постамент
	_add_box(b, Vector3(0.0, 0.22, 0.0), Vector3(1.65, 0.44, 1.65), stone_mat)
	_add_box(b, Vector3(0.0, 0.86, 0.0), Vector3(1.18, 0.90, 1.18), stone_mat)
	_add_box(b, Vector3(0.0, 1.38, 0.0), Vector3(1.42, 0.18, 1.42), stone_mat)

	# Кованая чаша жаровни
	var bowl: MeshInstance3D = MeshInstance3D.new()
	var b_cyl: CylinderMesh = CylinderMesh.new()
	b_cyl.top_radius = 0.66
	b_cyl.bottom_radius = 0.36
	b_cyl.height = 0.44
	b_cyl.radial_segments = 8
	bowl.mesh = b_cyl
	bowl.material_override = iron_mat
	bowl.position = Vector3(0.0, 1.66, 0.0)
	b.add_child(bowl)

	# Двойное пламя (ядро + внешний язык)
	for fl: Array in [[0.34, 0.72, 2.08, fire_core], [0.46, 0.96, 2.15, fire_outer]]:
		var flame: MeshInstance3D = MeshInstance3D.new()
		var f_cyl: CylinderMesh = CylinderMesh.new()
		f_cyl.top_radius = 0.04
		f_cyl.bottom_radius = float(fl[0])
		f_cyl.height = float(fl[1])
		f_cyl.radial_segments = 6
		flame.mesh = f_cyl
		flame.material_override = fl[3] as Material
		flame.position = Vector3(0.0, float(fl[2]), 0.0)
		b.add_child(flame)

	if add_light:
		var light: OmniLight3D = OmniLight3D.new()
		light.light_color = Color(1.0, 0.56, 0.20, 1.0)
		light.light_energy = 4.4
		light.omni_range = 19.5
		light.omni_attenuation = 1.15
		light.position = Vector3(0.0, 2.85, 0.0)
		b.add_child(light)
		_brazier_lights.append(light)

		var sparks: CPUParticles3D = CPUParticles3D.new()
		var sp_mesh: BoxMesh = BoxMesh.new()
		sp_mesh.size = Vector3(0.055, 0.055, 0.055)
		sp_mesh.material = fire_core
		sparks.mesh = sp_mesh
		sparks.amount = 14
		sparks.lifetime = 1.8
		sparks.direction = Vector3.UP
		sparks.spread = 26.0
		sparks.initial_velocity_min = 1.1
		sparks.initial_velocity_max = 2.6
		sparks.gravity = Vector3(0.0, 0.35, 0.0)
		sparks.position = Vector3(0.0, 2.15, 0.0)
		b.add_child(sparks)


func _build_arched_viaducts_in_mist() -> void:
	var stone_mat: ShaderMaterial = _make_stone_mat(Color(0.24, 0.26, 0.32, 1.0), Vector2(2.4, 1.2))
	# 3 настоящих многоарочных каменных виадука в туманной пропасти (слева, на северо-западе и на юго-западе)
	_build_viaduct(Vector3(-34.0, -2.5, -24.0), Vector3(0.0, 0.35, 0.0), 4, 11.0, stone_mat)
	_build_viaduct(Vector3(-28.0, -1.2, 18.0), Vector3(0.0, -0.45, 0.0), 3, 10.5, stone_mat)
	_build_viaduct(Vector3(36.0, -3.8, -14.0), Vector3(0.0, 1.35, 0.0), 3, 12.0, stone_mat)


func _build_viaduct(origin: Vector3, rot: Vector3, arches: int, span: float, mat: Material) -> void:
	var v: Node3D = Node3D.new()
	v.position = origin
	v.rotation = rot
	add_child(v)

	var total_len: float = arches * span
	# Полотно моста + зубчатые парапеты по краям
	_add_box(v, Vector3(0.0, 0.0, 0.0), Vector3(total_len + 4.0, 1.6, 6.2), mat)
	for sz: float in [-2.85, 2.85]:
		_add_box(v, Vector3(0.0, 1.35, sz), Vector3(total_len + 4.0, 1.1, 0.55), mat)

	# Массивные опоры-быки, уходящие в пропасть
	for p: int in range(arches + 1):
		var px: float = -total_len * 0.5 + p * span
		_add_box(v, Vector3(px, -16.0, 0.0), Vector3(2.4, 32.0, 6.4), mat)

	# Каменные арки между опорами
	for a_idx: int in range(arches):
		var cx: float = -total_len * 0.5 + (a_idx + 0.5) * span
		var arch_r: float = (span - 2.2) * 0.5
		for s: int in range(7):
			var t: float = float(s) / 6.0
			var ang: float = lerpf(-PI * 0.45, PI * 0.45, t)
			var bx: float = cx + sin(ang) * arch_r
			var by: float = -arch_r * 0.9 + cos(ang) * arch_r * 0.82
			_add_box(v, Vector3(bx, by, 0.0), Vector3(1.65, 1.1, 5.8), mat, Vector3(0.0, 0.0, -ang))


func _build_gnarled_dead_tree() -> void:
	var bark_mat: StandardMaterial3D = _make_solid_mat(Color(0.14, 0.12, 0.11, 1.0), 0.96)
	var tree: Node3D = Node3D.new()
	tree.position = Vector3(-12.6, 0.0, -13.6)
	add_child(tree)

	var limbs: Array[Array] = [
		[Vector3(0.0, 1.8, 0.0), Vector3(0.16, 0.0, -0.18), 0.42, 0.25, 3.8],
		[Vector3(-0.35, 3.7, 0.25), Vector3(0.28, 0.1, 0.35), 0.25, 0.14, 2.6],
		[Vector3(-1.35, 4.9, 0.75), Vector3(0.55, 0.3, 0.72), 0.14, 0.04, 2.9],
		[Vector3(-2.35, 5.6, 1.10), Vector3(0.25, 0.0, 1.05), 0.07, 0.02, 1.8],
		[Vector3(0.45, 4.1, -0.15), Vector3(-0.22, -0.1, -0.58), 0.19, 0.07, 2.8],
		[Vector3(1.45, 5.2, -0.55), Vector3(-0.42, 0.2, -0.95), 0.09, 0.02, 2.2],
		[Vector3(0.10, 4.8, 0.55), Vector3(0.65, 0.0, -0.15), 0.12, 0.03, 2.4],
		[Vector3(0.85, 3.2, 0.45), Vector3(0.45, -0.2, -0.78), 0.11, 0.03, 2.1],
	]
	for b: Array in limbs:
		var mi: MeshInstance3D = MeshInstance3D.new()
		var cyl: CylinderMesh = CylinderMesh.new()
		cyl.bottom_radius = float(b[2])
		cyl.top_radius = float(b[3])
		cyl.height = float(b[4])
		cyl.radial_segments = 6
		mi.mesh = cyl
		mi.material_override = bark_mat
		mi.position = b[0] as Vector3
		mi.rotation = b[1] as Vector3
		tree.add_child(mi)


func _build_hooded_guardian_statue() -> void:
	var stone: StandardMaterial3D = _make_solid_mat(Color(0.25, 0.24, 0.27, 1.0), 0.9)
	var iron: StandardMaterial3D = _make_solid_mat(Color(0.15, 0.15, 0.17, 1.0), 0.55, 0.7)

	var st: Node3D = Node3D.new()
	st.position = Vector3(-15.5, 1.15, -4.2)
	st.rotation.y = PI * 0.5
	add_child(st)

	# Ступенчатый пьедестал на парапете
	_add_box(st, Vector3(0.0, 0.28, 0.0), Vector3(1.5, 0.56, 1.5), stone)
	# Плащ/роба + плечи + капюшон + посох стража (как на фото!)
	var robe: MeshInstance3D = MeshInstance3D.new()
	var rc: CylinderMesh = CylinderMesh.new()
	rc.bottom_radius = 0.52; rc.top_radius = 0.30; rc.height = 2.4; rc.radial_segments = 8
	robe.mesh = rc; robe.material_override = stone; robe.position = Vector3(0.0, 1.75, 0.0)
	st.add_child(robe)

	_add_box(st, Vector3(0.0, 2.75, 0.0), Vector3(0.92, 0.38, 0.48), stone)

	var hood: MeshInstance3D = MeshInstance3D.new()
	var hc: CylinderMesh = CylinderMesh.new()
	hc.bottom_radius = 0.28; hc.top_radius = 0.08; hc.height = 0.65; hc.radial_segments = 7
	hood.mesh = hc; hood.material_override = stone; hood.position = Vector3(0.0, 3.22, 0.02)
	st.add_child(hood)

	# Длинный посох в правой руке статуи
	var staff: MeshInstance3D = MeshInstance3D.new()
	var sc: CylinderMesh = CylinderMesh.new()
	sc.bottom_radius = 0.035; sc.top_radius = 0.035; sc.height = 3.2; sc.radial_segments = 6
	staff.mesh = sc; staff.material_override = iron; staff.position = Vector3(0.46, 2.15, 0.25)
	st.add_child(staff)


func _build_perimeter_grass_and_crates() -> void:
	var grass_mat: StandardMaterial3D = _make_solid_mat(Color(0.38, 0.32, 0.20, 1.0), 0.96)
	grass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var wood_mat: StandardMaterial3D = _make_solid_mat(Color(0.24, 0.17, 0.12, 1.0), 0.95)

	# Пучки сухой золотисто-бурой травы вдоль парапетов и у жаровен (как на референсе!)
	var grass_clusters: Array[Vector3] = [
		Vector3(-13.8, 0.0, -9.5), Vector3(-13.6, 0.0, -1.5), Vector3(-13.8, 0.0, 6.2),
		Vector3(13.6, 0.0, -9.8), Vector3(13.8, 0.0, -2.0), Vector3(13.5, 0.0, 7.5),
		Vector3(-7.8, 0.0, -13.6), Vector3(7.6, 0.0, -13.4),
		Vector3(-6.4, 0.0, 13.8), Vector3(5.8, 0.0, 13.6),
		Vector3(-10.5, 0.0, 12.2), Vector3(10.8, 0.0, -12.0),
	]
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4242
	for center: Vector3 in grass_clusters:
		for _i: int in range(9):
			var offset: Vector3 = Vector3(rng.randf_range(-1.4, 1.4), 0.0, rng.randf_range(-1.4, 1.4))
			var h: float = rng.randf_range(0.32, 0.72)
			var rot: Vector3 = Vector3(rng.randf_range(-0.28, 0.28), rng.randf_range(0.0, TAU), rng.randf_range(-0.28, 0.28))
			_add_box(self, center + offset + Vector3(0.0, h * 0.45, 0.0), Vector3(0.08, h, 0.02), grass_mat, rot)

	# Старые деревянные ящики вдоль парапетов (вне центральной зоны боя!)
	var crates: Array[Array] = [
		[Vector3(-14.2, 0.42, -6.4), Vector3(0.9, 0.84, 0.9), 0.12],
		[Vector3(-13.9, 0.34, -5.2), Vector3(0.75, 0.68, 0.75), -0.25],
		[Vector3(14.1, 0.42, -8.5), Vector3(0.95, 0.84, 0.95), 0.3],
		[Vector3(13.8, 0.34, 8.8), Vector3(0.8, 0.68, 0.8), -0.18],
		[Vector3(-8.4, 0.40, 14.3), Vector3(0.85, 0.80, 0.85), 0.08],
	]
	for cr: Array in crates:
		_add_box(self, cr[0] as Vector3, cr[1] as Vector3, wood_mat, Vector3(0.0, float(cr[2]), 0.0))
