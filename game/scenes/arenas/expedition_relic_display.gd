extends Node3D

const Illustration := preload("res://scenes/ui/relic_illustration.gd")
const PIXEL_TO_METERS: float = 0.0145
const RISE_TIME: float = 0.52
const HEIGHT: float = 2.24

static var _meshes: Dictionary[String, ArrayMesh] = {}
static var _surface: StandardMaterial3D

var relic_id: String
var _model: MeshInstance3D
var _elapsed: float = 0.0


func present(id: String) -> void:
	relic_id = id
	_model = MeshInstance3D.new()
	_model.mesh = mesh_for(id)
	_model.position.y = 0.84
	_model.rotation = Vector3(-0.15, 0.0, 0.10)
	_model.scale = Vector3.ONE * 0.34
	add_child(_model)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("#eed0a6")
	lamp.light_energy = 0.35
	lamp.omni_range = 2.45
	lamp.position = Vector3(0, 2.83, 0.60)
	add_child(lamp)


func _process(delta: float) -> void:
	_elapsed += delta
	var rise: float = smoothstep(0.0, RISE_TIME, _elapsed)
	_model.position.y = lerpf(0.84, HEIGHT, rise) + sin(_elapsed * 2.15) * 0.048 * rise
	_model.scale = Vector3.ONE * lerpf(0.34, 1.0, rise)
	_model.rotation.y = _elapsed * 0.83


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
