extends RefCounted
## Detail meshes are combined per material and per room. Layout owns colliders.

const SURFACE := preload("res://scenes/arenas/crypt_route_surface.gdshader")

var _batches: Dictionary[Material, SurfaceTool] = {}
var _iron := _material(Color("#393632"), Vector2(5, 6), 0.67, 0.58)
var _bronze := _material(Color("#9c7044"), Vector2(5, 6), 0.52, 0.53)
var _timber := _material(Color("#614732"), Vector2(13, 0.42), 0.0, 0.88)
var _red := _material(Color("#661c29"), Vector2(15, 3), 0.0, 0.96)
var _ink := _material(Color("#24202e"), Vector2(18, 3), 0.0, 0.96)
var _limestone := _material(Color("#80736b"), Vector2(3.0, 4.0), 0.0, 0.78)
var _slate := _material(Color("#384654"), Vector2(3.6, 4.0), 0.0, 0.78)
var _leaves := _material(Color("#48583c"), Vector2(2.2, 1.9), 0.0, 0.94)
var _fire := _material(Color("#6d2e25"), Vector2(5, 8), 0.08, 0.72, Color("#f76a1b"), 2.6)
var _enamel := _material(Color("#326c71"), Vector2(8, 9), 0.18, 0.63)
var _rng := RandomNumberGenerator.new()


func dress(room: Node3D, index: int, run_seed: int) -> void:
	_rng.seed = run_seed ^ (43951 + index * 821)
	match index:
		0: _entry(room)
		1: _garden(room)
		2: _archive(room)
		3: _cistern(room)
		4: _forge(room)
		5: _viaduct(room)
		6: _royal(room)
	for material: Material in _batches:
		var mesh := MeshInstance3D.new()
		mesh.mesh = _batches[material].commit()
		mesh.material_override = material
		room.add_child(mesh)
	_batches.clear()


func _entry(room: Node3D) -> void:
	for sign_x: int in [-1, 1]:
		var place := Vector3(sign_x * 8.1, 0, 7.45)
		_barrel(place, 0.43, 0.92)
		_barrel(place + Vector3(0.44 * sign_x, 0, -0.91), 0.36, 0.75)
		_banner(Vector3(sign_x * 8.7, 4.2, -8.57), 1.15, 2.50, _red)
		_clip_light(room, Vector3(sign_x * 5.9, 1.52, -5.7), Color("#ff823c"), 2.05, 7.3)
	for j: int in 8:
		_box(Vector3(0, 0.013, 6.9 - j * 1.6), Vector3(0.38, 0.025, 0.058), _bronze)
	for j: int in 5:
		for side: int in [-1, 1]:
			_box(Vector3(side * (0.92 + j * 0.27), 0.013, 7.35), Vector3(0.14, 0.022, 0.14), _limestone)
	for p: Vector3 in [Vector3(-8.2, 0, 4.2), Vector3(-6.8, 0, -2.0), Vector3(7.7, 0, 3.1)]:
		_stem_cluster(p, 0.43, 8)


func _garden(room: Node3D) -> void:
	for side: int in [-1, 1]:
		for z: float in [-3.3, 3.3]:
			_stem_cluster(Vector3(side * 3.0, 0.41, z), 0.92, 26)
		for z: float in [-6.0, -2.0, 2.0, 6.0]:
			var at := Vector3(side * 7.3, 2.42, z - 0.46)
			_box(at, Vector3(0.71, 0.16, 0.07), _bronze)
			for stem: int in 4:
				var p: Vector3 = at + Vector3(_rng.randf_range(-0.25, 0.25), 0.28 + stem * 0.21, 0.012)
				_bar(p, p + Vector3(_rng.randf_range(-0.25, 0.25), 0.31, -0.05), 0.022, _leaves)
		_clip_light(room, Vector3(side * 7.85, 2.8, 0), Color("#dcaa63"), 1.64, 8.7)
	for z: int in range(-8, 9, 2):
		for x: int in [-1, 1]:
			_box(Vector3(x * 1.16, 0.014, z), Vector3(0.18, 0.027, 1.4), _limestone)


