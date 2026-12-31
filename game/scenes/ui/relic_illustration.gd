extends RefCounted

const Catalog := preload("res://data/relics/relic_catalog.gd")

# Art direction follows the individual item names, in catalog order.
const FORMS := [
	["hand", "coin", "gong", "glass", "winter_coin", "nail", "spur", "eye", "hilt", "latch"],
	["cup", "wax", "urn", "tooth", "shroud", "blade", "boot", "block", "hourglass", "coal"],
	["beads", "pouch", "vertebra", "coin", "tag", "bell", "belt", "glass", "weight", "coal"],
	["stitch", "flask", "sternum", "thorn", "ice", "helmet", "buckle", "salt", "hand_clock", "spring"],
	["candle", "bread", "star", "needle", "rib_ice", "shell", "boot", "heart", "hourglass", "coal"],
	["branch", "feather", "boot", "flint", "shoe", "spur", "knot", "wheel", "hourglass", "trap"],
	["blade", "fangs", "gong", "tooth", "thorn", "signet", "cloth", "tooth", "weight", "spring"],
	["water", "flask", "anvil", "wood", "flint", "bell", "boot", "wheel", "spring", "stitch"],
	["crest", "flask", "wax", "engraver", "vial", "staff", "ribbon", "heart", "hand_clock", "spring"],
	["stitch", "knot", "joint", "phalanx", "frozen_joint", "tendon", "knot", "jaw", "latch", "thorn"],
]

const METAL := Color("#887d6a")
const GOLD := Color("#ad8d52")
const IRON := Color("#5d6465")
const BONE := Color("#b4a084")
const WOOD := Color("#705044")
const CLOTH := Color("#774746")
const STONE := Color("#6a605e")
const SHADOW := Color("#18161a")

static var _form_variants: Dictionary[String, int] = _build_variants()

var _canvas: CanvasItem
var _rng := RandomNumberGenerator.new()
var _accent: Color
var _variant: int
var _item_id: String
var _current_form: String
var _capturing: bool
var _relief: Array[Dictionary] = []
var _transform: Transform2D
var _mounting: bool
var _object_depth: float
var _surface_depth: float


func paint(canvas: CanvasItem, id: String, frame: Transform2D) -> void:
	_canvas = canvas
	_build(id, frame)


func model_parts(id: String) -> Array[Dictionary]:
	_capturing = true
	_relief = []
	_build(id, Transform2D.IDENTITY)
	_capturing = false
	return _relief


func _build(id: String, frame: Transform2D) -> void:
	_rng.seed = id.hash()
	_item_id = id
	var entry: Dictionary = Catalog.entries[id]
	var effect: int = entry["effect"]
	var trigger: int = entry["trigger"]
	_variant = trigger * 11 + effect
	_accent = Color(Catalog.EFFECT_COLORS[effect]).lerp(STONE, 0.48)
	var form: String = FORMS[trigger][effect]
	match id:
		"ashen_heart": form = "heart"
		"hollow_tooth": form = "tooth"
		"pilgrim_spark": form = "flint"
	if id == "ashen_heart":
		_accent = Color("#b65f43")
	elif id == "pilgrim_spark":
		_accent = Color("#9e9760")
	_set_frame(frame)
	_set_frame(frame * Transform2D(_rng.randf_range(-0.15, 0.15), Vector2(36, 36)))
	var mounting: int = _form_variants.get(id, 0)
	var material: Color = IRON.lerp(GOLD, float((mounting + effect) % 4) / 4.0)
	var object_frame: Transform2D = frame * Transform2D(_rng.randf_range(-0.15, 0.15) - PI / 13.0 * float(mounting % 3), Vector2(36, 36))
	var proportions := Vector2(1.0 - 0.05 * float(mounting % 4), 1.0 - 0.035 * float((mounting + 1) % 4))
	var size: Vector2 = proportions * (0.90 if mounting != 0 else 1.0)
	_mounting = true
	_object_depth = 0.155
	_surface_depth = 0.0
	_mount(mounting, material)
	_mounting = false
	_set_frame(object_frame.scaled_local(size))
	_current_form = form
	_object_depth = _form_depth(form)
	_surface_depth = _object_depth * 0.49
	_draw_form(form)
	_bindings(mounting, material)
	_add_makers_mark(id)
	_set_frame(frame)


func _add_makers_mark(id: String) -> void:
	match id:
		"parry_mend":
			for i: int in 3:
				_disk(Vector2(-4 + i * 4, 10), 1.55, BONE.lightened(0.35), 5)
		"kill_shard":
			_disk(Vector2(-6, 6), 2.3, SHADOW, 7)
			_arc(Vector2(-6, 6), 2.9, 0.1, 2.4, 8, GOLD.lightened(0.26), 0.7, true)
		"parry_breath", "hurt_fury":
			for i: int in 5:
				_disk(Vector2(-9 + i * 4, 10 + i % 2), 0.85, BONE.lightened(0.34), 5)
		"jump_slam_pulse", "signature_fury":
			_line([-5,5, -2,-1, 0,3, 3,-4, 6,4], Color("#d98a50"), 1.2)
		"dash_breath":
			_line([-14,14, -9,18, -14,20], CLOTH.lightened(0.12), 1.5)
		"execution_mend", "hurt_mend":
			_line([-9,-8, -9,-4, -6,-8, -6,-4, -3,-8, -3,-4], WOOD, 0.9)


