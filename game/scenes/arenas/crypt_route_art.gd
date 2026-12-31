extends RefCounted
## Detail meshes are combined per material and per room. Layout owns colliders.

const SURFACE := preload("res://scenes/arenas/crypt_route_surface.gdshader")
const BANNER := preload("res://scenes/arenas/crypt_route_banner.gdshader")

var _batches: Dictionary[Material, SurfaceTool] = {}
var _iron := _material(Color("#393632"), Vector2(5, 6), 0.67, 0.58)
var _bronze := _material(Color("#9c7044"), Vector2(5, 6), 0.52, 0.53)
var _timber := _material(Color("#614732"), Vector2(13, 0.42), 0.0, 0.88)
var _red_fabric := _fabric(Color("#671923"))
var _dark_fabric := _fabric(Color("#242b3a"))
var _ink := _material(Color("#24202e"), Vector2(18, 3), 0.0, 0.96)
var _limestone := _material(Color("#80736b"), Vector2(3.0, 4.0), 0.0, 0.78)
var _slate := _material(Color("#384654"), Vector2(3.6, 4.0), 0.0, 0.78)
var _leaves := _material(Color("#48583c"), Vector2(2.2, 1.9), 0.0, 0.94)
var _fire := _material(Color("#6d2e25"), Vector2(5, 8), 0.08, 0.72, Color("#f76a1b"), 2.6)
var _enamel := _material(Color("#326c71"), Vector2(8, 9), 0.18, 0.63)
var _rng := RandomNumberGenerator.new()


func dress(room: Node3D, index: int, run_seed: int, width: float, depth: float,
		north_doors: Array[int], west_doors: Array[int], east_doors: Array[int]) -> void:
	_rng.seed = run_seed ^ (43951 + index * 821)
	match index:
		0: _entry(room, depth, north_doors)
		1: _garden(room)
		2: _archive(room, width)
		3: _cistern(room, width)
		4: _forge(room, width)
		5: _viaduct(room, width, west_doors, east_doors)
		6: _royal(room, depth, north_doors)
		7: _shrine(room)
	for material: Material in _batches:
		var mesh := MeshInstance3D.new()
		mesh.mesh = _batches[material].commit()
		mesh.material_override = material
		room.add_child(mesh)
	_batches.clear()


func _entry(room: Node3D, depth: float, north_doors: Array[int]) -> void:
	for sign_x: int in [-1, 1]:
		var place := Vector3(sign_x * 8.1, 0, 7.45)
		_barrel(place, 0.43, 0.92)
		_barrel(place + Vector3(0.44 * sign_x, 0, -0.91), 0.36, 0.75)
		_wall_banner(room, Vector3(sign_x * 8.7, 4.2, -depth * 0.5 + 0.325), 1.15, 2.50, _red_fabric)
		_clip_light(room, Vector3(sign_x * 5.9, 1.52, -5.7), Color("#ff823c"), 2.05, 7.3)
	for j: int in 8:
		_box(Vector3(0, 0.013, 6.9 - j * 1.6), Vector3(0.38, 0.025, 0.058), _bronze)
	for j: int in 5:
		for side: int in [-1, 1]:
			_box(Vector3(side * (0.92 + j * 0.27), 0.013, 7.35), Vector3(0.14, 0.022, 0.14), _limestone)
	for side: int in [-1, 1]:
		var x: float = side * 4.2
		if not _wall_clear(north_doors, x, 0.65):
			x = side * 7.1
		var wall := Vector3(x, 3.65, -depth * 0.5 + 0.49)
		for mount: float in [-0.45, 0.45]:
			_box(wall + Vector3(mount, 0, -0.10), Vector3(0.12, 0.16, 0.25), _iron)
		_bar(wall + Vector3.LEFT * 0.53, wall + Vector3.RIGHT * 0.53, 0.071, _iron)
		for i: int in 4:
			_link(wall + Vector3(0, -0.15 - i * 0.18, 0.03), i)
		_box(wall + Vector3(0, -0.99, 0.11), Vector3(0.62, 0.34, 0.10), _bronze)
	for p: Vector3 in [Vector3(-8.2, 0, 4.2), Vector3(-6.8, 0, -2.0), Vector3(7.7, 0, 3.1)]:
		_stem_cluster(p, 0.43, 8)


