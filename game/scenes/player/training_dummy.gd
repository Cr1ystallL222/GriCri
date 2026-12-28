class_name TrainingDummy
extends StaticBody3D

## Тренировочный манекен для проверки боёвки Dev 1 (удары, расчленёнка, парирование, казнь).
## Реализует контракт on_parried(stun_duration) и is_parry_stunned().

@export var attack_interval: float = 3.2
@export var windup_duration: float = 0.65
@export var attack_damage: float = 15.0

@onready var health: HealthComponent = $HealthComponent
@onready var torso_mesh: MeshInstance3D = $TorsoMesh
@onready var head_mesh: MeshInstance3D = $HeadMesh
@onready var arm_l_mesh: MeshInstance3D = $ArmLMesh
@onready var arm_r_mesh: MeshInstance3D = $ArmRMesh
@onready var attack_hitbox: HitboxComponent = $AttackHitbox

var is_stunned: bool = false
var _stun_timer: float = 0.0
var _attack_timer: float = 2.0
var _windup_timer: float = 0.0
var _attack_active_timer: float = 0.0
var _base_mat: StandardMaterial3D
var _windup_mat: StandardMaterial3D
var _stun_mat: StandardMaterial3D


func _ready() -> void:
	_base_mat = StandardMaterial3D.new()
	_base_mat.albedo_color = Color(0.75, 0.72, 0.65, 1.0)
	_base_mat.roughness = 0.85

	_windup_mat = StandardMaterial3D.new()
	_windup_mat.albedo_color = Color(0.95, 0.25, 0.18, 1.0)
	_windup_mat.emission_enabled = true
	_windup_mat.emission = Color(0.9, 0.15, 0.1)

	_stun_mat = StandardMaterial3D.new()
	_stun_mat.albedo_color = Color(1.0, 0.84, 0.3, 1.0)
	_stun_mat.emission_enabled = true
	_stun_mat.emission = Color(0.9, 0.7, 0.1)

	torso_mesh.material_override = _base_mat
	head_mesh.material_override = _base_mat
	arm_l_mesh.material_override = _base_mat
	arm_r_mesh.material_override = _base_mat

	attack_hitbox.owner_actor = self
	var dmg: DamageData = DamageData.new()
	dmg.amount = attack_damage
	dmg.source = self
	attack_hitbox.damage_data = dmg

	for child: Node in get_children():
		if child is HurtboxComponent:
			var hb: HurtboxComponent = child as HurtboxComponent
			hb.owner_actor = self
			hb.health_component = health

	health.died.connect(_on_died)
	EventBus.enemy_dismembered.connect(_on_dismembered)


func _process(delta: float) -> void:
	if is_stunned:
		_stun_timer -= delta
		if _stun_timer <= 0.0:
			is_stunned = false
			_set_body_material(_base_mat)
		return

	if _attack_active_timer > 0.0:
		_attack_active_timer -= delta
		if _attack_active_timer <= 0.0:
			attack_hitbox.set_active(false)
			_set_body_material(_base_mat)
		return

	if _windup_timer > 0.0:
		_windup_timer -= delta
		if _windup_timer <= 0.0:
			attack_hitbox.set_active(true)
			_attack_active_timer = 0.22
		return

	_attack_timer -= delta
	if _attack_timer <= 0.0:
		_attack_timer = attack_interval
		_windup_timer = windup_duration
		_set_body_material(_windup_mat)


func on_parried(stun_duration: float) -> void:
	is_stunned = true
	_stun_timer = stun_duration
	_windup_timer = 0.0
	_attack_active_timer = 0.0
	attack_hitbox.set_active(false)
	_set_body_material(_stun_mat)


func is_parry_stunned() -> bool:
	return is_stunned


func _set_body_material(mat: Material) -> void:
	torso_mesh.material_override = mat
	head_mesh.material_override = mat
	arm_l_mesh.material_override = mat
	arm_r_mesh.material_override = mat


func _on_dismembered(enemy: Node, limb_zone: StringName, _hit_point: Vector3) -> void:
	if enemy != self:
		return
	match limb_zone:
		&"head":
			head_mesh.visible = false
		&"arm_l":
			arm_l_mesh.visible = false
		&"arm_r":
			arm_r_mesh.visible = false


func _on_died(last_damage: DamageData) -> void:
	var is_exec: bool = last_damage != null and last_damage.is_execution
	EventBus.enemy_killed.emit(self, is_exec, 10)
	# Манекен возрождается через 2.5 секунды для бесконечного теста боёвки
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED
	var timer: SceneTreeTimer = get_tree().create_timer(2.5)
	timer.timeout.connect(_respawn)


func _respawn() -> void:
	if not is_instance_valid(self):
		return
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	head_mesh.visible = true
	arm_l_mesh.visible = true
	arm_r_mesh.visible = true
	is_stunned = false
	_set_body_material(_base_mat)
	health.reset_health(120.0)
