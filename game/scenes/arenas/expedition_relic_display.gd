extends Node3D

const Illustration := preload("res://scenes/ui/relic_illustration.gd")
const PIXEL_TO_METERS: float = 0.0145
const RISE_DELAY: float = 0.16
const RISE_TIME: float = 0.52
const HEIGHT: float = 2.24

static var _meshes: Dictionary[String, ArrayMesh] = {}
static var _surface: StandardMaterial3D

var relic_id: String
var _model: MeshInstance3D
var _elapsed: float = 0.0
var _started: bool = false
var _glow: OmniLight3D
var _motes: CPUParticles3D
var _mist: CPUParticles3D


func present(id: String) -> void:
	relic_id = id
	_model = MeshInstance3D.new()
	_model.mesh = mesh_for(id)
	_model.position.y = 0.84
	_model.rotation = Vector3(-0.15, 0.0, 0.10)
	_model.scale = Vector3.ONE * 0.34
	_model.hide()
	add_child(_model)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("#eed0a6")
	lamp.light_energy = 0.35
	lamp.omni_range = 2.45
	lamp.position = Vector3(0, 2.83, 0.60)
	add_child(lamp)

	_glow = OmniLight3D.new()
	_glow.name = "RelicGlow"
	_glow.light_color = Color("#d6a5a7")
	_glow.light_energy = 0.0
	_glow.omni_range = 1.95
	_glow.omni_attenuation = 1.5
	add_child(_glow)
	_motes = _make_particles(false)
	_mist = _make_particles(true)


func can_collect() -> bool:
	return _elapsed >= RISE_DELAY + RISE_TIME


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < RISE_DELAY:
		return
	if not _started:
		_started = true
		_model.show()
	var active_time: float = _elapsed - RISE_DELAY
	var rise: float = smoothstep(0.0, RISE_TIME, active_time)
	_model.position.y = lerpf(0.84, HEIGHT, rise) + sin(active_time * 2.15) * 0.048 * rise
	_model.scale = Vector3.ONE * lerpf(0.34, 1.0, rise)
	_model.rotation.y = active_time * 0.83
	var wake: float = sin(rise * PI)
	_glow.position = _model.position + Vector3(0, 0.13, 0.26)
	_glow.light_energy = rise * (0.18 + 0.035 * sin(active_time * 2.15)) + wake * 0.51
	_motes.position = _model.position + Vector3.DOWN * 0.15
	if not _motes.emitting:
		_motes.emitting = true
	if not _mist.emitting and active_time < RISE_TIME:
		_mist.emitting = true


func _make_particles(mist: bool) -> CPUParticles3D:
	var emitter := CPUParticles3D.new()
	emitter.name = "RisingAsh" if mist else "RelicEmbers"
	emitter.emitting = false
	emitter.local_coords = false
	emitter.amount = 11 if mist else 18
	emitter.one_shot = mist
	emitter.explosiveness = 0.70 if mist else 0.16
	emitter.lifetime = 0.90 if mist else 1.42
	emitter.lifetime_randomness = 0.30
	emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	emitter.emission_sphere_radius = 0.20 if mist else 0.42
	emitter.direction = Vector3.UP
	emitter.spread = 27.0 if mist else 42.0
	emitter.initial_velocity_min = 0.49 if mist else 0.14
	emitter.initial_velocity_max = 0.92 if mist else 0.45
	emitter.gravity = Vector3(0.10, 0.06, 0.03)
	emitter.scale_amount_min = 0.53 if mist else 0.45
	emitter.scale_amount_max = 1.43 if mist else 1.08
	emitter.position.y = 0.91

	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.20, 0.62, 1.0])
	if mist:
		fade.colors = PackedColorArray([Color(0.46, 0.38, 0.53, 0.0), Color(0.47, 0.36, 0.52, 0.21),
			Color(0.37, 0.31, 0.44, 0.12), Color(0.31, 0.27, 0.36, 0.0)])
	else:
		fade.colors = PackedColorArray([Color(0.97, 0.65, 0.45, 0.0), Color(0.98, 0.73, 0.50, 0.84),
			Color(0.74, 0.47, 0.42, 0.57), Color(0.43, 0.29, 0.40, 0.0)])
	emitter.color_ramp = fade

	var surface := StandardMaterial3D.new()
	surface.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	surface.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	surface.vertex_color_use_as_albedo = true
	surface.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var quad := QuadMesh.new()
	quad.size = Vector2(0.44, 0.33) if mist else Vector2(0.041, 0.046)
	if mist:
		var texture := GradientTexture2D.new()
		texture.width = 32
		texture.height = 32
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(1.0, 0.5)
		var feather := Gradient.new()
		feather.offsets = PackedFloat32Array([0.0, 0.31, 1.0])
		feather.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
		texture.gradient = feather
		surface.albedo_texture = texture
	quad.material = surface
	emitter.mesh = quad
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(emitter)
	return emitter


