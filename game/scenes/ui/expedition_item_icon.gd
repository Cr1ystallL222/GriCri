extends Control

const Catalog := preload("res://data/relics/relic_catalog.gd")

const Profile := preload("res://scenes/ui/expedition_profile.gd")
const STEEL := Color("#b4b2a1")
const PALE := Color("#ded1af")
const GOLD := Color("#be945d")
const SHADOW := Color("#302a31")
const HIDE := Color("#71483e")

var item_id: String
var mannequin: bool
var _icon_transform: Transform2D


func _draw() -> void:
	var unit: float = minf(size.x, size.y) / 72.0
	_icon_transform = Transform2D(0.0, Vector2.ONE * unit, 0.0, (size - Vector2.ONE * (unit * 72.0)) * 0.5)
	draw_set_transform_matrix(_icon_transform)
	if mannequin:
		_draw_mannequin()
		return
	match item_id:
		"short_sword", "skeleton_blade", "rapier": _sword()
		"greataxe", "warhammer": _pole()
		"warden_mail", "pilgrim_coat": _armor()
		"copper_ring", "iron_signet": _ring()
		"bone_tonic": _flask()
		"ashen_heart", "hollow_tooth", "pilgrim_spark": _relic()
		_:
			if Catalog.entries.has(item_id):
				_new_relic(Catalog.entries[item_id])


func _draw_mannequin() -> void:
	draw_circle(Vector2(36, 34), 25, Color("#433b41"), false, 0.28, true)
	draw_circle(Vector2(36, 34), 21, Color("#3d353d"), false, 0.24, true)
	draw_line(Vector2(36, 1), Vector2(36, 71), Color("#72604c"), 0.25, true)
	var armor := Color("#4b4547")
	_shape([11,57, 14,33, 18,23, 30,18, 30,14, 28,10, 29,5, 34,2, 41,3, 44,8,
		44,14, 42,18, 54,23, 59,35, 62,56, 55,59, 49,43, 47,57, 52,69, 39,68, 36,61,
		33,68, 20,69, 25,53, 23,42, 18,59], armor, Color("#a18a69"), 0.49)
	_shape([27,22, 36,26, 45,22, 48,31, 44,41, 36,46, 28,41, 25,31],
		Color("#60574f"), Color("#93806a"), 0.45)
	draw_polyline(PackedVector2Array([Vector2(29, 11), Vector2(43, 11), Vector2(39, 15), Vector2(34, 15)]),
		Color("#29262b"), 0.8, true)
	draw_line(Vector2(28, 47), Vector2(45, 47), Color("#9b7c55"), 0.75, true)


func _sword() -> void:
	var narrow: bool = item_id == "rapier"
	draw_set_transform_matrix(_icon_transform * Transform2D(deg_to_rad(28.0), Vector2(36, 36)))
	var width: float = 2 if narrow else 5
	_shape([-width,-16, 0,-28, width,-17, width,9, -width,9], STEEL)
	draw_line(Vector2(0, -22), Vector2(0, 9), PALE, 0.9, true)
	_shape([-12,9, -8,12, -3,13, -3,23, 3,23, 3,13, 8,12, 12,9], GOLD)
	draw_line(Vector2(0, 14), Vector2(0, 22), HIDE, 3, true)
	draw_circle(Vector2(0, 24), 2.8, GOLD, true, -1.0, true)


func _pole() -> void:
	draw_set_transform_matrix(_icon_transform * Transform2D(deg_to_rad(24.0), Vector2(36, 36)))
	_shape([-3,-21, 3,-21, 2.5,27, -2.5,27], HIDE)
	draw_line(Vector2(-1, -8), Vector2(-1, 25), GOLD, 0.9, true)
	if item_id == "greataxe":
		_shape([-4,-20, -14,-23, -20,-27, -23,-15, -20,-8, -14,-12, -3,-11, 5,-12, 7,-19], STEEL)
		draw_line(Vector2(-20, -25), Vector2(-20, -11), PALE, 1.3, true)
	else:
		_shape([-17,-23, -12,-25, 10,-25, 17,-22, 17,-12, 11,-10, -12,-12, -17,-14], STEEL)
		draw_line(Vector2(-14, -21), Vector2(14, -21), PALE, 1.3, true)