func _garden(room: Node3D) -> void:
	for side: int in [-1, 1]:
		for z: float in [-3.3, 3.3]:
			_stem_cluster(Vector3(side * 3.0, 0.41, z), 0.92, 26)
		for z: float in [-6.0, -2.0, 2.0, 6.0]:
			var at := Vector3(side * 7.3, 2.42, z - 0.46)
			for offset: float in [-0.30, 0.30]:
				var pin: Vector3 = at + Vector3(0, 0.02, offset)
				_bar(pin, Vector3(pin.x, 3.85, pin.z), 0.036, _iron)
			_box(at, Vector3(0.13, 0.16, 0.71), _bronze)
			for stem: int in 4:
				var p: Vector3 = at + Vector3(_rng.randf_range(-0.25, 0.25), 0.28 + stem * 0.21, 0.012)
				_bar(p, p + Vector3(_rng.randf_range(-0.25, 0.25), 0.31, -0.05), 0.022, _leaves)
		_clip_light(room, Vector3(side * 7.85, 2.8, 0), Color("#dcaa63"), 1.64, 8.7)
	for side: int in [-1, 1]:
		for z: float in [-5.0, 1.0, 5.0]:
			var eave := Vector3(side * 8.65, 3.79, z)
			_beam(eave + Vector3(0, 0, -0.90), eave + Vector3(0, 0, 0.90), 0.16, _timber)
			for i: int in 8:
				var p: Vector3 = eave + Vector3(_rng.randf_range(-0.15, 0.12), 0, i * 0.21 - 0.75)
				var drop: float = _rng.randf_range(0.19, 0.68)
				_bar(p, p + Vector3(-side * 0.18, -drop, 0.15), 0.025, _leaves)
				_box(p + Vector3(-side * 0.19, -drop, 0.16), Vector3(0.11, 0.13, 0.026), _leaves,
					Basis(Vector3.BACK, side * 0.31))
	for z: int in range(-8, 9, 2):
		for x: int in [-1, 1]:
			_box(Vector3(x * 1.16, 0.014, z), Vector3(0.18, 0.027, 1.4), _limestone)


func _archive(room: Node3D, width: float) -> void:
	for z: float in [-4.3, 4.3]:
		_hanging_lamp(room, Vector3(0, 3.74, z), 5.52, Color("#efbb82"), 2.45)
	for side: int in [-1, 1]:
		for z: float in [-3.65, 3.65]:
			var at := Vector3(side * 5.4, 1.053, z)
			for j: int in 3:
				_candle(at + Vector3(side * 0.52, -0.078, 0.66 + j * 0.15), 0.13 + 0.045 * j)
			_clip_light(room, at + Vector3(side * 0.42, 0.46, 0.63), Color("#ffbf7e"), 1.06, 4.1)
		for z: float in [-5.4, 0.0, 5.4]:
			var panel := Vector3(side * (width * 0.5 - 0.45), 3.33, z)
			_box(panel, Vector3(0.095, 1.75, 0.95), _slate)
			_box(panel + Vector3(-side * 0.057, -0.84, 0), Vector3(0.095, 0.10, 1.10), _bronze)


