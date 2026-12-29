# Архитектура и зоны ответственности — v1

> **Статус:** Утверждено. Каркас `game/` и общие контракты созданы. Оба ИИ-агента (Antigravity и Codex) обязаны соблюдать границы модулей и контракты из этого файла.

## 1. Технологический стек

- **Движок:** Godot **4.8-stable** (Standard, `win64`, без `.NET/mono`) — единая зафиксированная версия для обоих разработчиков.
- **Язык:** GDScript (строгая типизация: всегда указывать типы переменных, аргументов и возвращаемых значений).
- **Рендер:** Forward+ или Compatibility (уточнить на старте; PSX-постпроцесс работает на обоих через `SubViewport` + `CanvasItem` шейдер).
- **3D / Ассеты:** `.glb` / `.gltf` (Blender + CC0 паки KayKit / Kenney / Quaternius).

## 2. Структура проекта (план)

```text
/
├── AGENTS.md                  # Правила для Antigravity и Codex
├── README.md                  # Обзор и Git-инструкция
├── docs/                      # Документация (GDD, архитектура, задачи)
└── game/                      # Корень проекта Godot (project.godot)
    ├── assets/                # 3D-модели (.glb), текстуры, звуки, шрифты
    ├── shaders/               # PSX-постпроцесс, туман, брызги, хит-флеш
    ├── autoload/              # Глобальные синглтоны (EventBus, GameManager, SaveManager)
    ├── data/                  # Data-driven ресурсы (.tres): weapons/, enemies/, upgrades/, curses/, waves/
    ├── scenes/
    │   ├── core/              # Общие компоненты (HitboxComponent, HurtboxComponent, HealthComponent)
    │   ├── player/            # Контроллер игрока, камера, руки, система оружия и парирования
    │   ├── enemies/           # Базовый враг, конкретные враги, босс, отлетающие конечности (gibs)
    │   ├── arenas/            # Арена 1, Арена 2, спавнер волн, Кровавый алтарь
    │   └── ui/                # HUD, выбор апгрейдов/проклятий, меню паузы, хаб мета-прогрессии
    └── scripts/
        └── resources/         # Классы Resource: WeaponData, EnemyData, UpgradeData, CurseData, WaveData
```

## 3. Разделение зон ответственности

Разделение по вертикальным системам, чтобы минимизировать конфликты в `.tscn` и `.gd` файлах:

| Зона / папки | Ответственный | Что входит |
| --- | --- | --- |
| `scenes/player/`, `data/weapons/`, `shaders/` | **Dev 1 + Antigravity** | Движение игрока (1st person, dash, стамина), ближний бой (лёгкие/тяжёлые удары), парирование и казни, система оружия (3–4 вида), расчленёнка/gibs и боевой импакт (хитстоп, тряска камеры), PSX-шейдер и камера |
| `scenes/enemies/`, `scenes/arenas/`, `scenes/ui/`, `data/enemies/`, `data/upgrades/`, `data/curses/`, `data/waves/` | **Dev 2 + Codex** | Враги (4–5 типов + ИИ-навигация + босс), 2 арены-крипты и освещение, спавнер волн, Кровавый алтарь (апгрейды и проклятия), HUD/меню, мета-прогрессия и сохранения |
| `autoload/`, `scenes/core/`, `scripts/resources/`, `docs/` | **Общая зона (по согласованию)** | Контракты между системами (`EventBus`, `DamageData`, `Hitbox`/`Hurtbox`, базовые `Resource`-классы). Меняются только осознанно и с уведомлением второго разработчика |

## 4. Общие контракты и интерфейсы

Чтобы боёвка (Dev 1) и враги/арены/UI (Dev 2) стыковались без переписывания чужого кода, фиксируем минимальный набор общих контрактов:

