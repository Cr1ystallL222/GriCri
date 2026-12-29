extends RefCounted

enum Harness { PLATE, BRIGANDINE, RELIC, CRUSADER, GUARD, HUNTER, PRISONER }

const CHIP := preload("res://assets/models/enemies/skeleton/skull_chip.glb")
const SHAFT := preload("res://assets/models/enemies/skeleton/embedded_shaft.glb")
const HELM := preload("res://assets/models/enemies/skeleton/grave_helm.glb")
const KETTLE := preload("res://assets/models/enemies/skeleton/watch_helm.glb")
const HOOD := preload("res://assets/models/enemies/skeleton/archer_cowl.glb")
const COIF := preload("res://assets/models/enemies/skeleton/coif.glb")
const MASK := preload("res://assets/models/enemies/skeleton/iron_mask.glb")
const BARREL := preload("res://assets/models/enemies/skeleton/pilgrim_helm.glb")
const DIADEM := preload("res://assets/models/enemies/skeleton/regent_helm.glb")
const SHEATH := preload("res://assets/models/enemies/skeleton/scabbard.glb")
const SHACKLE := preload("res://assets/models/enemies/skeleton/manacle.glb")
const RED_SASH := preload("res://assets/models/enemies/skeleton/vermilion_sash.glb")
const GREEN_SASH := preload("res://assets/models/enemies/skeleton/verdigris_sash.glb")
const CUIRASSES: Array[PackedScene] = [
	preload("res://assets/models/enemies/skeleton/crusader.glb"),
	preload("res://assets/models/enemies/skeleton/royal_guard.glb"),
	preload("res://assets/models/enemies/skeleton/huntsman.glb"),
	preload("res://assets/models/enemies/skeleton/prisoner.glb"),
]
const SHOULDERS: Array[PackedScene] = [
	preload("res://assets/models/enemies/skeleton/swordsman_pauldron.glb"),
	preload("res://assets/models/enemies/skeleton/cleft_pauldron.glb"),
	preload("res://assets/models/enemies/skeleton/shorn_pauldron.glb"),
]
const KIT_COUNT: int = 28
static var _next: Array[int] = [randi_range(0, KIT_COUNT - 1), randi_range(0, KIT_COUNT - 1)]


static func equip(limbs: Node3D, archer: bool) -> void:
	var role: int = int(archer)
	var kit: int = _next[role]
	_next[role] = (kit + 1) % KIT_COUNT
	var style: int = kit % Harness.size()
	var damage: int = floori(float(kit) / Harness.size())
	if limbs.get_parent().get("drags_sword"):
		style = Harness.PLATE if kit % 2 == 0 else Harness.GUARD
	limbs.set_meta("harness", style)
	limbs.set_meta("damage_pattern", damage)
	var torso: Node3D = limbs.get_node("Torso/Pose/Model")
	var head: Node3D = limbs.get_node("Head/Pose/Model")
	var heavy: bool = style == Harness.PLATE or style == Harness.GUARD
	var stature: float = 0.035 if heavy else (-0.036 if style == Harness.PRISONER else 0.0)
	limbs.get_node("Head").position.y += stature
	limbs.get_node("Torso").position.y += stature * 0.45
	torso.scale.x = 1.055 if heavy else 0.97
	torso.get_node("ribcage/Cuirass").visible = style == Harness.PLATE
	torso.get_node("ribcage/Brigandine").visible = style == Harness.BRIGANDINE
	torso.get_node("ribcage/Shroud").visible = style == Harness.RELIC
	torso.get_node("ribcage/BackRag").visible = style == Harness.RELIC
	torso.get_node("ribcage/Lappet").visible = damage != 2 and style < Harness.CRUSADER
	if damage == 2 and not archer and style != Harness.PRISONER:
		torso.add_child(SHAFT.instantiate())
	if damage == 1 or style == Harness.PRISONER:
		head.add_child(CHIP.instantiate())
	if style >= Harness.CRUSADER:
		torso.add_child(CUIRASSES[style - Harness.CRUSADER].instantiate())
	if not archer and style != Harness.PRISONER and damage != 3:
		torso.add_child(SHEATH.instantiate())
	match style:
		Harness.PLATE:
			var helm: Node3D = HELM.instantiate()
			head.add_child(helm)
			helm.get_node("grave_helm/Visor").visible = not archer and damage % 2 == 0
		Harness.BRIGANDINE:
			head.add_child((HOOD if archer else KETTLE).instantiate())
			torso.add_child((GREEN_SASH if archer else RED_SASH).instantiate())
		Harness.RELIC:
			if damage >= 2:
				head.add_child(HOOD.instantiate())
		Harness.CRUSADER:
			head.add_child((COIF if archer or damage == 3 else BARREL).instantiate())
		Harness.GUARD:
			head.add_child(DIADEM.instantiate())
		Harness.HUNTER:
			head.add_child((COIF if damage == 2 else HOOD).instantiate())
		Harness.PRISONER:
			if damage % 2 == 0:
				head.add_child(MASK.instantiate())

	for side: int in 2:
		var suffix: String = "Left" if side == 0 else "Right"
		var anchor: Node3D = limbs.get_node("Arm" + suffix)
		anchor.position.y += stature * 0.6
		anchor.position.x *= torso.scale.x
		var arm: Node3D = anchor.get_node("Pose/Model")
		var leg: Node3D = limbs.get_node("../Leg" + suffix + "/leg")
		var intact: bool = side == damage % 2
		var prisoner: bool = style == Harness.PRISONER
		if prisoner:
			if intact or damage < 2:
				arm.get_node("arm/Elbow").add_child(SHACKLE.instantiate())
		elif intact or (heavy and damage < 2 and not archer):
			arm.add_child(SHOULDERS[style % 3].instantiate())
		arm.get_node("arm/Sleeve").visible = not prisoner and (heavy or intact)
		arm.get_node("arm/Elbow/Vambrace").visible = not prisoner and (not intact or damage < 2)
		arm.get_node("arm/Elbow/Gauntlet").visible = heavy and not archer and (intact or damage == 0)
		leg.get_node("Knee/Greave").visible = not prisoner and (intact or (heavy and damage < 2))
		leg.get_node("Knee/Poleyn").visible = not intact or heavy
		leg.get_node("Tasset").visible = heavy or (not intact and damage >= 2)
