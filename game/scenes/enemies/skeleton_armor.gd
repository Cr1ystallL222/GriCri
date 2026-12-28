extends RefCounted

const HELM := preload("res://assets/models/enemies/skeleton/grave_helm.glb")
const RED_SASH := preload("res://assets/models/enemies/skeleton/vermilion_sash.glb")
const GREEN_SASH := preload("res://assets/models/enemies/skeleton/verdigris_sash.glb")
const PLATES: Array[PackedScene] = [
	preload("res://assets/models/enemies/skeleton/swordsman_pauldron.glb"),
	preload("res://assets/models/enemies/skeleton/cleft_pauldron.glb"),
	preload("res://assets/models/enemies/skeleton/shorn_pauldron.glb"),
]

# Each role cycles independently. Adjacent spawns differ even in mixed waves.
static var _next: Array[int] = [randi_range(0, 11), randi_range(0, 11)]


static func equip(limbs: Node3D, archer: bool) -> void:
	var role: int = int(archer)
	var kit: int = _next[role]
	_next[role] = (kit + 5) % 12
	var torso: Node3D = limbs.get_node("Torso/Pose/Model")
	torso.add_child((GREEN_SASH if archer else RED_SASH).instantiate())
	if not archer:
		var helm: Node3D = HELM.instantiate()
		limbs.get_node("Head/Pose/Model").add_child(helm)
		helm.get_node("grave_helm/Crest").visible = kit % 3 != 1

	for side: int in 2:
		var suffix: String = "Left" if side == 0 else "Right"
		var arm: Node3D = limbs.get_node("Arm" + suffix + "/Pose/Model")
		var leg: Node3D = limbs.get_node("../Leg" + suffix + "/leg")
		var primary: bool = side == kit % 2
		if primary:
			arm.add_child(PLATES[1 + int(kit / 2.0) % 2].instantiate())
		elif not archer and kit % 3 != 0:
			arm.add_child(PLATES[0].instantiate())
		arm.get_node("arm/Elbow/Vambrace").visible = primary or kit % 3 != 1
		leg.get_node("Knee/Greave").visible = not primary or kit % 3 == 2
		leg.get_node("Tasset").visible = primary or not archer
		torso.get_node("ribcage/Gorget" + suffix).visible = not primary or kit % 3 == 0
