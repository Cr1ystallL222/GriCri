extends Control
## One skill card. Reads presentation data from the combat HUD snapshot.

const BRASS := Color("#d5aa67")
const IVORY := Color("#f3e5cd")
const MUTED := Color("#c4ad90")
const CYAN := Color("#97e0ec")
const WINDOW := Color("#ffda90")

var _ability: StringName = &""
var _title: String = ""
var _detail: String = ""
var _tone: Color = BRASS
var _fill: int = 0
var _highlight: bool = false


func _ready() -> void:
	custom_minimum_size = Vector2(166, 62)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func update_skill(data: Dictionary) -> void:
	var ability := StringName(data.get("id", &""))
	var title: String = str(data.get("name", "Приём"))
	var remaining: float = float(data.get("cooldown_remaining", 0.0))
	var total: float = maxf(0.01, float(data.get("cooldown_total", 1.0)))
	var fill: float = 1.0
	var tone: Color = BRASS
	var detail: String = "ГОТОВО"
	var highlight: bool = false

	if ability == &"":
		detail = "НЕДОСТУПНО"
		tone = Color("#857569")
		fill = 0.0
	elif bool(data.get("active", false)):
		detail = "ДЕЙСТВУЕТ"
		tone = CYAN
		fill = float(data.get("active_ratio", 0.0))
		highlight = true
	elif not bool(data.get("ready", true)):
		detail = "%.1f с" % (ceilf(remaining * 10.0) / 10.0)
		tone = MUTED
		fill = 1.0 - remaining / total
	elif bool(data.get("window_active", false)):
		detail = "ЛКМ СЕЙЧАС"
		tone = WINDOW
		highlight = true

	var pixels: int = roundi(clampf(fill, 0.0, 1.0) * maxf(0.0, size.x - 16.0))
	if ability == _ability and title == _title and detail == _detail and tone == _tone \
			and highlight == _highlight and pixels == _fill:
		return
	_ability = ability
	_title = title
	_detail = detail
	_tone = tone
	_fill = pixels
	_highlight = highlight
	queue_redraw()


func _draw() -> void:
	var outline: Color = _tone if _highlight else _tone.darkened(0.48)
	var frame := PackedVector2Array([Vector2(7, 0), Vector2(size.x - 7, 0), Vector2(size.x, 7),
		Vector2(size.x, size.y - 7), size - Vector2(7, 0), Vector2(7, size.y),
		Vector2(0, size.y - 7), Vector2(0, 7)])
	draw_colored_polygon(frame, Color("#282023") if _highlight else Color(0.073, 0.062, 0.072, 0.95))
	frame.append(frame[0])
	draw_polyline(frame, outline, 1.1, true)
	draw_line(Vector2(8, 3), Vector2(size.x - 8, 3), Color("#483430"), 1.0, true)
	draw_rect(Rect2(7, 8, 39, 39), Color("#100e15"))
	draw_rect(Rect2(8, 9, 37, 37), outline.darkened(0.22), false, 1.0)
	draw_line(Vector2(50, 9), Vector2(50, 46), Color("#594238"), 1.0)
	draw_set_transform(Vector2(26.5, 27.5))
	_draw_glyph(_tone.darkened(0.10))
	draw_set_transform(Vector2.ZERO)

	var lettering: Font = get_theme_default_font()
	var title_size: int = 17
	while title_size > 13 and lettering.get_string_size(_title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x > size.x - 65:
		title_size -= 1
	draw_string(lettering, Vector2(58, 25), _title, HORIZONTAL_ALIGNMENT_LEFT, size.x - 64, title_size, IVORY)
	draw_string(ThemeDB.fallback_font, Vector2(58, 42), _detail,
		HORIZONTAL_ALIGNMENT_LEFT, size.x - 64, 12, _tone)
	draw_rect(Rect2(8, size.y - 10, size.x - 16, 3), Color("#352a2d"))
	if _fill > 0:
		draw_rect(Rect2(8, size.y - 10, _fill, 3), _tone if _highlight else _tone.darkened(0.23))


func _draw_glyph(metal: Color) -> void:
	match _ability:
		&"dash_strike":
			_draw_sword(metal)
			_stroke([Vector2(-15, 3), Vector2(-9, 3)], metal)
			_stroke([Vector2(-15, -3), Vector2(-6, -3)], metal.darkened(0.21))
		&"jump_slam":
			_stroke([Vector2(0, -14), Vector2(0, 4), Vector2(-6, -2)], metal, 2.4)
			_stroke([Vector2(0, 4), Vector2(6, -2)], metal, 2.4)
			_stroke([Vector2(-14, 11), Vector2(-7, 8), Vector2(0, 13), Vector2(7, 8), Vector2(14, 11)], metal)
		&"sig_greataxe":
			_stroke([Vector2(-11, 12), Vector2(8, -11)], metal, 2.6)
			_plate([Vector2(-7, -13), Vector2(1, -8), Vector2(9, -12),
				Vector2(12, -6), Vector2(7, 3), Vector2(3, -2), Vector2(-4, 0)], metal)
		&"sig_rapier":
			_draw_sword(metal, 0.54)
			draw_arc(Vector2(3, -2), 14, -0.75 * PI, -0.2 * PI, 12, metal.darkened(0.20), 1.1, true)
			draw_arc(Vector2(-1, 0), 14, 0.1 * PI, 0.54 * PI, 12, metal.darkened(0.25), 1.1, true)
		&"sig_warhammer":
			_stroke([Vector2(-9, 13), Vector2(2, -5)], metal, 3.0)
			_plate([Vector2(-5, -12), Vector2(3, -15), Vector2(14, -6),
				Vector2(10, 2), Vector2(0, -4)], metal)
			_stroke([Vector2(10, 7), Vector2(13, 11), Vector2(9, 14)], metal.darkened(0.22))
		&"sig_skeleton_blade":
			_plate([Vector2(-8, 4), Vector2(1, -7), Vector2(12, -13), Vector2(8, -3),
				Vector2(-4, 8)], metal)
			_stroke([Vector2(-12, 4), Vector2(-3, 10)], metal, 2.1)
			_stroke([Vector2(-6, 7), Vector2(-11, 13)], metal, 2.1)
		&"sig_short_sword":
			_draw_sword(metal)
			draw_arc(Vector2.ZERO, 15, -0.4 * PI, 0.45 * PI, 15, metal.darkened(0.19), 1.2, true)
			draw_arc(Vector2.ZERO, 15, 0.75 * PI, 1.51 * PI, 15, metal.darkened(0.27), 1.2, true)
		_:
			_stroke([Vector2(0, -8), Vector2(8, 0), Vector2(0, 8), Vector2(-8, 0), Vector2(0, -8)], metal)


func _draw_sword(metal: Color, width: float = 1.0) -> void:
	_plate([Vector2(-6, 3), Vector2(7, -11), Vector2(13, -13),
		Vector2(11, -7), Vector2(-3, 6) + Vector2(1, 1) * width], metal)
	_stroke([Vector2(-11, 1), Vector2(-1, 10)], metal, 1.4 + width)
	_stroke([Vector2(-6, 6), Vector2(-12, 12)], metal, 1.6 + width)


func _stroke(points: PackedVector2Array, tint: Color, width: float = 1.5) -> void:
	draw_polyline(points, tint, width, true)


func _plate(points: PackedVector2Array, metal: Color) -> void:
	draw_colored_polygon(points, metal.darkened(0.26))
	points.append(points[0])
	_stroke(points, metal, 1.2)