func _draw_form(form: String) -> void:
	match form:
		"coin", "wax", "crest", "signet", "buckle", "eye", "wheel", "gong", "hand_clock":
			_medallion(form)
		"cup", "urn", "flask", "vial", "bell", "candle", "shell", "salt":
			_vessel(form)
		"glass", "ice", "winter_coin", "rib_ice", "frozen_joint", "flint", "tooth", "thorn", "wood", "coal", "star", "heart", "water":
			_fragment(form)
		"blade", "engraver", "hilt", "nail", "needle", "staff", "feather", "branch":
			_long_form(form)
		"cloth", "shroud", "ribbon", "stitch", "pouch", "belt", "boot", "tag", "knot", "beads", "bread":
			_soft_form(form)
		"latch", "spring", "trap", "weight", "block", "anvil", "hourglass", "shoe", "spur":
			_mechanism(form)
		_:
			_bones(form)


func _medallion(form: String) -> void:
	var color: Color = GOLD if form in ["coin", "signet", "buckle", "hand_clock"] else IRON
	var outline: Array = [-24,-10, -14,-23, 10,-25, 24,-14, 25,8, 15,21, -6,24, -23,12]
	match form:
		"wax":
			color = CLOTH
			outline = [-24,-12, -16,-22, 1,-18, 12,-24, 21,-13, 19,5, 25,13, 12,20, -1,17, -11,25, -23,13]
		"crest": outline = [-23,-21, 0,-16, 23,-21, 21,3, 10,20, 0,27, -16,14, -23,-2]
		"eye": outline = [-27,0, -13,-14, 4,-16, 17,-11, 28,0, 15,13, 0,17, -16,12]
		"buckle": outline = [-24,-20, 21,-20, 27,-6, 24,19, -20,22, -26,8]
	_plate(outline, color, 0.18)
	if form == "crest":
		_line([-15,-11, 1,-8, 16,-12, 12,9, 0,18, -12,7, -15,-11], SHADOW, 1.8)
		_face([-3,-8, 5,-10, 3,-2, 11,0, 1,13, -2,5, -9,4], _accent.lightened(0.18))
	elif form == "eye":
		_disk(Vector2(0, 0), 11, _accent, 10)
		_face([0,-10, 4,-2, 0,9, -4,0], SHADOW)
		_disk(Vector2(-3, -4), 2.0, BONE, 5)
	else:
		var radius: float = 14.5 if form in ["wheel", "gong", "hand_clock"] else 12.0
		_disk(Vector2(0, -1), radius, color.darkened(0.47), 12)
		_arc(Vector2(0, -1), radius, 2.9, 5.3, 14, color.lightened(0.28), 1.15, true)
		if form in ["wheel", "buckle"]:
			for i: int in 6:
				var p: Vector2 = Vector2.from_angle(i * TAU / 6.0) * (radius + 2.0)
				_stroke(p, Vector2.ZERO, color.lightened(0.20), 2.6, true)
		elif form == "hand_clock":
			for i: int in 12:
				var d := Vector2.from_angle(i * TAU / 12.0)
				_stroke(d * 10, d * 13, BONE, 1.1, true)
			_line([4,-9, 0,0, -7,4], BONE, 1.5)
		elif form == "gong":
			_disk(Vector2(-1, -2), 5, color.lightened(0.21), 9)
			_line([-17,-7, -10,-3, -4,-4, 3,1, 10,1, 19,9], SHADOW, 1.5)
		else:
			_stamp(Vector2(0, -2), _accent.lightened(0.29), 1.05)
	if form in ["coin", "signet", "wax"]:
		_line([-12,-22, -8,-29, -1,-31, 4,-26], color.darkened(0.27), 2.3)
	_rivets(color)


