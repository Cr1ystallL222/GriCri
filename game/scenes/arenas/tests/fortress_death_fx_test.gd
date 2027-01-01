extends SceneTree

func _initialize() -> void:
	exercise.call_deferred()

func exercise() -> void:
	var damage_type: GDScript = load("res://scripts/resources/damage_data.gd")
	# Exercise the real transition without clearing the developer’s save.
	var events := root.get_node("EventBus")
	var manager := root.get_node("GameManager")
	events.player_died.disconnect(Callable(manager, "_on_player_died"))
	change_scene_to_file("res://scenes/arenas/arena_crypt_route.tscn")
	await scene_changed
	var player: CharacterBody3D = current_scene._player
	var hit: Resource = damage_type.new()
	hit.amount = 86.0
	player._on_hurtbox_hit_received(hit, &"torso")
	var flash: float = player.psx_rect.material.get_shader_parameter("flash_intensity")
	var low_hp: float = player.psx_rect.material.get_shader_parameter("low_hp_intensity")
	player.set_rage_visual(0.7)
	hit.amount = 500.0
	player._on_hurtbox_hit_received(hit, &"torso")
	var dead_flash: float = player.psx_rect.material.get_shader_parameter("flash_intensity")
	await scene_changed
	var hub: Node = current_scene
	var material: ShaderMaterial = hub._player.psx_rect.material
	var hub_flash: float = material.get_shader_parameter("flash_intensity")
	var hub_low: float = material.get_shader_parameter("low_hp_intensity")
	var hub_rage: float = material.get_shader_parameter("rage_intensity")
	print("death FX: flash alive=", flash, " low alive=", low_hp, " dead=", dead_flash, " hub flash=", hub_flash, " hub low=", hub_low)
	current_scene.queue_free()
	await create_timer(0.75, true, false, true).timeout
	quit(0 if flash > 0.1 and low_hp > 0.1 and dead_flash == 0.0 and hub_flash == 0.0 and hub_low == 0.0 and hub_rage == 0.0 else 1)
