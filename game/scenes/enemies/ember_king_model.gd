extends RefCounted

const Blade := preload("res://scenes/enemies/sword_motion.gd")
const CROWN_HEIGHTS: Array[float] = [0.244, 0.191, 0.156, 0.108, 0.171, 0.131, 0.211]
const EMBER := Color(0.94, 0.19, 0.035)

var cloak_node: MeshInstance3D

var bronze: StandardMaterial3D = _material(Color("83603a"), 0.48, 0.5)
var iron: StandardMaterial3D = _material(Color("45434a"), 0.52, 0.63)
var edge: StandardMaterial3D = _material(Color("aa8153"), 0.49, 0.49)
var mantle: StandardMaterial3D = _material(Color("3f2725"), 0.0, 0.95)
var coal: StandardMaterial3D = _material(Color("311c17"), 0.12, 0.85)
var glow: StandardMaterial3D = _material(Color("883724"), 0.12, 0.65)


func dress(limbs: Node3D) -> void:
	glow.emission_enabled = true
	glow.emission = EMBER
	glow.emission_energy_multiplier = 0.46
	limbs.set_meta("harness", 0)
	limbs.set_meta("damage_pattern", 0)
	var head: Node3D = limbs.get_node("Head/Pose/Model")
	var chest: Node3D = limbs.get_node("Torso/Pose/Model")
	var ribs: Node3D = chest.get_node("ribcage")
	for part: String in ["Cuirass", "Brigandine", "Shroud", "BackRag", "Lappet"]:
		ribs.get_node(part).hide()
	_band(head, Vector3(0, 0.105, 0.015), 0.116, 0.106, 0.047, bronze)
	_band(head, Vector3(0, 0.086, 0.015), 0.112, 0.11, 0.012, edge)
	_band(head, Vector3(0, 0.126, 0.015), 0.115, 0.115, 0.012, edge)
	for i: int in 7:
		var angle: float = TAU * float(i) / 7.0
		var point := Vector3(sin(angle) * 0.11, 0.123, -cos(angle) * 0.11 + 0.015)
		var spike: float = CROWN_HEIGHTS[i]
		_flame(head, point, angle, spike, bronze if i % 2 == 0 else edge)
		var setting: MeshInstance3D = _band(head, point + Vector3(0, -0.016, 0), 0.016, 0.014, 0.016, edge, 7)
		setting.rotation.x = PI * 0.5
	# Overlapping lames leave the sternum exposed where the cuirass split.
	for i: int in 6:
		var y: float = 0.18 - float(i) * 0.062
		var missing: float = 0.20 + 0.048 * sin(i * 2.71) if i < 4 else 0.08
		for side: int in [-1, 1]:
			var width: float = 0.24 - missing * 0.43
			var x: float = side * (0.260 - width * 0.47) + 0.013 * sin(i * 3.2)
			var plate: MeshInstance3D = _box(chest, Vector3(x, y, -0.143), Vector3(width, 0.069, 0.037), iron)
			plate.rotation.y = side * -0.26
			plate.rotation.z = side * (0.08 + i * 0.023)
			_royal_plate(chest, Vector3(x, y, -0.17), width, 0.073, 0.023, plate.rotation.z)
			_box(plate, Vector3(0, -0.029, -0.018), Vector3(width * 0.97, 0.009, 0.007), bronze)
			_band(chest, Vector3(x, y, -0.167), 0.014, 0.014, 0.011, edge).rotation.x = PI * 0.5
	for i: int in 5:
		var c: Vector3 = Vector3(sin(i * 2.4) * 0.042, 0.07 - i * 0.021, -0.039 + i * 0.008)
		_band(chest, c, 0.030, 0.012, 0.062, glow).rotation.z = 0.35 + i * 0.64
	_band(chest, Vector3(0, -0.204, -0.14), 0.055, 0.049, 0.024, bronze).rotation.x = PI * 0.5
	for i: int in 3:
		_flame(chest, Vector3((i - 1) * 0.019, -0.223, -0.156), 0.0, 0.037 if i == 1 else 0.028, edge, 0.32)
	_clasps(chest)
	_cloak(chest)
	_tabard(chest)
	for side: String in ["Left", "Right"]:
		var left: bool = side == "Left"
		var anchor: Node3D = limbs.get_node("Arm" + side)
		anchor.position.x *= 1.32
		var arm: Node3D = anchor.get_node("Pose/Model")
		var thigh: Node3D = limbs.get_node("../Leg" + side)
		thigh.position.x *= 1.27
		var leg_zone: Node3D = limbs.get_node("Leg" + side)
		leg_zone.position.x = thigh.position.x
		var sign_x: float = -1.0 if left else 1.0
		for i: int in (3 if left else 2):
			_royal_plate(arm, Vector3(sign_x * (0.062 + i * 0.016), 0.337 - i * 0.092, -0.035),
					0.26 - i * 0.029, 0.18, 0.105, sign_x * -0.39)
		arm.get_node("arm/Sleeve").visible = left
		arm.get_node("arm/Elbow/Vambrace").visible = true
		arm.get_node("arm/Elbow/Gauntlet").visible = not left
		var leg: Node3D = limbs.get_node("../Leg" + side + "/leg")
		leg.get_node("Tasset").visible = left
		leg.get_node("Knee/Greave").visible = not left
		leg.get_node("Knee/Poleyn").visible = not left
		_royal_plate(leg, Vector3(0.007, 0.272, -0.092), 0.163, 0.245, 0.074, sign_x * -0.08)
		if left:
			var greave: Node3D = leg.get_node("Knee")
			_royal_plate(greave, Vector3(0, -0.23, -0.059), 0.134, 0.32, 0.074, -0.06)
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
	_band(root, Vector3(0, head, 0), 0.129, 0.114, 0.237, coal, 9)
	for t: float in [-0.113, 0.105]:
		_band(root, Vector3(0, head + t, 0), 0.133, 0.128, 0.053, bronze, 9)
	_band(root, Vector3(0, head + 0.135, 0), 0.083, 0.102, 0.022, iron, 9)
	for i: int in 8:
		var a: float = i * TAU / 8.0
		var radial := Vector3(sin(a), 0, cos(a))
		var rib: MeshInstance3D = _box(root, radial * 0.132 + Vector3.UP * head, Vector3(0.038, 0.218, 0.068), iron)
		rib.rotation.y = a
		_box(rib, Vector3(0.006, -0.007, 0.024), Vector3(0.009, 0.15, 0.012), edge)
		var aperture: MeshInstance3D = _box(root, radial.rotated(Vector3.UP, PI / 8.0) * 0.127 + Vector3.UP * head, Vector3(0.026, 0.101, 0.014), glow)
		aperture.rotation.y = a + PI / 8.0
		var diagonal: MeshInstance3D = _box(root, radial * 0.134 + Vector3.UP * (head - 0.016), Vector3(0.027, 0.21, 0.048), bronze)
		diagonal.rotation = Vector3(0, a, 0.49 if i % 2 == 0 else -0.49)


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
			strip.append(Vector3(lerpf(-0.32, 0.31, u) * (1.0 + t * 0.31) - 0.046 * t,
					0.267 - t * 1.33 + hem, 0.14 + t * 0.29 + 0.036 * cos(col * 2.25)))
		rows.append(strip)
	for row: int in 4:
		for col: int in 12:
			if row == 3 and col in [2, 9]:
				continue
			for p: Vector3 in [rows[row][col], rows[row + 1][col + 1], rows[row + 1][col],
					rows[row][col], rows[row][col + 1], rows[row + 1][col + 1]]:
				var soot: float = clampf((0.3 - p.y) * 0.53 + 0.15 * sin(float(col * 5 + row)), 0.0, 0.86)
				var color: Color = Color("644031").lerp(Color("242020"), soot)
				if col in [0, 1, 10, 11] and row < 3:
					color = Color("977049").lerp(color, 0.31 + soot * 0.6)
				surface.set_color(color)
				surface.add_vertex(p)
	surface.generate_normals()
	mantle.cull_mode = BaseMaterial3D.CULL_DISABLED
	var fabric: StandardMaterial3D = mantle.duplicate() as StandardMaterial3D
	fabric.albedo_color = Color("765134")
	fabric.vertex_color_use_as_albedo = true
	surface.set_material(fabric)
	cloak_node = _mesh(parent, Vector3.ZERO, surface.commit(), fabric)


