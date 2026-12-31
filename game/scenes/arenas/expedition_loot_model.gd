extends Node3D

var _steel := _surface(Color("#adb6b4"), 0.62)
var _brass := _surface(Color("#bd9259"), 0.62)
var _cloth := _surface(Color("#614144"), 0.0)
var _glint := _surface(Color("#c89259"), 0.35)
var _wood := _surface(Color("#4b342a"), 0.0)


func build(kind: String, item_id: String) -> void:
	_glint.emission_enabled = true
	_glint.emission = Color("#d4a774")
	_glint.emission_energy_multiplier = 0.45
	match kind:
		"weapon":
			_weapon(item_id)
		"armor":
			_box(Vector3(0, 0.16, 0), Vector3(0.52, 0.16, 0.50), _cloth)
			for side: int in [-1, 1]:
				var shoulder: MeshInstance3D = _box(Vector3(side * 0.24, 0.19, -0.16), Vector3(0.23, 0.12, 0.26), _steel)
				shoulder.rotation.z = side * -0.32
			for i: int in 4:
				_box(Vector3(0, 0.235 - i * 0.016, -0.19 + i * 0.104), Vector3(0.37 - i * 0.025, 0.065, 0.14), _steel)
			_box(Vector3(0, 0.25, 0.11), Vector3(0.44, 0.027, 0.054), _brass)
		"jewel":
			_box(Vector3(0, 0.10, 0), Vector3(0.29, 0.20, 0.28), _wood)
			_box(Vector3(0, 0.185, 0), Vector3(0.31, 0.057, 0.30), _cloth)
			var ring := TorusMesh.new()
			ring.inner_radius = 0.064
			ring.outer_radius = 0.092
			ring.rings = 12
			ring.ring_segments = 6
			_mesh(ring, Vector3(0, 0.226, 0), _brass)
			_box(Vector3(0, 0.257, -0.067), Vector3(0.07, 0.052, 0.063), _glint)
		_:
			var vial := CylinderMesh.new()
			vial.top_radius = 0.10
			vial.bottom_radius = 0.14
			vial.height = 0.23
			vial.radial_segments = 8
			var glass := _surface(Color("#914448"), 0.18)
			_mesh(vial, Vector3(0, 0.115, 0), glass)
			var neck := CylinderMesh.new()
			neck.top_radius = 0.053
			neck.bottom_radius = 0.071
			neck.height = 0.12
			neck.radial_segments = 8
			_mesh(neck, Vector3(0, 0.275, 0), _brass)
			_box(Vector3(0, 0.14, 0.098), Vector3(0.145, 0.065, 0.04), _glint)


func _weapon(item_id: String) -> void:
	_box(Vector3(0, 0.073, 0.04), Vector3(0.061, 0.08, 0.75), _wood)
	match item_id:
		"greataxe":
			_box(Vector3(0, 0.091, -0.30), Vector3(0.42, 0.12, 0.19), _steel)
			var bevel: MeshInstance3D = _box(Vector3(-0.15, 0.098, -0.30), Vector3(0.10, 0.12, 0.26), _steel)
			bevel.rotation.y = -0.19
		"warhammer":
			_box(Vector3(0, 0.12, -0.32), Vector3(0.39, 0.20, 0.19), _steel)
			for side: int in [-1, 1]:
				_box(Vector3(side * 0.19, 0.12, -0.32), Vector3(0.08, 0.22, 0.21), _brass)
		_:
			var blade_width: float = 0.055 if item_id == "rapier" else 0.14
			_box(Vector3(0, 0.084, -0.225), Vector3(blade_width, 0.043, 0.63), _steel)
			var tip := PrismMesh.new()
			tip.size = Vector3(blade_width, 0.11, 0.045)
			_mesh(tip, Vector3(0, 0.084, -0.568), _steel).rotation.x = -PI * 0.5
			_box(Vector3(0, 0.091, 0.12), Vector3(0.29, 0.05, 0.06), _brass)
			_box(Vector3(0, 0.076, 0.36), Vector3(0.095, 0.094, 0.082), _glint)


func _box(at: Vector3, extent: Vector3, surface: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = extent
	return _mesh(mesh, at, surface)


func _mesh(mesh: Mesh, at: Vector3, surface: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = surface
	node.position = at
	add_child(node)
	return node


static func _surface(color: Color, metal: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metal
	material.roughness = 0.72
	return material