### 4.1. `DamageData` (`scripts/resources/damage_data.gd`)
Передаётся при каждом попадании из `HitboxComponent` в `HurtboxComponent`:
- `amount: float` — базовый урон
- `knockback_force: float` — сила отбрасывания
- `hit_point: Vector3` — точка попадания в мировых координатах (для спавна частиц и расчленёнки)
- `hit_normal: Vector3` — нормаль удара
- `is_heavy: bool` — тяжёлый ли удар (влияет на пробитие блока и расчленёнку)
- `is_execution: bool` — казнь после парирования
- `can_dismember: bool` — может ли отрубить конечность
- `source: Node` — кто нанёс удар (игрок или враг)

### 4.2. Боевые компоненты (`scenes/core/`)
- `HitboxComponent` (`Area3D`) — активная зона удара (включается на кадрах анимации атаки).
- `HurtboxComponent` (`Area3D`) — зона получения урона (может иметь `limb_zone: StringName`, например `&"head"`, `&"arm_l"`, `&"arm_r"`, `&"torso"` для расчленёнки).
- Враг предоставляет метод реакции на парирование (например, `on_parried(stun_duration: float)`), который переводит врага в состояние оглушения (`STUNNED`), открытое для казни.

- Враги из группы `skeleton_bone_effects` создают собственные костяные осколки и обломки. Боёвка игрока пропускает стандартные брызги и дополнительный эффект казни для этой группы. `enemy_killed` по-прежнему начисляет души сразу, а крипта открывает алтарь после завершения последнего падения.

- `SkeletonCombatAudio` воспроизводит позиционные звуки по локальной постановке ног и фазам атаки. Звук рассыпания создаётся в точке падения и может завершиться во время паузы на выборе награды.

- Крипта расходует запись `WaveData` только после выбора свободной точки впереди игрока с прямой видимостью. Фаза `EMERGING` оставляет скелета без боевых и физических коллизий до конца выползания и проверки места для тела.

- Начало `EMERGING` оставляет временные трещины и звук камня в точке спавна. Звук скелета привязан к фазе подтягивания и звучит один раз, даже если подъём ждёт освобождения точки.

### 4.3. `EventBus` (`autoload/event_bus.gd`)
Глобальные сигналы для слабой связанности между боёвкой, ареной, аудио и UI:
- `player_health_changed(current: float, max_hp: float)`
- `player_stamina_changed(current: float, max_stamina: float)`
- `player_died()`
- `weapon_changed(weapon_data: Resource)`
- `enemy_parried(enemy: Node, hit_point: Vector3)`
- `enemy_dismembered(enemy: Node, limb_zone: StringName, hit_point: Vector3)`
- `enemy_killed(enemy: Node, is_execution: bool, souls_reward: int)`
- `wave_started(wave_index: int, total_enemies: int)`
- `wave_cleared(wave_index: int)`
- `altar_opened()` / `upgrade_selected(upgrade_data: Resource)` / `curse_applied(curse_data: Resource)`
- `souls_changed(total_souls: int)`

### 4.4. Data-driven ресурсы (`scripts/resources/`)
- `WeaponData` — имя, модель, урон (light/heavy), скорость, дальность, затраты стамины, окно парирования, шанс расчленёнки.
- `EnemyData` — имя, HP, скорость, урон, окно атаки (когда можно парировать), награда в душах.
- `UpgradeData` / `CurseData` — id, название, описание, модификаторы статов (словарь). Поддерживаемые ключи игрока (слушаются в `PlayerController` и `CombatController`): `player_damage_multiplier`, `player_attack_speed_multiplier`, `player_parry_window_multiplier`, `player_dismember_chance_bonus`, `player_max_hp_multiplier`, `player_max_hp_bonus`, `player_stamina_multiplier`, `player_stamina_regen_multiplier`, `player_move_speed_multiplier`.
- `SaveData` — сохранённые души, купленные мета-улучшения, разблокированное оружие (JSON в `user://save.json`).

### 4.5. Слои коллизий 3D (`project.godot`)
Единая таблица слоёв для обоих разработчиков:

| Слой | Бит | Имя | Назначение |
| --- | --- | --- | --- |
| 1 | `1` | `World` | Пол, стены, колонны, геометрия арен |
| 2 | `2` | `Player` | Тело игрока (`CharacterBody3D`) |
| 3 | `4` | `Enemy` | Тело врага (`CharacterBody3D`) |
| 4 | `8` | `PlayerHitbox` | Активный хитбокс оружия игрока (`Area3D`) |
| 5 | `16` | `PlayerHurtbox` | Хартбокс игрока (`Area3D`) |
| 6 | `32` | `EnemyHitbox` | Активный хитбокс атаки врага (`Area3D`) |
| 7 | `64` | `EnemyHurtbox` | Хартбоксы тела и конечностей врага (`Area3D`) |
| 8 | `128` | `Gibs` | Отлетающие конечности/кости (`RigidBody3D`, сталкиваются только с `World`) |
| 9 | `256` | `Interactable` | Кровавые алтари, подбираемые предметы, двери |

### 4.6. Input Actions (`project.godot`)
`move_forward` (W), `move_back` (S), `move_left` (A), `move_right` (D), `jump` (Space), `dash` (Shift), `attack_primary` (LMB), `block_parry` (RMB), `interact` (E), `weapon_1`..`weapon_4` (1–4), `pause` (Esc).

### Риг нежити (Dev 2)

`UndeadRig` — Skeleton3D из 23 костей. Входные позы конечностей задаёт `SkeletonAttackPose`, изгиб ноги рассчитывает `skeleton_leg.gd`. Риг управляет дополнительной артикуляцией челюсти, пальцев и таза. Жёсткие сегменты остаются в поддеревьях Pose/Model, чтобы при отделении конечности они переходили к RigidBody3D. В `assets/models/enemies/skeleton/source/UndeadRig.blend` хранится редактируемая базовая сборка мечника. Для игры используются модульные GLB. Для запуска проекта Blender не нужен.

Зоны `leg_l` и `leg_r` используют существующий HurtboxComponent. Попадание временно замедляет врага. После отсечения ноги скелет роняет оружие, ползёт к игроку, опирается на уцелевшую руку и волочит ногу. Перед попаданием корпус отводится назад и скелет делает короткий выпад с обычными коллизиями. Удар проходит у пола. Мечник с целой правой рукой сохраняет меч. Без меча или при потере любой руки у лучника скелет бьёт оставшейся рукой. Если рук не осталось, скелет кусается в упор. Удар рукой наносит 65% обычного урона, укус — 48%. Обе атаки используют окно парирования и обычный HitboxComponent. Потеря головы или корпуса завершает жизнь через HealthComponent. Визуальный отклик и эти правила реализованы в BaseEnemy, общие контракты и код игрока сохранены.

### Дальность детализации и нагрузочная проверка

EnemyDetail подменяет 53 меша из общей библиотеки `distant.glb` при удалении камеры за 10 м. Ближние версии возвращаются на 8,5 м, чтобы при движении около порога модель не переключалась каждый кадр. Дальние позы обновляются реже, тайминг атак и физика не зависят от переключения. Ограничение для физических фрагментов в сцене составляет 96 тел.

Из корня репозитория выполняются следующие проверки в Godot 4.8.

- `godot --headless --path game --script res://scenes/enemies/tests/crypt_endurance.gd -- 3` проверяет три группы по 10, 20 и 30 врагов с парированием, травмами, смертью и очисткой. Число после разделителя задаёт количество циклов. Каждый цикл занимает примерно 19 секунд.
- `godot --path game --resolution 1280x720 --audio-driver Dummy --disable-vsync --script res://scenes/enemies/tests/crypt_benchmark.gd` выводит замеры времени кадра для групп в движении. Добавление `-- stationary` оставляет противников на фиксированных местах для сравнения детализации.