func _armor() -> void:
	var mail: bool = item_id == "warden_mail"
	_shape([19,18, 28,12, 36,18, 44,12, 53,18, 61,27, 55,36, 50,32,
		48,55, 39,60, 33,60, 24,55, 22,32, 17,36, 11,27], STEEL if mail else HIDE)
	_shape([25,20, 36,24, 47,20, 49,32, 45,50, 36,55, 27,50, 23,32],
		Color("#626069") if mail else Color("#4e3338"))
	for j: int in 6:
		for i: int in 5:
			if mail:
				draw_arc(Vector2(28 + i * 4 + j % 2, 26 + j * 4), 2.0, 0, PI, 6, STEEL, 0.8, true)
	draw_line(Vector2(25, 50), Vector2(47, 50), GOLD, 2.4, true)


func _ring() -> void:
	draw_arc(Vector2(36, 39), 13, 0, TAU, 30, GOLD, 5.2, true)
	draw_arc(Vector2(35, 38), 15, PI * 0.1, PI * 1.2, 22, PALE, 0.9, true)
	_shape([27,27, 36,19, 45,27, 41,33, 31,33], Color("#71677d") if item_id == "iron_signet" else Color("#3d7777"), GOLD)
	draw_line(Vector2(32, 26), Vector2(36, 23), PALE, 1.0, true)


func _flask() -> void:
	_shape([30,13, 42,13, 41,25, 49,34, 51,47, 46,56, 26,56, 21,47, 24,34, 31,25],
		Color("#5c777d"), STEEL)
	_shape([24,42, 29,36, 43,36, 48,42, 46,52, 26,52], Color("#8e403d"), Color("#b77351"))
	_shape([29,12, 43,12, 42,20, 30,20], GOLD)
	draw_line(Vector2(27, 38), Vector2(25, 47), PALE, 1.6, true)


func _relic() -> void:
	match item_id:
		"ashen_heart":
			_shape([36,19, 43,14, 53,20, 56,32, 49,43, 36,57, 23,43, 16,32, 20,19, 29,15],
				Color("#9e4337"), GOLD)
			_shape([39,22, 29,35, 37,35, 32,49, 45,32, 38,32], Color("#eaa65c"), Color("#eaa65c"))
		"hollow_tooth":
			_shape([18,30, 29,16, 44,19, 53,29, 47,40, 35,41, 26,56, 23,42], PALE, GOLD)
			draw_line(Vector2(30, 23), Vector2(34, 40), HIDE, 1.6, true)
		"pilgrim_spark":
			_shape([33,11, 48,17, 57,36, 46,52, 34,61, 21,51, 15,34, 22,19], Color("#45516c"), STEEL)
			_shape([39,18, 25,38, 36,37, 31,54, 48,31, 37,32], Color("#efcb85"), GOLD)



