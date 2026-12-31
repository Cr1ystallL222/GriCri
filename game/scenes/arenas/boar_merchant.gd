extends Node3D
## Seated merchant, facing the customer on the local +Z axis.

var _hide := _surface(Color("#866355"), 0.91)
var _cheek := _surface(Color("#a57868"), 0.86)
var _snout := _surface(Color("#bb8a77"), 0.80)
var _inner_ear := _surface(Color("#9f6861"), 0.92)
var _hoof := _surface(Color("#302528"), 0.73)
var _bristle := _surface(Color("#493b37"), 0.94)
var _coat := _surface(Color("#39413e"), 0.96)
var _leather := _surface(Color("#664236"), 0.92)
var _ivory := _surface(Color("#d0b894"), 0.69)
var _brass := _surface(Color("#b18a4d"), 0.54, 0.62)
var _tinder := _surface(Color("#b48043"), 0.55)
var _wood := _surface(Color("#352722"), 0.96)


func _ready() -> void:
	_build_seat()
	_build_body()
	_build_head()


func _build_seat() -> void:
	_box(Vector3(0, 0.48, -0.07), Vector3(1.63, 0.18, 1.26), _wood)
	for side: int in [-1, 1]:
		for depth: float in [-0.53, 0.40]:
			_box(Vector3(side * 0.68, 0.22, depth), Vector3(0.19, 0.44, 0.19), _wood)
		_box(Vector3(side * 0.70, 0.20, -0.06), Vector3(0.10, 0.12, 0.90), _wood)


func _build_body() -> void:
	_oval(Vector3(0, 1.10, 0.06), Vector3(0.83, 0.64, 0.62), _coat)
	_oval(Vector3(0, 1.05, 0.31), Vector3(0.72, 0.51, 0.47), _leather)
	_oval(Vector3(0, 1.06, 0.42), Vector3(0.61, 0.43, 0.39), _leather)
	_oval(Vector3(0, 1.57, 0.28), Vector3(0.46, 0.28, 0.39), _hide)
	for side: int in [-1, 1]:
		_oval(Vector3(side * 0.47, 0.61, 0.27), Vector3(0.41, 0.28, 0.57), _coat, Vector3(0, side * 0.20, 0))
		_oval(Vector3(side * 0.58, 0.33, 0.68), Vector3(0.20, 0.28, 0.22), _hide)
		_oval(Vector3(side * 0.58, 0.12, 0.77), Vector3(0.22, 0.12, 0.26), _hoof)
		_oval(Vector3(side * 0.72, 1.47, 0.04), Vector3(0.30, 0.30, 0.34), _coat)
		_oval(Vector3(side * 0.83, 1.22, 0.36), Vector3(0.22, 0.25, 0.37), _hide, Vector3(-0.49, -side * 0.16, 0))
		_oval(Vector3(side * 0.79, 1.29, 0.79), Vector3(0.21, 0.135, 0.27), _cheek)
		for toe: int in [-1, 1]:
			_oval(Vector3(side * 0.79 + toe * 0.084, 1.28, 0.96), Vector3(0.081, 0.092, 0.105), _hoof)
		_rod(Vector3(side * 0.39, 1.64, 0.43), Vector3(side * 0.46, 1.26, 0.68), 0.055, 0.053, _leather)
		_box(Vector3(side * 0.44, 1.42, 0.61), Vector3(0.13, 0.13, 0.06), _brass)