func _cistern(room: Node3D, width: float) -> void:
	for side: int in [-1, 1]:
		for z: float in [-5.65, 5.65]:
			var p := Vector3(side * 7.6, 0.52, z)
			for cross: int in [-1, 1]:
				for j: int in 7:
					_box(p + Vector3(cross * 1.86, 0.019, (j - 3) * 0.39), Vector3(0.14, 0.052, 0.24), _enamel)
			var spout: Vector3 = p + Vector3(side * 1.56, 1.13, -1.60)
			var elbow := Vector3(spout.x + side * 0.17, 2.87, spout.z)
			var feed := Vector3(side * (width * 0.5 - 0.30), 2.87, spout.z)
			_bar(feed, elbow, 0.136, _bronze)
			_bar(elbow, spout + Vector3(side * 0.08, 0, 0), 0.116, _bronze)
			_box(feed, Vector3(0.18, 0.53, 0.51), _iron)
			_band(elbow, 0.155, 0.155, 0.20, _iron, 10)
			_clip_light(room, p + Vector3.UP * 0.73, Color("#69b9c9"), 1.23, 5.2)
			var jet: Vector3 = spout + Vector3(-side * 0.48, -0.02, 0)
			for i: int in 3:
				var offset: float = i * 0.021 - 0.021
				_bar(jet + Vector3(0, 0, offset), jet + Vector3(-side * 0.36, -1.27, offset * 1.7), 0.015, _enamel)
			for i: int in 4:
				var ring: float = 0.16 + i * 0.14
				_ripple(jet + Vector3(-side * 0.36, -1.221, 0), ring)
	for z: int in range(-8, 9, 4):
		_box(Vector3(0, 0.035, z), Vector3(2.81, 0.018, 0.44), _slate)
		for i: int in 14:
			_box(Vector3((i - 6.5) * 0.19, 0.049, z), Vector3(0.06, 0.022, 0.36), _iron)


func _forge(room: Node3D, width: float) -> void:
	for z: float in [-7.0, 0.0, 7.0]:
		_ceiling_frame(Vector3(0, 4.23, z), width - 1.10, 1.04)
		for side: int in [-1, 1]:
			_box(Vector3(side * (width * 0.5 - 0.55), 4.78, z), Vector3(0.40, 1.03, 0.38), _timber)
	_hanging_lamp(room, Vector3(0, 3.38, 0.0), 4.24, Color("#ffa468"), 2.84)
	_hanging_lamp(room, Vector3(0, 3.38, 7.0), 4.24, Color("#ffb37d"), 2.42)
	for side: int in [-1, 1]:
		var throat := Vector3(side * (width * 0.5 - 2.0), 0, -3.50)
		_box(throat + Vector3.UP * 0.83, Vector3(1.38, 0.98, 0.15), _fire)
		_box(throat + Vector3.UP * 0.34, Vector3(1.67, 0.10, 0.31), _bronze)
		for i: int in 9:
			var angle: float = i * PI / 8.0
			var block := Vector3(cos(angle) * 0.86, 1.11 + sin(angle) * 0.64, 0.09)
			_box(throat + block, Vector3(0.36, 0.22, 0.29), _iron, Basis(Vector3.BACK, angle))
		for j: int in 7:
			_bar(throat + Vector3((j - 3) * 0.169, 0.33, 0.17),
				throat + Vector3((j - 3) * 0.169, 1.19, 0.17), 0.027, _iron)
			_box(throat + Vector3((j - 3) * 0.19, 0.41 + _rng.randf_range(-0.04, 0.085), 0.23),
				Vector3(0.15, 0.14, 0.14), _fire)
		_clip_light(room, throat + Vector3(0, 0.85, 1.1), Color("#ff7b37"), 4.3, 9.0, true)
		_embers(room, throat + Vector3(0, 0.79, 0.28))
		var flue := throat + Vector3(0, 4.1, -1.02)
		_band(flue + Vector3.UP * 0.62, 0.34, 0.48, 1.34, _iron, 12)
		for y: float in [0.12, 0.79, 1.08]:
			_band(flue + Vector3.UP * y, 0.50, 0.50, 0.10, _bronze, 12)
		for i: int in 4:
			var pin := throat + Vector3(-0.88 + i * 0.58, 2.12, 0.047)
			_box(pin, Vector3(0.15, 0.15, 0.12), _bronze, Basis(Vector3.BACK, PI * 0.25))
		_clip_light(room, throat + Vector3(-side * 2.6, 4.4, 2.4), Color("#a6c1f3"), 1.25, 12.0)
		var bench := Vector3(side * 4.45, 0.99, 2.0)
		_clip_light(room, bench + Vector3(-side * 0.82, 1.45, 0.82), Color("#e6b98b"), 1.58, 4.7)
		_bar(bench + Vector3(-0.48, 0.08, 0.58), bench + Vector3(0.31, 0.08, 0.89), 0.037, _timber)
		_box(bench + Vector3(0.32, 0.09, 0.89), Vector3(0.24, 0.12, 0.28), _iron)
		for z: float in [-5.9, 5.9]:
			_box(Vector3(side * 8.34, 5.16, z), Vector3(0.16, 0.18, 0.16), _iron)
			for j: int in 11:
				_link(Vector3(side * 8.34, 5.04 - j * 0.16, z), j)
	for z: int in range(-7, 9):
		for s: int in [-1, 1]:
			_box(Vector3(s * 2.47, 0.013, z), Vector3(0.083, 0.032, 0.86), _iron)