static func mesh_for(id: String) -> ArrayMesh:
	if _meshes.has(id):
		return _meshes[id]
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_smooth_group(-1)
	var illustration := Illustration.new()
	for part: Dictionary in illustration.model_parts(id):
		_add_part(mesh, part)
	mesh.generate_normals()
	if _surface == null:
		_surface = StandardMaterial3D.new()
		_surface.vertex_color_use_as_albedo = true
		_surface.roughness = 0.72
		_surface.metallic = 0.18
		_surface.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.set_material(_surface)
	var finished: ArrayMesh = mesh.commit()
	_meshes[id] = finished
	return finished


static func _add_part(mesh: SurfaceTool, part: Dictionary) -> void:
	var points: PackedVector2Array = part["points"]
	var indices: PackedInt32Array = Geometry2D.triangulate_polygon(points)
	if indices.is_empty():
		return
	var color: Color = part["color"]
	var middle: float = part["depth_at"]
	var half_depth: float = float(part["thickness"]) * 0.5
	var bevel: bool = part["bevel"]
	var center := Vector2.ZERO
	for point: Vector2 in points:
		center += point
	center /= points.size()
	var rim: PackedVector2Array = points.duplicate()
	if bevel:
		for i: int in rim.size():
			rim[i] = points[i].lerp(center, 0.11)
	var lip: float = half_depth * 0.42 if bevel else 0.0
	for i: int in range(0, indices.size(), 3):
		var a: Vector2 = rim[indices[i]]
		var b: Vector2 = rim[indices[i + 1]]
		var c: Vector2 = rim[indices[i + 2]]
		_vertex(mesh, a, middle + half_depth, color)
		_vertex(mesh, c, middle + half_depth, color)
		_vertex(mesh, b, middle + half_depth, color)
		_vertex(mesh, a, middle - half_depth, color.darkened(0.13))
		_vertex(mesh, b, middle - half_depth, color.darkened(0.13))
		_vertex(mesh, c, middle - half_depth, color.darkened(0.13))
	for i: int in points.size():
		var j: int = (i + 1) % points.size()
		var front: float = middle + half_depth
		var back: float = middle - half_depth
		_strip(mesh, points[i], points[j], back + lip, points[i], points[j], front - lip,
			color.darkened(0.28))
		if bevel:
			_strip(mesh, points[i], points[j], front - lip, rim[i], rim[j], front, color.lightened(0.12))
			_strip(mesh, rim[i], rim[j], back, points[i], points[j], back + lip, color.darkened(0.13))


static func _strip(mesh: SurfaceTool, a: Vector2, b: Vector2, lower: float, c: Vector2, d: Vector2,
		upper: float, color: Color) -> void:
	_vertex(mesh, a, lower, color)
	_vertex(mesh, b, lower, color)
	_vertex(mesh, d, upper, color)
	_vertex(mesh, a, lower, color)
	_vertex(mesh, d, upper, color)
	_vertex(mesh, c, upper, color)


static func _vertex(mesh: SurfaceTool, point: Vector2, depth: float, color: Color) -> void:
	mesh.set_color(color.srgb_to_linear())
	mesh.add_vertex(Vector3(point.x * PIXEL_TO_METERS, -point.y * PIXEL_TO_METERS, depth))