func _build_head() -> void:
	_oval(Vector3(0, 1.90, 0.25), Vector3(0.48, 0.46, 0.43), _hide)
	_oval(Vector3(0, 1.69, 0.44), Vector3(0.44, 0.22, 0.36), _cheek)
	_oval(Vector3(0, 1.88, 0.62), Vector3(0.34, 0.20, 0.37), _cheek, Vector3(-0.20, 0, 0))
	_oval(Vector3(0, 1.86, 0.91), Vector3(0.28, 0.17, 0.12), _snout, Vector3(-0.18, 0, 0))
	for side: int in [-1, 1]:
		_oval(Vector3(side * 0.105, 1.88, 1.018), Vector3(0.057, 0.044, 0.017), _hoof)
		_oval(Vector3(side * 0.34, 1.78, 0.58), Vector3(0.22, 0.20, 0.25), _cheek)
		_oval(Vector3(side * 0.274, 2.035, 0.591), Vector3(0.112, 0.068, 0.043), _hoof)
		_oval(Vector3(side * 0.249, 2.034, 0.629), Vector3(0.036, 0.037, 0.015), _tinder)
		_oval(Vector3(side * 0.246, 2.034, 0.642), Vector3(0.013, 0.022, 0.009), _hoof)
		_oval(Vector3(side * 0.271, 2.105, 0.568), Vector3(0.161, 0.055, 0.064), _bristle, Vector3(0, 0, side * 0.22))
		_oval(Vector3(side * 0.435, 2.25, 0.24), Vector3(0.15, 0.28, 0.086), _hide, Vector3(-0.21, -side * 0.27, -side * 0.33))
		_oval(Vector3(side * 0.466, 2.28, 0.309), Vector3(0.078, 0.174, 0.028), _inner_ear, Vector3(-0.21, -side * 0.27, -side * 0.33))
		var tusk: Array[Vector3] = [Vector3(side * 0.30, 1.67, 0.72), Vector3(side * 0.40, 1.73, 0.80),
			Vector3(side * 0.455, 1.84, 0.79), Vector3(side * 0.458, 1.97, 0.76)]
		for i: int in tusk.size() - 1:
			_rod(tusk[i], tusk[i + 1], 0.080 - i * 0.022, 0.058 - i * 0.023, _ivory)
		for i: int in 3:
			_rod(Vector3(side * 0.35, 1.89 - i * 0.055, 0.74), Vector3(side * (0.50 + i * 0.01), 1.88 - i * 0.066, 0.73), 0.017, 0.005, _bristle)
	_oval(Vector3(0, 1.72, 0.814), Vector3(0.24, 0.026, 0.043), _hoof)
	for i: int in 7:
		var x: float = (i - 3) * 0.071
		_rod(Vector3(x, 2.25, 0.28), Vector3(x * 1.12, 2.45 - absf(x) * 0.31, 0.095), 0.036, 0.006, _bristle)
	var hoop := TorusMesh.new()
	hoop.inner_radius = 0.059
	hoop.outer_radius = 0.083
	hoop.rings = 12
	hoop.ring_segments = 6
	_mesh(hoop, Vector3(0.55, 2.16, 0.303), _brass).rotation.x = PI * 0.5


func _oval(at: Vector3, radii: Vector3, surface: Material, angles: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var shape := SphereMesh.new()
	shape.radius = 1.0
	shape.height = 2.0
	shape.radial_segments = 12
	shape.rings = 6
	var part: MeshInstance3D = _mesh(shape, at, surface)
	part.scale = radii
	part.rotation = angles
	return part


func _rod(start: Vector3, end: Vector3, base: float, tip: float, surface: Material) -> void:
	var shape := CylinderMesh.new()
	shape.bottom_radius = base
	shape.top_radius = tip
	shape.height = start.distance_to(end)
	shape.radial_segments = 7
	var part: MeshInstance3D = _mesh(shape, (start + end) * 0.5, surface)
	part.basis = Basis(Quaternion(Vector3.UP, start.direction_to(end)))


func _box(at: Vector3, extent: Vector3, surface: Material) -> void:
	var shape := BoxMesh.new()
	shape.size = extent
	_mesh(shape, at, surface)


func _mesh(shape: Mesh, at: Vector3, surface: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.material_override = surface
	part.position = at
	add_child(part)
	return part


static func _surface(color: Color, roughness: float, metal: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metal
	return material