func _royal_plate(parent: Node3D, at: Vector3, width: float, length: float, curl: float, tilt: float) -> void:
	iron.cull_mode = BaseMaterial3D.CULL_DISABLED
	var plate := Node3D.new()
	plate.position = at
	plate.rotation.z = tilt
	parent.add_child(plate)
	var contour := PackedVector2Array([
		Vector2(-0.49, 0.41), Vector2(-0.29, 0.58), Vector2(0.27, 0.56),
		Vector2(0.50, 0.22), Vector2(0.42, -0.27), Vector2(0.12, -0.61),
		Vector2(-0.29, -0.48), Vector2(-0.53, -0.09)
	])
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in contour.size():
		var pair: int = (i + 1) % contour.size()
		var p := Vector3(contour[i].x * width, contour[i].y * length, 0.0)
		var q := Vector3(contour[pair].x * width, contour[pair].y * length, 0.0)
		p.z = absf(contour[i].x) * curl
		q.z = absf(contour[pair].x) * curl
		var lip: Vector3 = p + Vector3(0, 0, 0.015)
		var next_lip: Vector3 = q + Vector3(0, 0, 0.015)
		for point: Vector3 in [Vector3(0, 0, -curl * 0.52), p, q, p, lip, q, q, lip, next_lip]:
			surface.add_vertex(point)
		_line(plate, p, q, 0.0065, edge)
	surface.generate_normals()
	_mesh(plate, Vector3.ZERO, surface.commit(), iron)
	for i: int in [-1, 1]:
		_band(plate, Vector3(i * width * 0.255, length * 0.37, -curl * 0.12), 0.011, 0.014, 0.011, bronze).rotation.x = PI * 0.5