func _vessel(form: String) -> void:
	var color: Color = _accent.lerp(METAL, 0.4)
	var outline: Array = [-11,-25, 10,-25, 9,-16, 18,-7, 20,14, 13,23, -12,25, -19,14, -18,-5, -10,-16]
	match form:
		"bell":
			outline = [-6,-24, 8,-22, 13,-13, 17,8, 24,17, 15,22, -19,21, -25,17, -17,8, -14,-14]
			color = GOLD
		"cup":
			outline = [-21,-21, 21,-22, 16,-7, 8,2, 4,3, 5,15, 13,20, 14,23, -15,23, -13,18, -5,15, -5,3, -15,-5]
			color = GOLD
		"urn":
			outline = [-15,-22, 15,-23, 12,-16, 24,-5, 25,12, 16,23, -13,24, -22,16, -24,-2, -13,-16]
			color = STONE.lerp(CLOTH, 0.42)
		"vial":
			outline = [-7,-27, 8,-27, 7,-16, 12,-9, 11,23, 6,28, -10,26, -13,18, -12,-8, -7,-16]
		"candle":
			outline = [-14,-13, -7,-18, 6,-19, 13,-14, 13,23, 2,26, -14,23]
			color = BONE
		"shell":
			outline = [-19,-11, -9,-24, 7,-24, 21,-16, 24,-1, 17,15, 4,28, -6,19, -15,11, -22,3]
			color = BONE.darkened(0.32)
		"salt":
			outline = [-22,7, -14,-5, -11,-16, -3,-12, 5,-23, 13,-17, 14,-9, 20,-5, 24,12, 15,20, -11,23, -23,17]
			color = CLOTH
	_plate(outline, color, 0.3)
	match form:
		"bell", "cup", "urn":
			var rim_y: float = 16.0 if form == "bell" else -18.0
			_line([-16,rim_y, -7,rim_y + 3, 8,rim_y + 3, 16,rim_y - 1], BONE, 1.6)
			_stamp(Vector2(0, 0), color.lightened(0.25), 0.90)
			if form == "bell":
				_disk(Vector2(2, 23), 4, METAL, 7)
		"candle":
			_line([0,-13, 1,-22], SHADOW, 2.0)
			_face([1,-31, 7,-25, 4,-21, -2,-21, -4,-24], Color("#c88149"))
			_line([-7,-15, -9,0, -5,4, -4,-3], BONE.lightened(0.35), 2)
		"shell", "salt":
			for i: int in 7:
				var x: float = float(i - 3) * 4.0
				_stroke(Vector2(x, -6 + absf(x) * 0.32), Vector2(x * 0.64, 15), color.lightened(0.27), 1.0, true)
		_:
			_face([-12,0, -4,-2, 11,0, 11,14, 5,19, -8,19, -13,13], _accent.darkened(0.29))
			_line([-11,1, -3,0, 9,1], _accent.lightened(0.40), 1.1)
			_line([-6,-20, 7,-20], BONE, 2.5)
			_line([-12,-6, -13,3, -13,9], BONE, 1.4)


func _fragment(form: String) -> void:
	var color: Color = _accent
	var outline: Array = [-22,-13, -6,-25, 14,-21, 24,-4, 20,14, 4,26, -17,18]
	match form:
		"winter_coin":
			outline = [-25,-6, -16,-12, -12,-25, 3,-17, 15,-23, 12,-11, 25,-4, 17,8, 24,16, 5,17, 1,27, -10,16, -24,14]
			color = METAL.lerp(_accent, 0.39)
		"rib_ice":
			outline = [-24,-21, -11,-24, 1,-19, 13,-16, 24,-3, 21,12, 12,24, 2,26, 4,17, 11,9, 8,0, -4,-6, -15,-10]
			color = BONE.lerp(_accent, 0.62)
		"frozen_joint":
			outline = [-22,-13, -15,-19, -10,-29, -1,-15, 15,-22, 12,-9, 26,-2, 20,5, 23,16, 10,18, 3,26, -6,21, -19,24, -23,11, -16,5]
			color = BONE.lerp(_accent, 0.62)
		"ice", "glass":
			outline = [-21,-5, -5,-27, 6,-15, 20,-25, 23,-5, 18,17, 2,26, -14,18]
		"tooth", "thorn":
			outline = [-22,-12, -13,-24, 4,-23, 18,-15, 22,-1, 13,17, 7,28, 4,14, -4,8, -15,8]
			color = BONE if form == "tooth" else METAL.lerp(_accent, 0.2)
		"wood":
			outline = [-20,-18, -6,-28, -4,-17, 15,-24, 13,-4, 24,3, 9,13, 5,27, -9,15, -21,18]
			color = WOOD
		"coal":
			outline = [-25,-7, -13,-22, 4,-18, 16,-24, 23,-10, 25,9, 13,20, -6,25, -23,14]
			color = Color("#504443")
		"star":
			outline = [-3,-27, 8,-10, 25,-9, 15,4, 20,20, 2,16, -11,25, -13,9, -27,-1, -9,-12]
			color = GOLD.lerp(_accent, 0.46)
		"heart":
			outline = [-26,-11, -18,-22, -5,-23, 2,-16, 13,-24, 24,-17, 25,-3, 15,13, 1,27, -14,15, -23,2]
			color = Color("#8d4a3e").lerp(_accent, 0.35)
		"water":
			outline = [-2,-28, 8,-15, 18,-2, 22,12, 12,23, -3,26, -17,18, -21,5, -13,-10]
			color = Color("#597e84")
	_plate(outline, color, 0.21)
	if form == "tooth" or form == "thorn":
		_line([-13,-16, -4,-20, 7,-17, 12,-10, 14,-3], BONE.lightened(0.28), 1.6)
		_line([-11,0, -2,-6, 0,-15, 4,-18], color.darkened(0.46), 1.3)
	elif form == "heart":
		_line([5,-18, 1,-10, 5,-4, -3,3, -2,10, -9,16], _accent.lightened(0.27), 2.1)
		_line([1,-10, -9,-13, -13,-18], SHADOW, 1.4)
	elif form == "water":
		_line([-5,-16, -11,-6, -13,4, -7,12], BONE.lerp(color, 0.38), 1.8)
	else:
		var vein: Color = Color("#e08a53") if form == "coal" else color.lightened(0.35)
		_face([-12,-11, -4,-18, 6,-12, 12,0, 8,10, -3,1], color.lightened(0.14))
		_line([-15,10, -5,4, -2,-6, 5,-10, 8,-16], vein, 1.35)
		_line([-2,-6, 8,-3, 16,4], vein.darkened(0.1), 0.85)
		_line([-6,17, 4,19, 12,14], color.darkened(0.32), 1.25)