func _viaduct(room: Node3D, width: float, west_doors: Array[int], east_doors: Array[int]) -> void:
	for side: int in [-1, 1]:
		var doors: Array[int] = west_doors if side < 0 else east_doors
		for z: float in [-6.0, -2.0, 2.0, 6.0]:
			if not _wall_clear(doors, z, 1.0):
				continue
			var cap := Vector3(side * 10.0, 2.65, z)
			_band(cap + Vector3.UP * 0.18, 0.26, 0.51, 0.37, _limestone, 8)
			_band(cap + Vector3.UP * 0.42, 0.035, 0.28, 0.15, _bronze, 8)
			for j: int in 3:
				_box(cap + Vector3(-side * 0.73, -0.18 - j * 0.22, 0), Vector3(0.08, 0.11, 0.21), _bronze)
		for z: float in [-5.0, 5.0]:
			_clip_light(room, Vector3(side * 6.1, 1.95, z), Color("#ff9454"), 2.0, 6.8)
		for j: int in range(-7, 8):
			_box(Vector3(side * 1.92, 0.013, j), Vector3(0.12, 0.022, 0.65), _limestone)
		for j: int in 5:
			var z: float = -6.8 + j * 3.4
			if not _wall_clear(doors, z, 0.92):
				continue
			var at := Vector3(side * width * 0.5, 1.73, z)
			_bar(at + Vector3(0, 0.53, -0.82), at + Vector3(0, 0.53, 0.82), 0.058, _iron)
			for offset: float in [-0.82, 0.82]:
				_bar(at + Vector3(0, 0, offset), at + Vector3(0, 0.53, offset), 0.064, _bronze)
	_clip_light(room, Vector3(0, 7.2, 0), Color("#809fda"), 2.8, 15.0)


func _royal(room: Node3D, depth: float, north_doors: Array[int]) -> void:
	var rear: float = -depth * 0.5 + 0.52
	_wall_crest(Vector3(0, 3.72, rear + 0.13))
	_clip_light(room, Vector3(0, 4.45, rear + 2.35), Color("#efad74"), 2.35, 12.0)
	for side: int in [-1, 1]:
		for x: float in [5.0, 8.55]:
			if _wall_clear(north_doors, side * x, 0.86):
				_wall_banner(room, Vector3(side * x, 5.12 if x < 6.0 else 4.4, rear - 0.195),
					1.36, 3.57, _red_fabric if x < 6.0 else _dark_fabric)
		for z: float in [-6.4, 7.2]:
			var p := Vector3(side * 8.05, 4.79, z)
			_box(p, Vector3(1.76, 0.25, 1.74), _bronze)
			_box(p + Vector3(-side * 0.78, -2.28, 0), Vector3(0.08, 3.7, 0.30), _slate)
			_clip_light(room, Vector3(side * 6.2, 1.65, z), Color("#ff9354"), 2.1, 9.0, z < 0.0)
		for z: int in range(-7, 8):
			_box(Vector3(side * 1.62, 0.016, z), Vector3(0.044, 0.026, 0.87), _bronze)
		for z: int in [-8, -5, -2, 1, 4, 7]:
			for i: int in 3:
				_box(Vector3(side * (1.24 + i * 0.13), 0.017, z + i * 0.11), Vector3(0.05, 0.019, 0.28),
					_bronze, Basis(Vector3.UP, side * -0.47))
	_box(Vector3(0, 0.011, -1.1), Vector3(3.15, 0.018, 13.45), _ink)
	for x: float in [-3.02, 3.02]:
		for i: int in 5:
			_candle(Vector3(x + i * 0.12 - 0.26, 0.0, -8.6), 0.20 + i * 0.04)
		_clip_light(room, Vector3(x, 0.82, -8.55), Color("#ffb268"), 1.3, 4.6)
	_clip_light(room, Vector3(0, 2.72, -10.10), Color("#ff6340"), 5.1, 11.0, true)