func _new_relic(entry: Dictionary) -> void:
	var shape: int = entry["effect"]
	var rune: int = entry["trigger"]
	var color := Color(Catalog.EFFECT_COLORS[shape])
	var shadow: Color = color.darkened(0.58)
	draw_circle(Vector2(36, 36), 25.0, shadow.darkened(0.45), true, -1.0, true)
	draw_arc(Vector2(36, 36), 25.0, 0, TAU, 28, color.darkened(0.32), 0.9, true)
	match shape:
		Catalog.Effect.HEAL:
			_shape([24,21, 33,17, 43,19, 51,27, 49,42, 36,56, 22,40, 20,30], color)
			_shape([34,26, 39,26, 39,33, 46,33, 46,38, 39,38, 39,45, 34,45, 34,38, 27,38, 27,33, 34,33], PALE)
		Catalog.Effect.STAMINA:
			_shape([24,26, 32,30, 42,20, 51,34, 48,50, 37,55, 24,48, 20,36], color)
			draw_arc(Vector2(35, 38), 9, -2.0, 1.1, 13, PALE, 1.5, true)
			_shape([36,20, 44,18, 46,26, 40,29], GOLD)
		Catalog.Effect.PULSE:
			for ring: float in [7, 13, 19]:
				draw_arc(Vector2(36, 38), ring, -2.7, 2.7, 24, color, 2.2, true)
			_shape([36,26, 42,40, 35,48, 29,39], PALE)
		Catalog.Effect.SHARD:
			_shape([19,49, 26,30, 49,16, 54,23, 45,45, 26,55], color)
			_shape([25,48, 48,19, 42,43], PALE)
			draw_line(Vector2(18, 39), Vector2(30, 25), color, 1.4, true)
		Catalog.Effect.SLOW:
			for ray: int in 6:
				var dir := Vector2.from_angle(PI / 3.0 * ray)
				var axis: Vector2 = dir.orthogonal()
				draw_line(Vector2(36, 36), Vector2(36, 36) + dir * 20.0, color, 2.9, true)
				for side: int in [-1, 1]:
					draw_line(Vector2(36, 36) + dir * 14.0, Vector2(36, 36) + dir * 11.0 + axis * side * 4.0, PALE, 1.5, true)
		Catalog.Effect.STUN:
			_shape([31,20, 43,20, 48,25, 50,45, 54,49, 19,49, 24,44, 26,25], color)
			draw_line(Vector2(26, 44), Vector2(47, 44), PALE, 1.5, true)
			draw_circle(Vector2(36, 52), 3.5, GOLD, true, -1.0, true)
		Catalog.Effect.HASTE:
			_shape([16,43, 34,34, 42,17, 54,21, 48,39, 43,47, 31,53, 18,50], color)
			for offset: int in 3:
				draw_line(Vector2(25 + offset * 4, 45 - offset * 2), Vector2(43 + offset * 2, 28 - offset * 3), PALE, 1.0, true)
		Catalog.Effect.RAGE:
			_shape([36,16, 47,29, 47,36, 53,31, 51,48, 37,55, 23,50, 18,36, 27,38, 29,23, 33,30], color)
			_shape([36,32, 44,44, 38,50, 30,46], PALE)
		Catalog.Effect.COOLDOWN:
			_shape([22,19, 51,19, 46,27, 40,37, 46,46, 51,54, 22,54, 27,45, 33,37, 27,28], color)
			_shape([28,25, 46,25, 37,36], PALE)
			_shape([29,49, 38,39, 45,49], GOLD)
		Catalog.Effect.TRAP:
			_shape([36,17, 53,26, 56,45, 36,55, 17,45, 20,27], color)
			_shape([36,23, 49,45, 24,45], shadow, PALE)
			draw_line(Vector2(36, 24), Vector2(36, 45), PALE, 1.2, true)
	var seal := Vector2(55, 54)
	var accent := Color.from_hsv(float(rune) / 10.0, 0.42, 0.92)
	draw_circle(seal, 10.0, SHADOW, true, -1, true)
	draw_circle(seal, 9.0, accent, false, 1.1, true)
	_trigger_glyph(seal, rune, accent)


func _trigger_glyph(center: Vector2, rune: int, color: Color) -> void:
	const SIGNS := [
		[Vector2(-5, 0), Vector2(0, -5), Vector2(5, 0), Vector2(0, 5), Vector2(-5, 0)],
		[Vector2(-5, -4), Vector2(5, 4), Vector2(5, -4), Vector2(-5, 4)],
		[Vector2(-5, 4), Vector2(-2, -4), Vector2(1, 4), Vector2(4, -4)],
		[Vector2(-5, 2), Vector2(-2, -3), Vector2(1, 2), Vector2(5, -2)],
		[Vector2(-5, -3), Vector2(0, 5), Vector2(5, -3), Vector2(-5, -3)],
		[Vector2(-5, -3), Vector2(0, 0), Vector2(-5, 3), Vector2(2, 3), Vector2(6, 0)],
		[Vector2(-5, -4), Vector2(2, 0), Vector2(-4, 4), Vector2(6, 4)],
		[Vector2(-5, -4), Vector2(0, 1), Vector2(5, -4), Vector2(0, 5), Vector2(-5, -4)],
		[Vector2(-5, 4), Vector2(0, -5), Vector2(5, 4), Vector2(0, 1), Vector2(-5, 4)],
		[Vector2(-5, -3), Vector2(-1, -3), Vector2(1, 3), Vector2(5, 3)],
	]
	var path := PackedVector2Array()
	for point: Vector2 in SIGNS[rune]:
		path.append(center + point)
	draw_polyline(path, color, 1.5, true)


func _shape(coordinates: Array, fill: Color, outline: Color = SHADOW, stroke: float = 1.15) -> void:
	var path := PackedVector2Array()
	for i: int in range(0, coordinates.size(), 2):
		path.append(Vector2(float(coordinates[i]), float(coordinates[i + 1])))
	draw_colored_polygon(path, fill)
	path.append(path[0])
	draw_polyline(path, outline, stroke, true)
