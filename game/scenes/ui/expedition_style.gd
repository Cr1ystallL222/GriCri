extends RefCounted

const GOLD := Color("#e8bf83")
const PALE := Color("#ede0cf")
const MUTED := Color("#bdab9c")
const DARK := Color("#19151a")

static func box(fill: Color, rim: Color, margin: int = 12) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = rim
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_top = margin
	style.content_margin_bottom = margin
	style.content_margin_left = margin
	style.content_margin_right = margin
	return style

static func theme() -> Theme:
	var skin := Theme.new()
	skin.default_font_size = 16
	skin.set_color(&"font_color", &"Label", PALE)
	skin.set_color(&"font_color", &"Button", PALE)
	skin.set_color(&"font_hover_color", &"Button", GOLD)
	skin.set_color(&"font_disabled_color", &"Button", Color("#a7998d"))
	skin.set_stylebox(&"normal", &"Button", box(Color("#2e2529"), Color("#695344"), 9))
	skin.set_stylebox(&"hover", &"Button", box(Color("#47332c"), GOLD, 9))
	skin.set_stylebox(&"pressed", &"Button", box(Color("#543a31"), GOLD, 9))
	skin.set_stylebox(&"disabled", &"Button", box(Color("#211d23"), Color("#493c3c"), 9))
	skin.set_stylebox(&"focus", &"Button", box(Color.TRANSPARENT, GOLD, 0))
	skin.set_stylebox(&"panel", &"PanelContainer", box(DARK, Color("#896f56"), 14))
	return skin

static func label(caption: String, pixels: int = 16, tint: Color = PALE) -> Label:
	var result := Label.new()
	result.text = caption
	result.add_theme_color_override(&"font_color", tint)
	result.add_theme_font_size_override(&"font_size", pixels)
	return result

static func heading(caption: String, pixels: int) -> Label:
	var result: Label = label(caption, pixels, GOLD)
	var serif := SystemFont.new()
	serif.font_names = PackedStringArray(["Georgia", "DejaVu Serif"])
	result.add_theme_font_override(&"font", serif)
	return result