func _ripple(at: Vector3, radius: float) -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = radius
	ring.outer_radius = radius + 0.019
	ring.rings = 14
	ring.ring_segments = 5
	_add(ring, _enamel, Transform3D(Basis.IDENTITY.scaled(Vector3(1, 0.17, 1)), at))


func _ceiling_frame(at: Vector3, span: float, rise: float) -> void:
	var left: Vector3 = at + Vector3.LEFT * (span * 0.5)
	var right: Vector3 = at + Vector3.RIGHT * (span * 0.5)
	var peak: Vector3 = at + Vector3.UP * rise
	_beam(left, right, 0.23, _timber)
	_beam(left, peak, 0.25, _timber)
	_beam(right, peak, 0.25, _timber)
	_beam(at, peak, 0.16, _iron)
	for side: int in [-1, 1]:
		var inner: Vector3 = at + Vector3(side * span * 0.17, 0.0, 0.0)
		var upper: Vector3 = at + Vector3(side * span * 0.30, rise * 0.4, 0.0)
		_beam(inner, upper, 0.14, _timber)
		_box(inner + Vector3.BACK * 0.135, Vector3(0.30, 0.21, 0.045), _iron)


func _beam(from: Vector3, to: Vector3, thickness: float, material: Material) -> void:
	var span: Vector3 = to - from
	_box((from + to) * 0.5, Vector3(thickness, span.length(), thickness),
		material, Basis(Quaternion(Vector3.UP, span.normalized())))


func _hanging_lamp(room: Node3D, at: Vector3, ceiling: float, tint: Color, energy: float) -> void:
	for i: int in 10:
		_link(at + Vector3.UP * (0.25 + (ceiling - at.y - 0.25) * i / 9.0), i)
	_band(at, 0.35, 0.20, 0.19, _iron, 10)
	_band(at + Vector3.UP * 0.104, 0.28, 0.28, 0.028, _fire, 12)
	for i: int in 6:
		var angle: float = i * TAU / 6.0
		var point := Vector3(cos(angle), 0.1, sin(angle)) * 0.32
		_bar(at + point, at + Vector3.UP * 0.43 + point * 0.42, 0.026, _bronze)
	_clip_light(room, at + Vector3.DOWN * 0.05, tint, energy, 10.1)


func _shrine(room: Node3D) -> void:
	for side: int in [-1, 1]:
		for i: int in 4:
			_candle(Vector3(side * (0.74 + 0.11 * i), 0.28, 3.13 + i * 0.11), 0.11 + 0.045 * i)
		var upper := Vector3(side * 3.35, 2.85, 6.07)
		_wall_banner(room, upper, 0.80, 1.88, _dark_fabric)
		_clip_light(room, Vector3(side * 3.1, 3.1, 4.1), Color("#ecd0a3"), 1.35, 6.1)
		for i: int in 6:
			_box(Vector3(side * (0.58 + 0.26 * i), 0.015, 0.18), Vector3(0.22, 0.025, 0.12), _bronze)


