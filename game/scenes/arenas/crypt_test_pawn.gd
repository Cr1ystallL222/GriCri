extends CharacterBody3D
## Temporary pawn for running this arena while the Dev 1 player is in development.

const SPEED: float = 6.0
const MAX_STAMINA: float = 100.0
const ATTACK_COST: float = 15.0
const ATTACK_WINDOW: float = 0.18
const ENEMY_BODY_MASK: int = 4

var _stamina: float = MAX_STAMINA
var _attack_remaining: float = 0.0
var _recover_remaining: float = 0.0
var _look_pitch: float = 0.0

@onready var _health: HealthComponent = $Health
@onready var _camera: Camera3D = $Camera3D
@onready var _hitbox: HitboxComponent = $AttackHitbox
@onready var _hurtbox: HurtboxComponent = $Hurtbox


func _ready() -> void:
	_hurtbox.owner_actor = self
	_hurtbox.health_component = _health
	_hitbox.owner_actor = self
	_health.health_changed.connect(_emit_health)
	_health.died.connect(_on_died)
	_emit_health(_health.current_hp, _health.max_hp)
	EventBus.player_stamina_changed.emit(_stamina, MAX_STAMINA)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if event.is_action_pressed(&"attack_primary") and not _health.is_dead:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"pause"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		rotation.y -= motion.relative.x * 0.0025
		_look_pitch = clampf(_look_pitch - motion.relative.y * 0.0025, -1.35, 1.35)
		_camera.rotation.x = _look_pitch


func _physics_process(delta: float) -> void:
	var movement: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var wish: Vector3 = basis * Vector3(movement.x, 0.0, movement.y)
	velocity.x = wish.x * SPEED
	velocity.z = wish.z * SPEED
	if not is_on_floor():
		velocity += get_gravity() * delta
	move_and_slide()

	if _attack_remaining > 0.0:
		_attack_remaining = maxf(0.0, _attack_remaining - delta)
		if _attack_remaining == 0.0:
			_hitbox.set_active(false)
	_recover_remaining = maxf(0.0, _recover_remaining - delta)
	if _recover_remaining == 0.0 and _stamina < MAX_STAMINA:
		_stamina = minf(MAX_STAMINA, _stamina + 30.0 * delta)
		EventBus.player_stamina_changed.emit(_stamina, MAX_STAMINA)

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if Input.is_action_just_pressed(&"block_parry"):
		_try_parry()
	if Input.is_action_just_pressed(&"attack_primary") and _stamina >= ATTACK_COST and _recover_remaining == 0.0:
		_stamina -= ATTACK_COST
		_attack_remaining = ATTACK_WINDOW
		_recover_remaining = 0.34
		EventBus.player_stamina_changed.emit(_stamina, MAX_STAMINA)
		_hitbox.set_active(true)


func _try_parry() -> void:
	var start: Vector3 = _camera.global_position
	var end: Vector3 = start - _camera.global_basis.z * 2.8
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(start, end, ENEMY_BODY_MASK | 1)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	var enemy: BaseEnemy = hit.get("collider") as BaseEnemy
	if enemy == null or not enemy.is_parryable():
		return
	enemy.on_parried(1.3)
	var point: Vector3 = hit["position"]
	EventBus.enemy_parried.emit(enemy, point)


func _emit_health(current: float, maximum: float) -> void:
	EventBus.player_health_changed.emit(current, maximum)


func _on_died(_damage: DamageData) -> void:
	_hitbox.set_deferred(&"monitoring", false)
	set_physics_process(false)
	set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	EventBus.player_died.emit()