func _long_form(form: String) -> void:
	var color: Color = IRON
	var outline: Array = [-24,21, -20,11, -13,5, -12,0, -7,0, 13,-24, 25,-28, 22,-15, 2,7, 5,11, -1,15, -6,11, -17,26]
	match form:
		"engraver":
			color = GOLD
			outline = [-24,18, -17,11, -11,9, 2,-2, 13,-19, 26,-23, 21,-13, 8,1, -3,12, -4,18, -17,27]
		"hilt": outline = [-25,19, -20,11, -12,9, -3,1, -8,-3, -2,-9, 5,-6, 12,-15, 18,-15, 19,-7, 13,2, 19,7, 14,12, 8,9, 1,16, -10,22, -19,27]
		"nail", "needle":
			outline = [-23,21, -23,14, -18,9, -13,13, 23,-27, 24,-20, -8,18, -13,24, -18,26]
			color = METAL
		"staff", "branch":
			outline = [-23,23, -18,10, -8,0, -4,-9, -7,-18, -3,-25, 4,-16, 5,-8, 17,-23, 24,-24, 22,-15, 10,0, 3,11, -13,26]
			color = WOOD
		"feather":
			outline = [-22,25, -12,9, -15,0, -9,-12, 3,-21, 23,-29, 21,-14, 14,-4, 17,-6, 8,8, -8,12, -18,26]
			color = _accent.lerp(BONE, 0.28)
	_plate(outline, color, 0.29)
	_line([-18,20, -8,11, 0,1, 13,-13, 20,-23], color.lightened(0.39), 1.4)
	if form == "blade" or form == "hilt":
		_line([-13,1, -8,6, -1,10, 5,11], GOLD, 2.8)
	for i: int in 5:
		var step: float = i * 2.5
		_line([-22 + step,16 - step, -17 + step,21 - step], color.darkened(0.34), 1.1)