func _wall_crest(at: Vector3) -> void:
	for i: int in 18:
		var angle: float = i * TAU / 18.0
		var point := Vector3(cos(angle), sin(angle), 0) * 1.13
		_box(at + point, Vector3(0.19, 0.40, 0.14), _bronze, Basis(Vector3.BACK, angle))
	_crown_relief(at + Vector3.BACK * 0.10)
	for side: int in [-1, 1]:
		for i: int in 5:
			var p := at + Vector3(side * (0.58 + i * 0.12), -0.41 + i * 0.17, 0.12)
			_bar(p, p + Vector3(-side * 0.22, 0.18, 0), 0.026, _bronze)


func _crown_relief(at: Vector3) -> void:
	_box(at, Vector3(1.53, 0.82, 0.095), _slate)
	_box(at + Vector3(0, -0.21, 0.065), Vector3(1.26, 0.11, 0.087), _bronze)
	for i: int in [-1, 0, 1]:
		var p := at + Vector3(i * 0.31, -0.18, 0.067)
		_bar(p, p + Vector3(-0.075, 0.31, 0), 0.051, _bronze)
		_bar(p + Vector3(-0.075, 0.31, 0), p + Vector3(0.071, 0.49 - absf(i) * 0.071, 0), 0.048, _bronze)


static func _wall_clear(doors: Array[int], point: float, margin: float) -> bool:
	for door: int in doors:
		if absf(door - point) <= 3.0 + margin:
			return false
	return true


func _wall_banner(room: Node3D, wall: Vector3, width: float, length: float, textile: ShaderMaterial) -> void:
	var rod: Vector3 = wall + Vector3.BACK * 0.18
	for side: int in [-1, 1]:
		var hook: Vector3 = wall + Vector3(side * width * 0.45, 0, 0)
		_box(hook, Vector3(0.13, 0.21, 0.11), _iron)
		_bar(hook, hook + Vector3.BACK * 0.18, 0.072, _bronze)
	_banner(room, rod, width, length, textile)


func _banner(room: Node3D, at: Vector3, width: float, length: float, textile: ShaderMaterial) -> void:
	_bar(at + Vector3.LEFT * width * 0.62, at + Vector3.RIGHT * width * 0.62, 0.048, _bronze)
	const COLUMNS: int = 18
	const ROWS: int = 12
	var cloth := SurfaceTool.new()
	cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row: int in ROWS + 1:
		for column: int in COLUMNS + 1:
			var u: float = float(column) / COLUMNS
			var v: float = float(row) / ROWS
			var torn: float = smoothstep(0.68, 1.0, v) * sin(u * 39.0 + cos(u * 14.0)) * 0.077
			var cut: float = (1.0 - absf(u - 0.5) * 0.27) * length
			cloth.set_uv(Vector2(u, v))
			cloth.set_normal(Vector3.BACK)
			cloth.add_vertex(Vector3((u - 0.5) * width, -v * cut + torn, sin(u * 16.0) * 0.055))
	for row: int in ROWS:
		for column: int in COLUMNS:
			var top: int = row * (COLUMNS + 1) + column
			var bottom: int = top + COLUMNS + 1
			for i: int in [top, top + 1, bottom, top + 1, bottom + 1, bottom]:
				cloth.add_index(i)
	var canvas := MeshInstance3D.new()
	canvas.mesh = cloth.commit()
	canvas.material_override = textile
	canvas.position = at
	room.add_child(canvas)


