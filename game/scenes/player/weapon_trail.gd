class_name WeaponTrail
extends MeshInstance3D

## Ретро-шлейф (ribbon) за лезвием оружия во время взмаха.

@export var max_points: int = 12
@export var point_lifetime: float = 0.14

var base_marker: Node3D
var tip_marker: Node3D
var emitting: bool = false
var trail_color: Color = Color(0.85, 0.9, 1.0, 0.72)

var _immediate: ImmediateMesh
var _material: StandardMaterial3D
var _samples: Array[Dictionary] = []


func _ready() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_immediate = ImmediateMesh.new()
	mesh = _immediate

	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.vertex_color_use_as_albedo = true
	_material.no_depth_test = false
	material_override = _material


func setup(base: Node3D, tip: Node3D) -> void:
	base_marker = base
	tip_marker = tip


func start_trail(color: Color) -> void:
	trail_color = color
	emitting = true


func stop_trail() -> void:
	emitting = false


func _process(delta: float) -> void:
	for i: int in range(_samples.size() - 1, -1, -1):
		_samples[i]["age"] = float(_samples[i]["age"]) + delta
		if float(_samples[i]["age"]) >= point_lifetime:
			_samples.remove_at(i)

	if emitting and base_marker != null and tip_marker != null:
		_samples.append({
			"base": base_marker.global_position,
			"tip": tip_marker.global_position,
			"age": 0.0,
		})
		if _samples.size() > max_points:
			_samples.pop_front()

	_rebuild_mesh()


func _rebuild_mesh() -> void:
	_immediate.clear_surfaces()
	if _samples.size() < 2:
		return

	_immediate.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _material)
	var count: int = _samples.size()
	for i: int in range(count):
		var sample: Dictionary = _samples[i]
		var age_ratio: float = 1.0 - clampf(float(sample["age"]) / maxf(0.01, point_lifetime), 0.0, 1.0)
		var alpha: float = trail_color.a * age_ratio * (float(i) / float(count - 1))
		var tip_col: Color = Color(trail_color.r, trail_color.g, trail_color.b, alpha)
		var base_col: Color = Color(trail_color.r, trail_color.g, trail_color.b, alpha * 0.15)

		_immediate.surface_set_color(base_col)
		_immediate.surface_add_vertex(sample["base"] as Vector3)
		_immediate.surface_set_color(tip_col)
		_immediate.surface_add_vertex(sample["tip"] as Vector3)
	_immediate.surface_end()