func _soft_form(form: String) -> void:
	var color: Color = CLOTH
	var outline: Array = [-17,-21, 10,-23, 21,-13, 17,-2, 24,12, 12,25, 0,19, -13,24, -22,14, -20,-3]
	match form:
		"shroud":
			color = Color("#797072")
			outline = [-19,-24, -7,-21, 12,-26, 19,-17, 15,-1, 21,11, 10,27, 4,21, -7,27, -10,18, -19,20, -14,2, -21,-9]
		"ribbon":
			color = Color("#70433d")
			outline = [-18,-26, -4,-22, 11,-24, 20,-14, 17,2, 13,11, 19,25, 6,23, 2,13, 5,-5, -6,-12, -8,0, -15,17, -25,13, -20,4, -26,-5]
		"pouch": outline = [-11,-23, 13,-23, 9,-10, 18,-1, 24,14, 17,24, -10,25, -23,19, -24,9, -17,-2, -8,-11]
		"boot":
			outline = [-15,-26, 5,-25, 7,-8, 7,3, 20,9, 26,14, 23,23, -3,26, -20,22, -18,6]
			color = WOOD
			match _item_id:
				"execution_stride":
					outline = [-16,-28, 4,-24, 6,-10, 4,1, 21,9, 25,15, 20,22, -9,23, -18,17]
					color = Color("#59423b")
				"crisis_stride":
					outline = [-23,2, -15,-17, 0,-12, 3,1, 20,4, 28,14, 24,21, -19,23, -25,14]
					color = Color("#896b49")
				"dash_pulse":
					outline = [-13,-23, 8,-22, 7,-8, 10,0, 20,4, 25,16, 21,22, 2,19, -15,23, -21,13]
					color = Color("#684842")
				"jump_slam_stride":
					outline = [-18,-26, 10,-25, 16,-15, 12,0, 24,6, 25,18, 19,25, -19,22, -22,10]
					color = IRON
		"tag":
			outline = [-10,-26, 8,-26, 20,-14, 18,24, -18,24, -18,-13]
			color = METAL
		"belt":
			outline = [-26,-7, -21,-16, 25,-8, 26,7, 17,14, -27,5]
			color = WOOD
		"bread":
			outline = [-26,2, -19,-15, -4,-22, 14,-18, 24,-4, 25,9, 16,20, -8,22, -22,14]
			color = Color("#a17c54")
	if form in ["knot", "beads"]:
		_line([-18,-15, -2,-24, 17,-18, 22,-5, 14,12, 3,16, -15,11, -22,-3, -18,-15], WOOD, 5.2)
		for i: int in 11:
			var rot: float = i * TAU / 11.0
			_disk(Vector2(cos(rot) * 21, sin(rot) * 20 - 3), 4 if form == "beads" else 3, BONE if i % 3 == 0 else color, 6)
		_line([1,14, 7,24, 2,28, -5,23, 1,14], GOLD, 2.6)
		_stamp(Vector2(0, -4), _accent, 1)
		return
	_plate(outline, color, 0.16)
	var seam_y: float = -9.0 if form == "pouch" else 6.0
	_line([-16,seam_y, -5,seam_y + 3, 6,seam_y + 2, 16,seam_y], color.darkened(0.4), 2.2)
	for i: int in 8:
		var x: float = -14 + i * 4.0
		_line([x,seam_y + 1, x + 1,seam_y + 4], BONE.darkened(0.15), 0.9)
	if form == "boot":
		if _item_id == "dash_pulse":
			_line([-13,15, -3,12, 3,14, 14,11, 21,13], Color("#db8b53"), 1.65)
		elif _item_id == "jump_slam_stride":
			for x: float in [-14, -5, 6, 16]:
				_disk(Vector2(x, 17), 2.2, GOLD, 6)
			_line([-12,-18, 11,-17, 8,-5, -12,-8], METAL.lightened(0.35), 1.7)
		else:
			for y: float in [-16, -9, -3]:
				_line([-12,y, 4,y], METAL, 2.2)
	elif form == "bread":
		for x: float in [-14, -5, 4, 12]:
			_line([x,-10, x - 5,0], BONE, 1.9)
	else:
		_stamp(Vector2(0, -10), color.lightened(0.29), 0.83)


func _mechanism(form: String) -> void:
	var color: Color = IRON.lerp(GOLD, 0.26)
	var outline: Array = [-24,-17, 7,-22, 22,-10, 20,16, 6,24, -22,16]
	match form:
		"hourglass": outline = [-21,-25, 20,-25, 19,-17, 7,0, 18,16, 21,24, -20,25, -21,17, -8,0, -20,-17]
		"anvil": outline = [-29,-12, -15,-17, 24,-19, 28,-10, 6,-3, 5,9, 16,16, 16,22, -17,23, -18,16, -6,9, -8,-1]
		"shoe", "spur": outline = [-24,-18, -15,-22, -13,-7, -7,7, 1,12, 12,5, 14,-19, 24,-19, 24,8, 12,21, -1,25, -15,17, -24,2]
		"trap": outline = [-27,-15, -12,-24, 14,-22, 27,-11, 26,16, 12,24, -18,22, -27,9]
		"block":
			outline = [-24,-13, -9,-22, 24,-18, 26,12, 13,24, -24,17]
			color = WOOD
	_plate(outline, color, 0.2)
	match form:
		"hourglass":
			_face([-11,-15, 12,-15, 3,0, 12,15, -12,16, -3,0], Color("#657170"))
			_face([-10,14, 0,7, 11,15, 10,17, -11,17], GOLD)
			_line([-7,-10, 7,-10, 1,-4, 0,6], BONE, 1.3)
		"spring":
			for i: int in 7:
				var x: float = -16.0 + 5.0 * i
				_line([x,-8, x + 6,-5, x + 5,8, x + 1,11, x - 2,8], METAL.lightened(0.31), 2.2)
		"shoe", "spur":
			for side: int in [-1, 1]:
				for y: float in [-12, -4, 4]:
					_disk(Vector2(side * 18, y), 1.8, SHADOW, 5)
			if form == "spur":
				_disk(Vector2(0, 18), 6, GOLD, 7)
		"trap", "latch":
			_shape_latch(color, form == "trap")
		_:
			_line([-19,-10, -10,-14, 13,-14, 20,-11], BONE.lerp(color, 0.4), 1.7)
			_stamp(Vector2(0, 4), _accent.lightened(0.20), 0.9)