func _archive(room: Node3D) -> void:
	for side: int in [-1, 1]:
		for z: float in [-4.8, 4.8]:
			var at := Vector3(side * 5.4, 1.053, z)
			_box(at, Vector3(0.22, 0.04, 1.35), _slate)
			_box(at + Vector3(0, 0.03, -0.31), Vector3(0.51, 0.033, 0.11), _bronze)
			for j: int in 5:
				_box(at + Vector3(-0.22 + j * 0.11, 0.031, 0.25), Vector3(0.057, 0.019, 0.21), _bronze)
			for j: int in 3:
				_candle(at + Vector3(0.42, 0.03, 0.38 + j * 0.18), 0.16 + 0.045 * j)
			_clip_light(room, at + Vector3(0.33, 0.55, 0.55), Color("#ffbf7e"), 1.06, 4.1)
		for z: float in [-5.4, 0.0, 5.4]:
			var panel := Vector3(side * 8.62, 2.38, z)
			_box(panel, Vector3(0.095, 1.75, 0.95), _slate)
			_box(panel + Vector3(-side * 0.057, -0.84, 0), Vector3(0.095, 0.10, 1.10), _bronze)


func _cistern(room: Node3D) -> void:
	for side: int in [-1, 1]:
		for z: float in [-5.65, 5.65]:
			var p := Vector3(side * 7.6, 0.52, z)
			for cross: int in [-1, 1]:
				for j: int in 7:
					_box(p + Vector3(cross * 1.86, 0.019, (j - 3) * 0.39), Vector3(0.14, 0.052, 0.24), _enamel)
			var spout: Vector3 = p + Vector3(side * 1.56, 1.13, -1.60)
			_bar(spout + Vector3(side * 2.55, 0.7, 0), spout, 0.11, _bronze)
			_bar(spout, spout + Vector3(-side * 0.51, 0, 0), 0.108, _bronze)
			_clip_light(room, p + Vector3.UP * 0.73, Color("#69b9c9"), 1.23, 5.2)
	for z: int in range(-8, 9, 4):
		_box(Vector3(0, 0.035, z), Vector3(2.81, 0.018, 0.44), _slate)
		for i: int in 14:
			_box(Vector3((i - 6.5) * 0.19, 0.049, z), Vector3(0.06, 0.022, 0.36), _iron)


func _forge(room: Node3D) -> void:
	for side: int in [-1, 1]:
		var throat := Vector3(side * 8.0, 0, -3.50)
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
		var bench := Vector3(side * 4.45, 0.99, 2.0)
		_band(bench + Vector3.UP * 0.10, 0.23, 0.31, 0.22, _iron, 8)
		_box(bench + Vector3(0.08, 0.26, 0), Vector3(0.82, 0.13, 0.32), _iron)
		_bar(bench + Vector3(-0.45, 0.26, 0), bench + Vector3(-0.14, 0.26, 0), 0.105, _iron)
		_bar(bench + Vector3(-0.48, 0.08, 0.58), bench + Vector3(0.31, 0.08, 0.89), 0.037, _timber)
		_box(bench + Vector3(0.32, 0.09, 0.89), Vector3(0.24, 0.12, 0.28), _iron)
		for z: float in [-5.9, 5.9]:
			for j: int in 9:
				_link(Vector3(side * 8.34, 4.77 - j * 0.205, z), j)
	for z: int in range(-7, 9):
		for s: int in [-1, 1]:
			_box(Vector3(s * 2.47, 0.013, z), Vector3(0.083, 0.032, 0.86), _iron)