func _clasps(chest: Node3D) -> void:
	# A split gorget wraps the neck and pins the burnt mantle over the ribs.
	var collar: MeshInstance3D = _band(chest, Vector3(0, 0.293, 0.017), 0.126, 0.2, 0.088, iron, 16)
	collar.scale.z = 0.75
	_band(chest, Vector3(0, 0.333, 0.017), 0.129, 0.134, 0.013, bronze, 16).scale.z = 0.75
	_band(chest, Vector3(0, 0.251, 0.017), 0.197, 0.206, 0.013, bronze, 16).scale.z = 0.75
	for side: int in [-1, 1]:
		_royal_plate(chest, Vector3(side * 0.142, 0.242, -0.119), 0.164, 0.12, 0.075, side * 0.29)
	for side: int in [-1, 1]:
		var origin := Vector3(side * 0.216, 0.239, -0.152)
		_band(chest, origin, 0.068, 0.073, 0.025, bronze, 16).rotation.x = PI * 0.5
		_band(chest, origin + Vector3.FORWARD * 0.015, 0.055, 0.056, 0.013, iron, 16).rotation.x = PI * 0.5
		for i: int in 3:
			_flame(chest, origin + Vector3((i - 1) * 0.022, -0.025, -0.023), 0.0,
				0.059 if i == 1 else 0.046, edge, 0.35)
	for i: int in 5:
		var start := Vector3(-0.158 + i * 0.059, 0.208 + absf(i - 2) * 0.017, -0.167)
		var end := start + Vector3(0.061, (-1.0 if i < 2 else 1.0) * 0.013, 0)
		_line(chest, start, end, 0.01, bronze)


func _tabard(chest: Node3D) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in 10:
		var start: float = -0.108 + 0.019 * i
		var end: float = start + 0.019
		var bottom: float = -0.88 - sin(i * 2.67) * 0.053 - i * 0.009
		var z: float = -0.192 - sin(i * 1.81) * 0.021
		var color := Color("502e25")
		if i in [1, 8]:
			color = Color("9b7145")
		surface.set_color(color)
		var a := Vector3(start, -0.231, z + 0.018)
		var b := Vector3(end, -0.231, z + 0.018)
		var c := Vector3(end - 0.013, bottom + 0.024, z - 0.075)
		var d := Vector3(start - 0.013, bottom, z - 0.075)
		for point: Vector3 in [a, b, d, b, c, d]:
			surface.add_vertex(point)
	surface.generate_normals()
	var brocade: StandardMaterial3D = mantle.duplicate() as StandardMaterial3D
	brocade.albedo_color = Color("896044")
	brocade.vertex_color_use_as_albedo = true
	_mesh(chest, Vector3.ZERO, surface.commit(), brocade)


static func _line(parent: Node3D, start: Vector3, end: Vector3, radius: float, material: Material) -> void:
	var axis: Vector3 = end - start
	var insert: MeshInstance3D = _band(parent, (start + end) * 0.5, radius, radius, axis.length(), material, 5)
	insert.quaternion = Quaternion(Vector3.UP, axis.normalized())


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