func _shape_latch(color: Color, trap: bool) -> void:
	_face([-17,-7, 13,-9, 18,6, -13,11], SHADOW)
	_line([-18,3, 1,1, 14,-2], GOLD, 3.2)
	if trap:
		for i: int in 5:
			var x: float = -17.0 + i * 7.0
			_face([x,-12, x+4,-13, x+2,-4], color.lightened(0.35))
			_face([x,12, x+4,11, x+2,4], color.lightened(0.35))
	_rivets(color)


func _bones(form: String) -> void:
	var outline: Array = [-23,16, -25,9, -19,3, -13,5, 11,-19, 11,-23, 17,-26, 24,-23, 26,-15, 20,-10, 15,-12, -9,11, -10,19, -16,22]
	match form:
		"vertebra": outline = [-25,-6, -14,-13, -9,-23, 2,-20, 7,-26, 13,-16, 24,-9, 20,4, 12,5, 8,19, -1,24, -12,14, -15,7, -25,6]
		"sternum": outline = [-18,-21, -6,-16, -1,-25, 10,-23, 15,-17, 21,-19, 20,-10, 9,-6, 15,0, 7,7, 9,15, 2,27, -6,16, -8,5, -18,0, -13,-7, -22,-10]
		"joint": outline = [-25,-19, -17,-23, -9,-14, 7,-11, 19,-15, 24,-7, 20,1, 12,5, 13,16, 5,22, -2,20, -8,26, -19,22, -20,15, -11,5, -15,-4, -26,-10]
		"phalanx": outline = [-24,21, -22,12, -16,9, -10,7, 7,-14, 10,-22, 17,-26, 23,-21, 21,-14, 16,-10, -5,13, -7,20, -17,26]
		"tendon": outline = [-19,-19, -5,-24, 13,-17, 19,-8, 14,1, 21,11, 17,22, 5,26, -2,19, -3,9, -17,2, -22,-8]
		"jaw": outline = [-25,-18, -15,-19, -12,-7, -5,4, 7,6, 16,-3, 19,-18, 27,-15, 24,7, 11,22, -7,23, -19,11]
		"hand": outline = [-21,22, -25,8, -26,-3, -19,-6, -14,0, -15,-18, -11,-24, -5,-21, -3,-10, 0,-25, 6,-26, 9,-21, 7,-11, 14,-22, 19,-19, 19,-12, 25,-15, 26,-8, 18,12, 8,23, -8,27]
		"fangs": outline = [-25,-15, -14,-22, -4,-15, 0,-4, 6,-17, 21,-22, 24,-11, 15,0, 10,21, 4,16, 1,8, -7,18, -13,13, -14,-1]
	_plate(outline, BONE, 0.23)
	if form == "vertebra":
		_disk(Vector2(-2, -2), 5, SHADOW, 8)
		_line([-11,5, -6,6, 1,11, 5,9, 7,4], Color("#cf7849"), 1.5)
	elif form == "tendon":
		_line([-16,-9, -8,-10, 6,-2, 11,8, 5,13, -2,10, -4,4], CLOTH, 3)
	elif form == "jaw":
		for i: int in 7:
			var x: float = -15.0 + 4.7 * i
			_face([x,5, x+1,-3, x+5,-1, x+4,7], BONE.lightened(0.22))
	else:
		_line([-17,15, -12,8, 7,-11, 15,-17], BONE.lightened(0.27), 1.2)
		_line([-6,6, 1,6, 0,1, 7,1], WOOD, 1.1)


func _plate(outline: Array, color: Color, wear: float) -> void:
	var polygon: PackedVector2Array = _path(outline)
	if _capturing:
		var center: float = -_object_depth * 0.22 if _mounting else 0.0
		_capture(polygon, color, center, _object_depth, true)
		return
	var shadow := PackedVector2Array()
	for point: Vector2 in polygon:
		shadow.append(point + Vector2(1.7, 2.6))
	_canvas.draw_colored_polygon(shadow, Color(0.04, 0.035, 0.04, 0.68))
	var tones := PackedColorArray()
	for point: Vector2 in polygon:
		var light: float = clampf((point.x * -0.44 - point.y * 0.86) / 37.0, -0.62, 0.69)
		tones.append(color.lightened(light * 0.42) if light >= 0.0 else color.darkened(-light * 0.54))
	_canvas.draw_polygon(polygon, tones)
	var closed: PackedVector2Array = polygon.duplicate()
	closed.append(polygon[0])
	_polyline(closed, SHADOW, 1.2, true)
	for i: int in polygon.size():
		var a: Vector2 = polygon[i]
		var b: Vector2 = polygon[(i + 1) % polygon.size()]
		var mid: Vector2 = (a + b) * 0.5
		var shade: Color = color.lightened(0.34) if mid.y + mid.x * 0.35 < 0 else color.darkened(0.35)
		_stroke(a.lerp(Vector2.ZERO, 0.045), b.lerp(Vector2.ZERO, 0.045), shade, 0.85, true)
	for i: int in 150:
		var at := Vector2(_rng.randf_range(-27, 27), _rng.randf_range(-27, 27))
		if Geometry2D.is_point_in_polygon(at, polygon):
			var fleck: Color = Color(0.15, 0.105, 0.09, wear) if i % 3 else Color(0.89, 0.77, 0.56, wear)
			_canvas.draw_rect(Rect2(at, Vector2(_rng.randf_range(0.45, 1.9), _rng.randf_range(0.45, 1.3))), fleck)
	for i: int in 9:
		var at := Vector2(_rng.randf_range(-20, 20), _rng.randf_range(-20, 20))
		var end: Vector2 = at + Vector2(_rng.randf_range(-4, 4), _rng.randf_range(-6, -1))
		if Geometry2D.is_point_in_polygon(at, polygon) and Geometry2D.is_point_in_polygon(end, polygon):
			_stroke(at, end, Color(0.09, 0.07, 0.07, 0.30), 0.65, true)