func _viaduct(room: Node3D) -> void:
	for side: int in [-1, 1]:
		for z: float in [-6.0, -2.0, 2.0, 6.0]:
			var at := Vector3(side * 9.87, 2.62, z)
			_band(at + Vector3.UP * 0.13, 0.26, 0.51, 0.37, _limestone, 8)
			_band(at + Vector3.UP * 0.48, 0.035, 0.28, 0.36, _bronze, 8)
			for j: int in 3:
				_box(at + Vector3(-side * 0.70, -0.19 - j * 0.29, 0), Vector3(0.064, 0.11, 0.21), _bronze)
		for z: float in [-5.0, 5.0]:
			_clip_light(room, Vector3(side * 6.1, 1.95, z), Color("#ff9454"), 2.0, 6.8)
	for s: int in [-1, 1]:
		for j: int in range(-7, 8):
			_box(Vector3(s * 1.92, 0.013, j), Vector3(0.12, 0.022, 0.65), _limestone)
	_clip_light(room, Vector3(0, 7.2, 0), Color("#809fda"), 2.8, 15.0)


func _royal(room: Node3D) -> void:
	for side: int in [-1, 1]:
		for x: float in [5.0, 8.55]:
			_banner(Vector3(side * x, 5.12 if x < 6.0 else 4.4, -11.42), 1.36, 3.57, _red if x < 6.0 else _ink)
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
	_box(Vector3(0, 0.94, -10.43), Vector3(1.82, 0.45, 1.22), _slate)
	_box(Vector3(0, 1.185, -10.39), Vector3(1.35, 0.10, 0.84), _red)
	_box(Vector3(0, 2.12, -10.96), Vector3(1.79, 2.34, 0.43), _slate)
	_box(Vector3(0, 2.07, -10.715), Vector3(1.14, 1.47, 0.10), _red)
	_box(Vector3(0, 3.34, -10.89), Vector3(1.98, 0.20, 0.52), _bronze)
	for side: int in [-1, 1]:
		_box(Vector3(side * 0.78, 1.28, -10.15), Vector3(0.32, 0.72, 0.32), _slate)
		_box(Vector3(side * 0.76, 1.67, -10.39), Vector3(0.32, 0.17, 1.11), _bronze)
		_box(Vector3(side * 0.72, 2.26, -10.72), Vector3(0.09, 1.93, 0.11), _bronze)
		_band(Vector3(side * 0.74, 3.60, -10.89), 0.050, 0.16, 0.36, _bronze, 8)
	_crown_relief(Vector3(0, 3.02, -10.64))
	for x: float in [-3.02, 3.02]:
		for i: int in 5:
			_candle(Vector3(x + i * 0.12 - 0.26, 0.0, -8.6), 0.20 + i * 0.04)
		_clip_light(room, Vector3(x, 0.82, -8.55), Color("#ffb268"), 1.3, 4.6)
	_clip_light(room, Vector3(0, 2.72, -10.10), Color("#ff6340"), 5.1, 11.0, true)


func _crown_relief(at: Vector3) -> void:
	_box(at, Vector3(1.53, 0.82, 0.095), _slate)
	_box(at + Vector3(0, -0.21, 0.065), Vector3(1.26, 0.11, 0.087), _bronze)
	for i: int in [-1, 0, 1]:
		var p := at + Vector3(i * 0.31, -0.18, 0.067)
		_bar(p, p + Vector3(-0.075, 0.31, 0), 0.051, _bronze)
		_bar(p + Vector3(-0.075, 0.31, 0), p + Vector3(0.071, 0.49 - absf(i) * 0.071, 0), 0.048, _bronze)


func _banner(at: Vector3, width: float, length: float, textile: Material) -> void:
	_bar(at + Vector3.LEFT * width * 0.64, at + Vector3.RIGHT * width * 0.64, 0.048, _bronze)
	for i: int in 9:
		var x: float = at.x + (i - 4.0) * width / 9.0
		var drop: float = length - absf(i - 4.0) * 0.106 - _rng.randf_range(0, 0.09)
		var billow: float = sin(i * 1.7) * 0.072
		var p := Vector3(x, at.y - drop * 0.5, at.z + billow)
		_box(p, Vector3(width / 9.0 + 0.012, drop, 0.038), textile)
		if i in [0, 1, 7, 8]:
			_box(p + Vector3(0, 0, 0.024), Vector3(0.022, drop * 0.95, 0.012), _bronze)
	_crown_relief(at + Vector3(0, -length * 0.37, 0.125))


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
