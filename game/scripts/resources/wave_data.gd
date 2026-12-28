class_name WaveData
extends Resource

## Data-driven описание одной волны врагов (.tres в data/waves/).

@export var wave_index: int = 1
@export var enemy_entries: Array[EnemyData] = []
@export var enemy_counts: PackedInt32Array = PackedInt32Array()
@export var spawn_interval: float = 1.2
@export var is_boss_wave: bool = false
@export var open_altar_after: bool = true