func _stamp(at: Vector2, color: Color, size: float) -> void:
	# Hand-cut marks engraved into the object.
	var marks := [
		[-6,4, -3,-5, 0,1, 4,-6, 6,4],
		[-6,-4, 5,-4, 2,1, 5,5, -6,5],
		[-6,4, 0,-6, 6,4, 0,1, -6,4],
		[-6,-4, 0,-5, 6,-4, 3,2, 0,5, -3,2, -6,-4],
		[-6,-2, -2,-5, 3,-5, 6,-2, 3,3, -2,4, -6,-2],
	]
	var path: PackedVector2Array = _path(marks[_variant % marks.size()])
	for i: int in path.size():
		path[i] = at + path[i] * size
	_polyline(path, SHADOW, 2.2, true)
	_polyline(path, color, 0.95, true)


func _rivets(color: Color) -> void:
	for side: int in [-1, 1]:
		_disk(Vector2(side * 16, 1), 2.25, color.darkened(0.59), 6)
		_disk(Vector2(side * 16 - 0.35, 0.65), 1.3, color.lightened(0.40), 6)


func _disk(at: Vector2, radius: float, color: Color, sides: int) -> void:
	var path := PackedVector2Array()
	for i: int in sides:
		path.append(at + Vector2.from_angle(i * TAU / sides) * radius)
	if _capturing and _current_form in ["beads", "knot"] and radius >= 2.8:
		_capture(path, color, 0.015, radius * 0.034, true)
	else:
		_draw_detail(path, color)


func _face(values: Array, color: Color) -> void:
	_draw_detail(_path(values), color)


func _line(values: Array, color: Color, width: float) -> void:
	_polyline(_path(values), color, width, true)


static func _path(values: Array) -> PackedVector2Array:
	var polygon := PackedVector2Array()
	for i: int in range(0, values.size(), 2):
		polygon.append(Vector2(float(values[i]), float(values[i + 1])))
	return polygon


static func _build_variants() -> Dictionary[String, int]:
	var variants: Dictionary[String, int] = {}
	var used: Dictionary[String, int] = {"heart": 1, "tooth": 1, "flint": 1}
	for trigger: int in FORMS.size():
		for effect: int in FORMS[trigger].size():
			var form: String = FORMS[trigger][effect]
			var key: String = "%s_%s" % [Catalog.TRIGGER_KEYS[trigger], Catalog.EFFECT_KEYS[effect]]
			variants[key] = used.get(form, 0)
			used[form] = variants[key] + 1
	return variants


func _mount(style: int, color: Color) -> void:
	match style:
		1: # Broken, curved suspension ring.
			_arc(Vector2(-15, -20), 8.0, -3.09, 1.65, 16, SHADOW, 5.2, true)
			_arc(Vector2(-15, -20), 8.0, -3.09, 1.65, 16, color, 3.2, true)
			_arc(Vector2(-15, -21), 8.0, -2.9, -0.5, 10, color.lightened(0.39), 1.0, true)
		2: # A length of torn fabric with a stitched hem.
			_plate([-22,2, -13,5, -12,29, -18,26, -24,32, -23,17, -29,22], CLOTH.darkened(0.12), 0.13)
			_line([-25,22, -24,16, -24,11, -22,7], BONE.darkened(0.17), 1.1)
		3: # A long strap and square fastener.
			_plate([-25,21, -19,27, 24,-18, 19,-24], WOOD, 0.2)
			_line([-27,20, -23,28, -16,23, -22,16, -27,20], color, 2.4)
		4: # Broken wax impressed onto an old backing plate.
			_plate([-29,-15, -22,-25, 3,-27, 14,-13, 27,-8, 28,20, 12,29, -15,24, -27,10], color.darkened(0.40), 0.28)
		5: # Forked iron holder.
			_plate([-27,-17, -19,-16, -15,4, -7,19, 9,19, 19,5, 23,-13, 29,-12, 27,11, 14,25, 2,29, -11,27, -22,14], IRON, 0.21)
		6: # A chain hangs from two repair holes.
			for i: int in 6:
				var p := Vector2(-24.0 + i * 5.8, 15.0 + sin(float(i) / 5.0 * PI) * 11.0)
				var oval := PackedVector2Array()
				for step: int in 10:
					var spin: float = step * TAU / 9.0
					oval.append(p + Vector2(cos(spin) * 4.2, sin(spin) * 2.8).rotated((i - 2) * 0.34))
				_polyline(oval, SHADOW, 3.2, true)
				_polyline(oval, color, 1.85, true)
		7: # Pegs through a rough strip of blackened wood.
			_plate([-26,-6, -21,-16, 25,-15, 29,-8, 23,16, -21,18, -28,12], WOOD.darkened(0.34), 0.26)
			for side: int in [-1, 1]:
				_disk(Vector2(side * 22, -8), 3.0, color, 6)


