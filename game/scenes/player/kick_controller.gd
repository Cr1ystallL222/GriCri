class_name KickController
extends Node3D

## Пинок латным сапогом (клавиша F):
## анимированная моделька ноги/сабатона, толчок врагов с оглушением (stagger) и физическим отбрасыванием.

const ENEMY_HURTBOX_MASK: int = 64
const ENEMY_BODY_MASK: int = 4

@export var kick_stamina_cost: float = 14.0
@export var kick_cooldown: float = 0.65
@export var kick_duration: float = 0.34
@export var kick_range: float = 2.35
@export var kick_damage: float = 10.0
@export var kick_stun_duration: float = 1.15
@export var push_speed: float = 13.5
@export var push_duration: float = 0.24

@onready var boot_pivot: Node3D = $BootPivot

var player: PlayerController
var gib_spawner: GibSpawner
var combat_audio: CombatAudio

var _kick_timer: float = 0.0
var _cooldown_timer: float = 0.0
var _hit_checked: bool = false
var _key_was_down: bool = false

# Активные отталкивания врагов (чтобы CharacterBody3D плавно отлетал назад с учётом стен!)
var _active_pushes: Array[Dictionary] = []


func _ready() -> void:
	if boot_pivot != null:
		boot_pivot.visible = false


func setup(owner_player: PlayerController, spawner: GibSpawner, audio: CombatAudio) -> void:
	player = owner_player
	gib_spawner = spawner
	combat_audio = audio


func is_kicking() -> bool:
	return _kick_timer > 0.0


func get_kick_progress() -> float:
	if _kick_timer <= 0.0:
		return 0.0
	return clampf(1.0 - (_kick_timer / maxf(0.01, kick_duration)), 0.0, 1.0)


func _process(delta: float) -> void:
	if player == null:
		return

	if _cooldown_timer > 0.0:
		_cooldown_timer = maxf(0.0, _cooldown_timer - delta)

	var key_down: bool = Input.is_action_pressed(&"kick") if InputMap.has_action(&"kick") else Input.is_physical_key_pressed(KEY_F)
	var just_pressed: bool = key_down and not _key_was_down
	_key_was_down = key_down

	if just_pressed and _kick_timer <= 0.0 and _cooldown_timer <= 0.0:
		_start_kick()

	if _kick_timer > 0.0:
		_kick_timer = maxf(0.0, _kick_timer - delta)
		var progress: float = 1.0 - (_kick_timer / maxf(0.01, kick_duration))
		if not _hit_checked and progress >= 0.26:
			_hit_checked = true
			_perform_kick_hit()
		_update_boot_pose(progress)
		if _kick_timer <= 0.0 and boot_pivot != null:
			boot_pivot.visible = false


func _physics_process(delta: float) -> void:
	for i: int in range(_active_pushes.size() - 1, -1, -1):
		var entry: Dictionary = _active_pushes[i]
		var body: CharacterBody3D = entry["body"] as CharacterBody3D
		var rem: float = float(entry["time"]) - delta
		if not is_instance_valid(body) or rem <= 0.0:
			_active_pushes.remove_at(i)
			continue
		entry["time"] = rem
		var decay: float = clampf(rem / push_duration, 0.0, 1.0)
		var dir: Vector3 = entry["dir"] as Vector3
		# move_and_collide учитывает стены/колонны, чтобы враги не проваливались сквозь крипту
		body.move_and_collide(dir * (push_speed * decay * delta))


func _start_kick() -> void:
	if not player.consume_stamina(kick_stamina_cost):
		return
	_kick_timer = kick_duration
	_cooldown_timer = kick_cooldown
	_hit_checked = false
	# Визуал пинка теперь выполняется самой реальной правой ногой полноценной модели рыцаря (PlayerBodyAnimator)!
	if boot_pivot != null:
		boot_pivot.visible = false
	if combat_audio != null:
		combat_audio.play(&"kick_whoosh", -3.0, 0.08)
	player.add_camera_shake(0.14)


