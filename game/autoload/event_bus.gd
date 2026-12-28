extends Node

## Глобальная шина событий для слабой связанности модулей Dev 1 и Dev 2.
## Не меняй сигнатуры сигналов без согласования и обновления docs/ARCHITECTURE.md.

# Игрок
signal player_health_changed(current: float, max_hp: float)
signal player_stamina_changed(current: float, max_stamina: float)
signal player_died()
signal weapon_changed(weapon_data: Resource)

# Бой и враги
signal enemy_parried(enemy: Node, hit_point: Vector3)
signal enemy_dismembered(enemy: Node, limb_zone: StringName, hit_point: Vector3)
signal enemy_killed(enemy: Node, is_execution: bool, souls_reward: int)

# Волны и арена
signal wave_started(wave_index: int, total_enemies: int)
signal wave_cleared(wave_index: int)

# Кровавый алтарь, апгрейды и проклятия
signal altar_opened()
signal upgrade_selected(upgrade_data: Resource)
signal curse_applied(curse_data: Resource)

# Мета-прогрессия
signal souls_changed(total_souls: int)