func _bindings(style: int, color: Color) -> void:
	match style:
		1:
			_line([-21,-15, -17,-13, -12,-15], color.lightened(0.19), 1.8)
		2:
			for i: int in 3:
				_line([-16 + i * 2,9, -15 + i * 2,14], CLOTH.lightened(0.10), 1.35)
		3:
			_line([4,-6, 8,-11, 12,-15, 15,-18], WOOD, 3.0)
			_line([8,-11, 11,-10], color, 1.7)
		4:
			_line([-17,-11, -11,-7, -5,-8, 3,-1], color.lightened(0.30), 1.45)
		5:
			_line([-11,17, -6,21, 8,20, 13,16], color, 2.1)
		6:
			_disk(Vector2(-16, 11), 2.2, color, 6)
			_disk(Vector2(15, 12), 2.2, color, 6)
		7:
			_line([-14,-6, -7,-8, -2,-5, 3,-6], CLOTH.darkened(0.36), 2.2)


func _set_frame(frame: Transform2D) -> void:
	_transform = frame
	if not _capturing:
		_canvas.draw_set_transform_matrix(frame)


func _capture(points: PackedVector2Array, color: Color, depth_at: float, thickness: float, bevel: bool) -> void:
	var polygon := PackedVector2Array()
	for point: Vector2 in points:
		polygon.append(_transform * point - Vector2(36, 36))
	_relief.append({"points": polygon, "color": color, "depth_at": depth_at, "thickness": thickness, "bevel": bevel})


func _draw_detail(points: PackedVector2Array, color: Color) -> void:
	if _capturing:
		var center: float = -0.07 if _mounting else _surface_depth
		_capture(points, color, center, 0.035, false)
		if not _mounting:
			_surface_depth += 0.002
	else:
		_canvas.draw_colored_polygon(points, color)


func _polyline(points: PackedVector2Array, color: Color, width: float, antialias: bool) -> void:
	if not _capturing:
		_canvas.draw_polyline(points, color, width, antialias)
		return
	for i: int in points.size() - 1:
		_stroke(points[i], points[i + 1], color, width, antialias)


func _stroke(a: Vector2, b: Vector2, color: Color, width: float, antialias: bool) -> void:
	if not _capturing:
		_canvas.draw_line(a, b, color, width, antialias)
		return
	if a.is_equal_approx(b):
		return
	var edge: Vector2 = a.direction_to(b).orthogonal() * width * 0.5
	var cord: bool = _current_form in ["beads", "knot"] and width >= 2.4 and not _mounting
	var center: float = -0.065 if _mounting else _surface_depth + 0.017
	if cord:
		center = 0.0
	var thickness: float = width * 0.0145 if cord else (0.060 if _mounting else 0.013)
	_capture(PackedVector2Array([a - edge, b - edge, b + edge, a + edge]), color, center,
		thickness, _mounting or cord)
	if not _mounting and not cord:
		_surface_depth += 0.0006


func _arc(at: Vector2, radius: float, start: float, end: float, samples: int, color: Color,
		width: float, antialias: bool) -> void:
	if not _capturing:
		_canvas.draw_arc(at, radius, start, end, samples, color, width, antialias)
		return
	var points := PackedVector2Array()
	for i: int in samples:
		points.append(at + Vector2.from_angle(lerpf(start, end, float(i) / float(samples - 1))) * radius)
	_polyline(points, color, width, antialias)


static func _form_depth(form: String) -> float:
	match form:
		"urn", "flask", "pouch", "bell", "bread", "candle", "heart", "cup", "shell", "coal":
			return 0.42
		"glass", "ice", "rib_ice", "frozen_joint", "flint", "joint", "sternum", "boot", "anvil", "block", "vial":
			return 0.30
		"long_form", "blade", "needle", "feather", "cloth", "ribbon", "shroud":
			return 0.13
		_:
			return 0.21