static func _fabric(tone: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = BANNER
	material.set_shader_parameter("cloth", tone)
	return material


func _barrel(at: Vector3, radius: float, height: float) -> void:
	_band(at + Vector3.UP * height * 0.23, radius, radius * 0.83, height * 0.46, _timber, 12)
	_band(at + Vector3.UP * height * 0.72, radius * 0.83, radius, height * 0.54, _timber, 12)
	for t: float in [0.20, 0.49, 0.79]:
		var ring: float = lerpf(radius, radius * 0.83, absf(t - 0.5) * 2.0) + 0.011
		_band(at + Vector3.UP * height * t, ring, ring, 0.054, _iron, 12)


func _candle(at: Vector3, height: float) -> void:
	_band(at + Vector3.UP * height * 0.5, 0.028, 0.036, height, _limestone, 8)
	_band(at + Vector3.UP * (height + 0.04), 0.005, 0.025, 0.068, _fire, 7)


func _stem_cluster(at: Vector3, radius: float, count: int) -> void:
	for i: int in count:
		var p := at + Vector3(_rng.randf_range(-radius, radius), 0, _rng.randf_range(-radius * 0.45, radius * 0.45))
		var tip := Vector3(_rng.randf_range(-0.13, 0.13), _rng.randf_range(0.17, 0.59), _rng.randf_range(-0.11, 0.11))
		_bar(p, p + tip, _rng.randf_range(0.017, 0.035), _leaves)


func _link(at: Vector3, index: int) -> void:
	var shape := TorusMesh.new()
	shape.inner_radius = 0.068
	shape.outer_radius = 0.108
	shape.rings = 8
	shape.ring_segments = 5
	var axes := Basis(Vector3.UP, (index % 2) * PI * 0.5) * Basis(Vector3.RIGHT, PI * 0.5)
	_add(shape, _iron, Transform3D(axes.scaled(Vector3(1, 1.35, 1)), at))


func _box(at: Vector3, size: Vector3, material: Material, axes: Basis = Basis.IDENTITY) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add(mesh, material, Transform3D(axes, at))


func _band(at: Vector3, top: float, bottom: float, height: float, material: Material, segments: int) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 0
	_add(mesh, material, Transform3D(Basis.IDENTITY, at))


func _bar(start: Vector3, end: Vector3, radius: float, material: Material) -> void:
	var delta: Vector3 = end - start
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius * 0.75
	mesh.bottom_radius = radius
	mesh.height = delta.length()
	mesh.radial_segments = 6
	mesh.rings = 0
	_add(mesh, material, Transform3D(Basis(Quaternion(Vector3.UP, delta.normalized())), (start + end) * 0.5))


func _add(mesh: Mesh, material: Material, transform: Transform3D) -> void:
	if not _batches.has(material):
		var batch := SurfaceTool.new()
		batch.begin(Mesh.PRIMITIVE_TRIANGLES)
		_batches[material] = batch
	_batches[material].append_from(mesh, 0, transform)


func _embers(room: Node3D, at: Vector3) -> void:
	var emitter := CPUParticles3D.new()
	var fleck := BoxMesh.new()
	fleck.size = Vector3(0.045, 0.045, 0.045)
	fleck.material = _fire
	emitter.mesh = fleck
	emitter.amount = 18
	emitter.lifetime = 1.12
	emitter.direction = Vector3.UP
	emitter.spread = 27.0
	emitter.initial_velocity_min = 0.58
	emitter.initial_velocity_max = 2.05
	emitter.gravity = Vector3(0.1, -0.5, 0)
	emitter.scale_amount_min = 0.48
	emitter.scale_amount_max = 1.0
	room.add_child(emitter)
	emitter.position = at


static func _clip_light(room: Node3D, at: Vector3, tint: Color, energy: float, reach: float, shadow: bool = false) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.6
	lamp.shadow_enabled = shadow
	room.add_child(lamp)
	lamp.position = at


static func _material(tint: Color, grain: Vector2, metalness: float, roughness: float,
		glow: Color = Color.BLACK, power: float = 0.0) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SURFACE
	material.set_shader_parameter("tint", tint)
	material.set_shader_parameter("grain_scale", grain)
	material.set_shader_parameter("metalness", metalness)
	material.set_shader_parameter("base_roughness", roughness)
	material.set_shader_parameter("glow", glow)
	material.set_shader_parameter("glow_power", power)
	return material
