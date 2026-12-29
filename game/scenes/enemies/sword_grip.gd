extends MeshInstance3D

# Local +Y follows the tang, +Z faces the wrist. Both variants share the
# same contact points. Bake the phalanges into one surface per variant.
static var _meshes: Dictionary[bool, ArrayMesh] = {}
var _open_hand: Array[Node3D] = []


func fit(elbow: Node3D, sword: Node3D, frame: Basis, center: Vector3) -> void:
	var plated: bool = elbow.get_node("Gauntlet").visible
	for part: String in ["Hand", "Fingers", "Gauntlet"]:
		var original: Node3D = elbow.get_node(part)
		if original.visible:
			_open_hand.append(original)
	if not _meshes.has(plated):
		_meshes[plated] = _build(plated)
	mesh = _meshes[plated]
	transform = Transform3D(frame, center)
	sword.add_child(self)
	sword.visibility_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	for part: Node3D in _open_hand:
		if is_instance_valid(part):
			part.visible = not get_parent().visible


func release() -> void:
	get_parent().visibility_changed.disconnect(_refresh)
	for part: Node3D in _open_hand:
		if is_instance_valid(part):
			part.show()
	hide()
	queue_free()


static func _build(plated: bool) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bone := Color("bba987")
	var plate := Color("625e58")
	var joint := Color("382f29") if plated else Color("8d795c")
	var outer: Color = plate if plated else bone
	_segment(surface, Vector3(0, -0.027, 0.036), Vector3(0, 0.028, 0.036), 0.026, joint)
	for i: int in 4:
		var y: float = 0.037 - 0.025 * i
		var r: float = 0.013 if i < 3 else 0.011
		var base := Vector3(0.015, y * 0.71 - 0.006, 0.042)
		var knuckle := Vector3(0.043, y, -0.009)
		var curl := Vector3(0.014, y - 0.003, -0.041)
		var end := Vector3(-0.022, y - 0.006, -0.036)
		_segment(surface, base, knuckle, r * 1.12, outer)
		_segment(surface, knuckle, curl, r, outer.lightened(0.08))
		_segment(surface, curl, end, r * 0.93, outer)
		_segment(surface, end, Vector3(-0.04, y - 0.008, -0.009), r * 0.82, joint)
	# Opposing thumb crosses the curled index and middle fingers.
	_segment(surface, Vector3(-0.007, 0, 0.042), Vector3(-0.037, 0.036, 0.024), 0.018, outer)
	_segment(surface, Vector3(-0.037, 0.036, 0.024), Vector3(-0.047, 0.038, -0.018), 0.016, outer)
	_segment(surface, Vector3(-0.047, 0.038, -0.018), Vector3(-0.028, 0.013, -0.045), 0.014, outer)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.54 if plated else 0.87
	material.metallic = 0.46 if plated else 0.0
	surface.set_material(material)
	surface.generate_normals()
	return surface.commit()


static func _segment(surface: SurfaceTool, start: Vector3, end: Vector3, radius: float, tint: Color) -> void:
	var axis: Vector3 = (end - start).normalized()
	var radial: Vector3 = axis.cross(Vector3.RIGHT).normalized() * radius
	surface.set_color(tint)
	for i: int in 6:
		var a: Vector3 = radial.rotated(axis, TAU * i / 6.0)
		var b: Vector3 = radial.rotated(axis, TAU * (i + 1) / 6.0)
		var root: Vector3 = start - axis * radius * 0.45
		var tip: Vector3 = end + axis * radius * 0.45
		for point: Vector3 in [root, start + a, start + b,
				start + a, end + a, end + b, start + a, end + b, start + b,
				tip, end + b, end + a]:
			surface.add_vertex(point)
