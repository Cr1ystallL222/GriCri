class_name SkeletonFloorFracture
extends Node3D

const STONE_CRACK: AudioStream = preload("res://assets/audio/enemies/skeleton/stone_fracture.wav")
const SPREAD_TIME: float = 0.30
const HOLD_TIME: float = 3.8
const FADE_TIME: float = 0.65
const CREVICE: Color = Color(0.028, 0.022, 0.019)
const LIT_LIP: Color = Color(0.31, 0.23, 0.18)
const SHADED_LIP: Color = Color(0.17, 0.135, 0.11)


func _ready() -> void:
	var surface: MeshInstance3D = MeshInstance3D.new()
	surface.name = "Cracks"
	surface.mesh = _make_cracks()
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	surface.scale = Vector3(0.27, 1.0, 0.27)

	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	surface.material_override = material
	add_child(surface)

	var sound: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
	sound.name = "StoneCrack"
	sound.stream = STONE_CRACK
	sound.volume_db = -6.0
	sound.unit_size = 4.1
	sound.max_distance = 23.0
	add_child(sound)
	sound.play()

	var sequence: Tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	sequence.tween_property(surface, "scale", Vector3.ONE, SPREAD_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	sequence.tween_interval(HOLD_TIME)
	sequence.tween_property(material, "albedo_color:a", 0.0, FADE_TIME)
	sequence.tween_callback(queue_free)


func _make_cracks() -> ImmediateMesh:
	var mesh: ImmediateMesh = ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var center: PackedVector2Array = PackedVector2Array([
		Vector2(0.22, -0.07), Vector2(0.20, 0.14), Vector2(0.02, 0.25),
		Vector2(-0.19, 0.15), Vector2(-0.24, -0.01), Vector2(-0.14, -0.20), Vector2(0.06, -0.22)
	])
	for index: int in center.size():
		var a: Vector2 = center[index]
		var b: Vector2 = center[(index + 1) % center.size()]
		_triangle(mesh, Vector2.ZERO, a, b, CREVICE)
		_quad(mesh, a, a * 1.18, b * 1.18, b, LIT_LIP if a.y < 0.0 else SHADED_LIP, -0.001)

	_seam(mesh, PackedVector2Array([Vector2(0.14, -0.15), Vector2(0.38, -0.34), Vector2(0.44, -0.59), Vector2(0.8, -0.72), Vector2(0.94, -1.02)]), 0.092)
	_seam(mesh, PackedVector2Array([Vector2(0.19, 0.06), Vector2(0.42, 0.01), Vector2(0.63, 0.21), Vector2(0.96, 0.12), Vector2(1.43, 0.3)]), 0.092)
	_seam(mesh, PackedVector2Array([Vector2(0.05, 0.19), Vector2(0.21, 0.43), Vector2(0.11, 0.67), Vector2(0.28, 1.18)]), 0.092)
	_seam(mesh, PackedVector2Array([Vector2(-0.13, 0.13), Vector2(-0.48, 0.35), Vector2(-0.55, 0.61), Vector2(-0.94, 0.87)]), 0.092)
	_seam(mesh, PackedVector2Array([Vector2(-0.2, -0.06), Vector2(-0.47, 0), Vector2(-0.7, -0.24), Vector2(-1.04, -0.31), Vector2(-1.33, -0.55)]), 0.092)
	_seam(mesh, PackedVector2Array([Vector2(-0.07, -0.17), Vector2(-0.17, -0.51), Vector2(-0.46, -0.71), Vector2(-0.44, -1.14)]), 0.092)
	_seam(mesh, PackedVector2Array([Vector2(0.44, -0.59), Vector2(0.24, -0.8), Vector2(0.26, -1.03)]), 0.045)
	_seam(mesh, PackedVector2Array([Vector2(0.63, 0.21), Vector2(0.72, 0.47), Vector2(0.97, 0.55)]), 0.045)
	_seam(mesh, PackedVector2Array([Vector2(-0.48, 0.35), Vector2(-0.71, 0.33), Vector2(-0.94, 0.54)]), 0.045)
	_seam(mesh, PackedVector2Array([Vector2(-0.7, -0.24), Vector2(-0.77, -0.48), Vector2(-1.02, -0.71)]), 0.045)
	mesh.surface_end()
	return mesh


func _seam(mesh: ImmediateMesh, points: PackedVector2Array, width: float) -> void:
	var sides: PackedVector2Array = PackedVector2Array()
	for index: int in points.size():
		var before: Vector2 = points[maxi(index - 1, 0)]
		var after: Vector2 = points[mini(index + 1, points.size() - 1)]
		var direction: Vector2 = (after - before).normalized()
		var taper: float = lerpf(width * 0.5, 0.004, float(index) / float(points.size() - 1))
		sides.append(Vector2(-direction.y, direction.x) * taper)

	for index: int in range(1, points.size()):
		var start: Vector2 = points[index - 1]
		var end: Vector2 = points[index]
		var left: Vector2 = sides[index - 1]
		var right: Vector2 = sides[index]
		_quad(mesh, start - left, start + left, end + right, end - right, CREVICE)
		_quad(mesh, start + left, start + left * 1.88, end + right * 1.88, end + right, LIT_LIP, -0.001)
		_quad(mesh, start - left * 1.55, start - left, end - right, end - right * 1.55, SHADED_LIP, -0.001)


func _quad(mesh: ImmediateMesh, a: Vector2, b: Vector2, c: Vector2, d: Vector2, color: Color, height: float = 0.0) -> void:
	_triangle(mesh, a, b, c, color, height)
	_triangle(mesh, a, c, d, color, height)


func _triangle(mesh: ImmediateMesh, a: Vector2, b: Vector2, c: Vector2, color: Color, height: float = 0.0) -> void:
	for point: Vector2 in [a, b, c]:
		mesh.surface_set_color(color)
		mesh.surface_add_vertex(Vector3(point.x, height, point.y))
