extends RefCounted

enum Harness { PLATE, BRIGANDINE, RELIC }

const HELM := preload("res://assets/models/enemies/skeleton/grave_helm.glb")
const KETTLE := preload("res://assets/models/enemies/skeleton/watch_helm.glb")
const HOOD := preload("res://assets/models/enemies/skeleton/archer_cowl.glb")
const RED_SASH := preload("res://assets/models/enemies/skeleton/vermilion_sash.glb")
const GREEN_SASH := preload("res://assets/models/enemies/skeleton/verdigris_sash.glb")
const SHOULDERS: Array[PackedScene] = [
	preload("res://assets/models/enemies/skeleton/swordsman_pauldron.glb"),
	preload("res://assets/models/enemies/skeleton/cleft_pauldron.glb"),
	preload("res://assets/models/enemies/skeleton/shorn_pauldron.glb"),
]

# Rotate through three harnesses before revisiting one with different losses.
static var _next: Array[int] = [randi_range(0, 11), randi_range(0, 11)]


static func equip(limbs: Node3D, archer: bool) -> void:
	var role: int = int(archer)
	var kit: int = _next[role]
	_next[role] = (kit + 1) % 12
	var style: int = kit % 3
	var damage: int = floori(kit / 3.0)
	var torso: Node3D = limbs.get_node("Torso/Pose/Model")
	var head: Node3D = limbs.get_node("Head/Pose/Model")
	torso.get_node("ribcage/Cuirass").visible = style == Harness.PLATE
	torso.get_node("ribcage/Brigandine").visible = style == Harness.BRIGANDINE
	torso.get_node("ribcage/Shroud").visible = style == Harness.RELIC
	torso.get_node("ribcage/Lappet").visible = damage != 2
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

	for side: int in 2:
		var suffix: String = "Left" if side == 0 else "Right"
		var arm: Node3D = limbs.get_node("Arm" + suffix + "/Pose/Model")
		var leg: Node3D = limbs.get_node("../Leg" + suffix + "/leg")
		var intact: bool = side == damage % 2
		if intact or (style == Harness.PLATE and damage < 2 and not archer):
			arm.add_child(SHOULDERS[style].instantiate())
		arm.get_node("arm/Sleeve").visible = style == Harness.PLATE or intact
		arm.get_node("arm/Elbow/Vambrace").visible = not intact or damage < 2
		arm.get_node("arm/Elbow/Gauntlet").visible = style == Harness.PLATE and not archer
		leg.get_node("Knee/Greave").visible = intact or (style == Harness.PLATE and damage < 2)
		leg.get_node("Knee/Poleyn").visible = not intact or style == Harness.PLATE
		leg.get_node("Tasset").visible = style == Harness.PLATE or (not intact and damage >= 2)