func _perform_kick_hit() -> void:
	# Пинок всегда идёт строго горизонтально от корпуса игрока (на уровне пояса/груди врага),
	# независимо от того, смотрит ли камера в потолок или в пол!
	var flat_fwd: Vector3 = -player.global_basis.z
	flat_fwd.y = 0.0
	flat_fwd = flat_fwd.normalized()
	var origin: Vector3 = player.global_position + Vector3(0.0, 0.95, 0.0)

	var shape: SphereShape3D = SphereShape3D.new()
	shape.radius = 0.72
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, origin + flat_fwd * (kick_range * 0.56))
	query.collision_mask = ENEMY_HURTBOX_MASK | ENEMY_BODY_MASK
	query.collide_with_areas = true
	query.collide_with_bodies = true

	var hits: Array[Dictionary] = get_world_3d().direct_space_state.intersect_shape(query, 12)
	var kicked_actors: Dictionary = {}
	var landed_any: bool = false

	for hit: Dictionary in hits:
		var col: Object = hit["collider"]
		var enemy: Node = null
		var hurtbox: HurtboxComponent = null
		if col is HurtboxComponent:
			hurtbox = col as HurtboxComponent
			enemy = hurtbox.owner_actor
		elif col is CharacterBody3D and col != player:
			enemy = col as Node

		if enemy == null or enemy == player:
			continue
		var eid: int = enemy.get_instance_id()
		if kicked_actors.has(eid):
			continue
		kicked_actors[eid] = true
		landed_any = true

		# 1. Вызываем штатный stagger / падение на колени у врагов Dev 2
		if enemy.has_method("on_parried"):
			enemy.call("on_parried", kick_stun_duration)

		# 2. Тяжёлый импульс отшатывания (верхняя часть тела резко откидывается назад)
		var impact_point: Vector3 = (enemy as Node3D).global_position + Vector3(0.0, 1.05, 0.0) if enemy is Node3D else origin + flat_fwd * 1.4
		if hurtbox != null:
			var dmg: DamageData = DamageData.new()
			dmg.amount = kick_damage
			dmg.knockback_force = 18.0
			dmg.hit_point = impact_point
			dmg.hit_normal = -flat_fwd
			dmg.is_heavy = true
			dmg.can_dismember = false
			dmg.source = player
			hurtbox.receive_hit(dmg)

		# 3. Физическое отбрасывание тела врага назад по полу
		if enemy is CharacterBody3D:
			_active_pushes.append({
				"body": enemy as CharacterBody3D,
				"dir": flat_fwd,
				"time": push_duration,
			})

		if gib_spawner != null:
			gib_spawner.spawn_hit_sparks(impact_point, -flat_fwd, Color(0.82, 0.78, 0.7), 12)

	if landed_any:
		player.trigger_hitstop(0.055)
		player.add_camera_shake(0.34)
		if combat_audio != null:
			combat_audio.play(&"kick_impact", -1.5, 0.07)


func _update_boot_pose(p: float) -> void:
	if boot_pivot == null:
		return
	# KickController привязан к корпусу Player на высоте таза (Y = 0.92), камера на Y = 1.58.
	# Нога всегда бьёт горизонтально вперёд (-Z) на уровне пояса/груди врага, не задираясь в потолок!
	var pos: Vector3
	var rot: Vector3
	if p < 0.18:
		var t: float = p / 0.18
		pos = Vector3(0.14, lerpf(-0.42, -0.18, t), lerpf(-0.08, -0.16, t))
		rot = Vector3(lerpf(-0.45, -0.18, t), 0.05, -0.04)
	elif p < 0.56:
		var raw: float = (p - 0.18) / 0.38
		var snap: float = 1.0 - pow(2.0, -9.0 * raw)
		pos = Vector3(lerpf(0.14, 0.04, snap), lerpf(-0.18, 0.18, snap), lerpf(-0.16, -0.82, snap))
		rot = Vector3(lerpf(-0.18, 0.14, snap), lerpf(0.05, -0.04, snap), -0.03)
	else:
		var ret: float = (p - 0.56) / 0.44
		var ease_r: float = ret * ret
		pos = Vector3(lerpf(0.04, 0.14, ease_r), lerpf(0.18, -0.48, ease_r), lerpf(-0.82, -0.06, ease_r))
		rot = Vector3(lerpf(0.14, -0.45, ease_r), 0.0, 0.0)

	boot_pivot.position = pos
	boot_pivot.rotation = rot
