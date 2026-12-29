extends RefCounted

const Blade := preload("res://scenes/enemies/sword_motion.gd")
const SHOULDER := preload("res://assets/models/enemies/skeleton/swordsman_pauldron.glb")
const CROWN_HEIGHTS: Array[float] = [0.193, 0.151, 0.124, 0.083, 0.144, 0.11, 0.166]
const EMBER := Color(0.94, 0.19, 0.035)

var bronze: StandardMaterial3D = _material(Color("614730"), 0.68, 0.5)
var iron: StandardMaterial3D = _material(Color("323036"), 0.65, 0.63)
var edge: StandardMaterial3D = _material(Color("9a754e"), 0.66, 0.49)
var mantle: StandardMaterial3D = _material(Color("3f2725"), 0.0, 0.95)
var coal: StandardMaterial3D = _material(Color("311c17"), 0.12, 0.85)
var glow: StandardMaterial3D = _material(Color("883724"), 0.12, 0.65)
var cloak_node: MeshInstance3D


func dress(limbs: Node3D) -> void:
	glow.emission_enabled = true
	glow.emission = EMBER
	glow.emission_energy_multiplier = 0.46
	limbs.set_meta("harness", 0)
	limbs.set_meta("damage_pattern", 0)
	var head: Node3D = limbs.get_node("Head/Pose")
	var chest: Node3D = limbs.get_node("Torso/Pose")
	var ribs: Node3D = chest.get_node("Model/ribcage")
	for part: String in ["Cuirass", "Brigandine", "Shroud", "BackRag", "Lappet"]:
		ribs.get_node(part).hide()
	_band(head, Vector3(0, 0.105, 0.015), 0.116, 0.106, 0.047, bronze)
	_band(head, Vector3(0, 0.086, 0.015), 0.112, 0.11, 0.012, edge)
	for i: int in 7:
		var angle: float = TAU * float(i) / 7.0
		var point := Vector3(sin(angle) * 0.11, 0.123, -cos(angle) * 0.11 + 0.015)
		var spike: float = CROWN_HEIGHTS[i]
		_flame(head, point, angle, spike, bronze if i % 2 == 0 else edge)
	# Overlapping lames leave the sternum exposed where the cuirass split.
	for i: int in 6:
		var y: float = 0.18 - float(i) * 0.062
		var missing: float = 0.22 if i < 4 else 0.12
		for side: int in [-1, 1]:
			var width: float = 0.19 - missing * 0.43
			var x: float = side * (0.214 - width * 0.46)
			var plate: MeshInstance3D = _box(chest, Vector3(x, y, -0.143), Vector3(width, 0.069, 0.037), iron)
			plate.rotation.y = side * -0.26
			plate.rotation.z = side * (0.08 + i * 0.023)
			_box(plate, Vector3(0, -0.029, -0.018), Vector3(width * 0.97, 0.009, 0.007), bronze)
			_band(chest, Vector3(x, y, -0.167), 0.014, 0.014, 0.011, edge).rotation.x = PI * 0.5
	for i: int in 5:
		var c: Vector3 = Vector3(sin(i * 2.4) * 0.042, 0.07 - i * 0.021, -0.039 + i * 0.008)
		_band(chest, c, 0.030, 0.012, 0.062, glow).rotation.z = 0.35 + i * 0.64
	_band(chest, Vector3(0, -0.204, -0.14), 0.055, 0.049, 0.024, bronze).rotation.x = PI * 0.5
	for i: int in 3:
		_flame(chest, Vector3((i - 1) * 0.019, -0.223, -0.156), 0.0, 0.037 if i == 1 else 0.028, edge, 0.32)
	_cloak(chest)
	for side: String in ["Left", "Right"]:
		var left: bool = side == "Left"
		var arm: Node3D = limbs.get_node("Arm" + side + "/Pose/Model")
		arm.get_node("arm/Sleeve").visible = left
		arm.get_node("arm/Elbow/Vambrace").visible = true
		arm.get_node("arm/Elbow/Gauntlet").visible = not left
		var leg: Node3D = limbs.get_node("../Leg" + side + "/leg")
		leg.get_node("Tasset").visible = left
		leg.get_node("Knee/Greave").visible = not left
		leg.get_node("Knee/Poleyn").visible = not left
		if left:
			arm.add_child(SHOULDER.instantiate())
		else:
			var forearm: Node3D = arm.get_node("arm/Elbow")
			for i: int in 3:
				_band(forearm, Vector3(0, -0.12 - 0.052 * i, -0.04), 0.061 - i * 0.003, 0.065 - i * 0.003, 0.025, bronze)


