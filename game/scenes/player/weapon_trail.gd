class_name WeaponTrail
extends MeshInstance3D

## Ретро-шлейф (ribbon) строго по мировым координатам лезвия оружия во время взмаха
## и в слоу-мо режиме рапиры (корректный Identity transform + unscaled delta).

@export var max_points: int = 28
@export var point_lifetime: float = 0.15

var base_marker: Node3D
var tip_marker: Node3D
var emitting: bool = false
var trail_color: Color = Color(0.85, 0.9, 1.0, 0.78)

var _active_lifetime: float = 0.15
var _immediate: ImmediateMesh
var _material: StandardMaterial3D
var _samples: Array[Dictionary] = []


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	extra_cull_margin = 16384.0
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


func start_trail(color: Color, custom_lifetime: float = -1.0) -> void:
	trail_color = color
	_active_lifetime = custom_lifetime if custom_lifetime > 0.0 else point_lifetime
	_samples.clear()
	emitting = true


func stop_trail() -> void:
	emitting = false


func _process(delta: float) -> void:
	# Гарантируем, что вершины в мировых координатах не удваиваются позицией родителя/камеры!
	if global_transform != Transform3D.IDENTITY:
		global_transform = Transform3D.IDENTITY

	# Реальный (не замедленный) шаг времени, чтобы шлейф плавно жил и в слоу-мо рапиры!
	var ts: float = maxf(Engine.time_scale, 0.04)
	var real_dt: float = delta / ts if ts < 0.99 else delta

	for i: int in range(_samples.size() - 1, -1, -1):
		_samples[i]["age"] = float(_samples[i]["age"]) + real_dt
		if float(_samples[i]["age"]) >= _active_lifetime:
			_samples.remove_at(i)

	if emitting and is_instance_valid(base_marker) and is_instance_valid(tip_marker):
		var cur_base: Vector3 = base_marker.global_position
		var cur_tip: Vector3 = tip_marker.global_position
		var should_add: bool = true
		if not _samples.is_empty():
			var last_tip: Vector3 = _samples[_samples.size() - 1]["tip"] as Vector3
			if last_tip.distance_squared_to(cur_tip) < 0.00015:
				should_add = false
		if should_add:
			_samples.append({
				"base": cur_base,
				"tip": cur_tip,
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
		var age_ratio: float = 1.0 - clampf(float(sample["age"]) / maxf(0.01, _active_lifetime), 0.0, 1.0)
		var tail_ratio: float = float(i) / float(count - 1)
		var alpha: float = trail_color.a * age_ratio * tail_ratio
		var tip_col: Color = Color(trail_color.r, trail_color.g, trail_color.b, alpha)
		var base_col: Color = Color(trail_color.r, trail_color.g, trail_color.b, alpha * 0.12)

		_immediate.surface_set_color(base_col)
		_immediate.surface_add_vertex(sample["base"] as Vector3)
		_immediate.surface_set_color(tip_col)
		_immediate.surface_add_vertex(sample["tip"] as Vector3)
	_immediate.surface_end()