func build_mace(weapon: Node3D) -> void:
	weapon.get_child(0).hide()
	var root := Node3D.new()
	root.name = "CinderMace"
	var axis: Vector3 = (Blade.TIP - Blade.PIVOT).normalized()
	root.transform = Transform3D(Blade.frame(axis, Blade.hilt_frame().z), Blade.PIVOT)
	weapon.add_child(root)
	var length: float = Blade.PIVOT.distance_to(Blade.TIP)
	var head: float = length - 0.146
	_band(root, Vector3(0, (head - 0.20) * 0.5, 0), 0.032, 0.044, head + 0.20, iron)
	for i: int in 8:
		_band(root, Vector3(0, -0.186 + i * 0.032, 0), 0.038, 0.037, 0.017, mantle)
	_band(root, Vector3(0, -0.198, 0), 0.052, 0.037, 0.036, bronze)
	_band(root, Vector3(0, head, 0), 0.116, 0.099, 0.237, coal, 9)
	for t: float in [-0.113, 0.105]:
		_band(root, Vector3(0, head + t, 0), 0.111, 0.11, 0.053, bronze, 9)
	_band(root, Vector3(0, head + 0.135, 0), 0.083, 0.102, 0.022, iron, 9)
	for i: int in 8:
		var a: float = i * TAU / 8.0
		var radial := Vector3(sin(a), 0, cos(a))
		var rib: MeshInstance3D = _box(root, radial * 0.114 + Vector3.UP * head, Vector3(0.028, 0.22, 0.052), iron)
		rib.rotation.y = a
		_box(rib, Vector3(0.006, -0.007, 0.024), Vector3(0.009, 0.15, 0.012), edge)
		var aperture: MeshInstance3D = _box(root, radial.rotated(Vector3.UP, PI / 8.0) * 0.107 + Vector3.UP * head, Vector3(0.026, 0.101, 0.014), glow)
		aperture.rotation.y = a + PI / 8.0


func set_heat(amount: float) -> void:
	glow.emission_energy_multiplier = lerpf(0.46, 2.5, amount)


func _cloak(parent: Node3D) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: Array[PackedVector3Array] = []
	for row: int in 5:
		var strip := PackedVector3Array()
		for col: int in 13:
			var u: float = col / 12.0
			var t: float = row / 4.0
			var hem: float = (0.12 * sin(col * 5.2) + 0.06 * cos(col * 3.4)) * pow(t, 3.0)
			strip.append(Vector3(lerpf(-0.25, 0.235, u) * (1.0 + t * 0.31) - 0.046 * t,
					0.244 - t * 1.21 + hem, 0.14 + t * 0.29 + 0.036 * cos(col * 2.25)))
		rows.append(strip)
	for row: int in 4:
		for col: int in 12:
			if row == 3 and col in [2, 9]:
				continue
			for p: Vector3 in [rows[row][col], rows[row + 1][col + 1], rows[row + 1][col],
					rows[row][col], rows[row][col + 1], rows[row + 1][col + 1]]:
				surface.add_vertex(p)
	surface.generate_normals()
	mantle.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.set_material(mantle)
	cloak_node = _mesh(parent, Vector3.ZERO, surface.commit(), mantle)


func _flame(parent: Node3D, at: Vector3, yaw: float, height: float, material: Material, scale_x: float = 1.0) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points := [
		Vector3(-0.024, -0.007, 0.012), Vector3(0.028, -0.006, -0.014),
		Vector3(0.024, height * 0.43, -0.023), Vector3(-0.002, height * 0.67, -0.023),
		Vector3(0.024, height, -0.036), Vector3(-0.018, height * 0.68, 0.001),
		Vector3(-0.009, height * 0.34, 0.007), Vector3(0.011, height * 0.37, -0.018)]
	for i: int in 7:
		surface.add_vertex(points[i])
		surface.add_vertex(points[(i + 1) % 7])
		surface.add_vertex(points[7])
	surface.generate_normals()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var flame: MeshInstance3D = _mesh(parent, at, surface.commit(), material)
	flame.rotation.y = yaw
	flame.scale.x = scale_x


static func _material(color: Color, metal: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metal
	material.roughness = roughness
	return material


static func _box(parent: Node3D, at: Vector3, dimensions: Vector3, material: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = dimensions
	return _mesh(parent, at, box, material)


static func _band(parent: Node3D, at: Vector3, top: float, bottom: float, height: float, material: Material, sides: int = 12) -> MeshInstance3D:
	var band := CylinderMesh.new()
	band.top_radius = top
	band.bottom_radius = bottom
	band.height = height
	band.radial_segments = sides
	band.rings = 0
	return _mesh(parent, at, band, material)


static func _mesh(parent: Node3D, at: Vector3, geometry: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = geometry
	node.material_override = material
	node.position = at
	parent.add_child(node)
	return node
