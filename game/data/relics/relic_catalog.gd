extends RefCounted

enum Trigger { PARRY, EXECUTION, KILL, HURT, CRISIS, DASH, DASH_STRIKE, JUMP_SLAM, SIGNATURE, DISMEMBER }
enum Effect { HEAL, STAMINA, PULSE, SHARD, SLOW, STUN, HASTE, RAGE, COOLDOWN, TRAP }

const LEGACY: Array[String] = ["ashen_heart", "hollow_tooth", "pilgrim_spark"]

# The rows are in trigger order. Each column has a different mechanical effect.
const NAMES := [
	["Ладонь заступника", "Медаль дуэлянта", "Треснувший гонг", "Стекло ответа", "Оловянный мороз", "Гвоздь тишины", "Шпора фехтовальщика", "Око секунданта", "Заводной эфес", "Засов с пружиной"],
	["Чаша последнего вздоха", "Печать погребальщика", "Пепельная урна", "Сломанный зубец", "Холод савана", "Палаш клятвопреступника", "Ступня висельника", "Чёрная плаха", "Песок отпущения", "Зола под плахой"],
	["Чётки могильщика", "Сумка костника", "Тлеющий позвонок", "Сребро покойника", "Бирка усопшего", "Немой колоколец", "Ремень мародёра", "Осколок бойни", "Мера могильщика", "Спящий уголь"],
	["Шёлковый шов", "Бурдюк упорства", "Хрустальная грудная кость", "Шип отпора", "Медный иней", "Глухой шлем", "Пряжка беглеца", "Красная соль", "Сломанная стрелка", "Кусачая пружина"],
	["Последний фитиль", "Горсть сухого хлеба", "Звезда отчаяния", "Игла хватки", "Лёд под рёбрами", "Глас пустоты", "Пятка беглеца", "Голодное сердце", "Остановка песка", "Последняя искра"],
	["Кожаная ветвь", "Перо переправы", "Искра в сапоге", "Кремень скитальца", "Мёрзлая подкова", "Костяная шпора", "Дорожный узел", "Бешеный маховик", "Полчаса в ладони", "Мина на следу"],
	["Лезвие живокости", "Волчья связка", "Медный гром", "Зуб броска", "Белая ость", "Таранный перстень", "Шкура вихря", "Клык бегущего", "Мера наскока", "Катушка удара"],
	["Горсть дождя", "Чугунный лёгочник", "Пятка наковальни", "Щепа раскола", "Камень зимы", "Колокол под ногами", "Облегчённые поножи", "Тяжесть жернова", "Пружина падения", "Шов землетрясения"],
	["Багряный герб", "Фляга мастера", "Знак раскалённой стали", "Хрустальный резец", "Ртуть в оправе", "Костыль великана", "Лента оружейника", "Сердце горнила", "Секрет хрономанта", "Заводная руна"],
	["Кровяная нить", "Жила костоправа", "Взрывной сустав", "Летящая фаланга", "Иней обломка", "Щелчок сухожилия", "Тетива из жилы", "Костяной голод", "Шарнир часовщика", "Шип в обломках"],
]
const TRIGGER_KEYS := ["parry", "execution", "kill", "hurt", "crisis", "dash", "dash_strike", "jump_slam", "signature", "dismember"]
const TRIGGER_TEXT := [
	"При идеальном парировании", "При казни", "При убийстве обычным ударом или приёмом",
	"После пережитого попадания", "При падении здоровья ниже 30% от удара",
	"При начале рывка рядом с врагом", "При точной атаке из рывка",
	"При точной атаке в падении", "При фирменном приёме оружия", "При отсечении конечности",
]
const EFFECT_KEYS := ["mend", "breath", "wave", "shard", "frost", "bell", "stride", "fury", "clock", "snare"]
const EFFECT_COLORS := ["#e18a78", "#83c093", "#f2a069", "#a9c5ed", "#88d6db", "#c5aeee", "#ddd188", "#d3777f", "#d2ab67", "#b4c37f"]
const POWER := [
	[7, 17, 18, 19, 3.2, 0.85, 2.8, 24, 1.4, 25],
	[16, 29, 28, 29, 4.5, 1.30, 4.2, 42, 2.9, 37],
	[8, 16, 16, 23, 3.3, 0.90, 3.1, 21, 1.9, 27],
	[8, 18, 21, 20, 3.5, 1.05, 3.2, 25, 1.8, 25],
	[27, 38, 35, 40, 5.5, 1.55, 5.0, 52, 4.0, 43],
	[5, 12, 12, 15, 2.5, 0.68, 2.3, 15, 1.0, 19],
	[13, 23, 23, 26, 4.0, 1.16, 3.6, 32, 2.2, 31],
	[14, 25, 31, 24, 4.2, 1.24, 3.8, 36, 2.4, 36],
	[12, 26, 26, 33, 4.5, 1.22, 4.0, 38, 2.7, 34],
	[10, 21, 22, 25, 3.8, 1.10, 3.5, 30, 2.0, 32],
]
const RECHARGE := [6.0, 6.0, 6.0, 8.0, 35.0, 8.0, 5.0, 5.0, 6.0, 7.0]
const LEGACY_ROWS := {
	"ashen_heart": {"title": "Угольное сердце", "price": 155, "trigger": Trigger.EXECUTION, "effect": Effect.PULSE, "power": 20.0, "cooldown": 0.0, "description": "Казнь лечит на 12 ОЗ и выпускает волну углей. +10 к макс. ОЗ."},
	"hollow_tooth": {"title": "Зубец возмездия", "price": 145, "trigger": Trigger.PARRY, "effect": Effect.SHARD, "power": 20.0, "cooldown": 0.0, "description": "Парирование отражает осколок в другого врага. +10 к макс. выносливости."},
	"pilgrim_spark": {"title": "Искра пилигрима", "price": 170, "trigger": Trigger.DASH_STRIKE, "effect": Effect.PULSE, "power": 16.0, "cooldown": 0.0, "description": "Точная атака из рывка выпускает ударную волну. +8 к макс. выносливости."},
}

static var entries: Dictionary[String, Dictionary] = _build()


static func _build() -> Dictionary[String, Dictionary]:
	var result: Dictionary[String, Dictionary] = {}
	for id: String in LEGACY:
		result[id] = LEGACY_ROWS[id]
	for trigger: int in TRIGGER_KEYS.size():
		for effect: int in EFFECT_KEYS.size():
			var id: String = "%s_%s" % [TRIGGER_KEYS[trigger], EFFECT_KEYS[effect]]
			var power: float = float(POWER[trigger][effect])
			var cooldown: float = RECHARGE[trigger]
			result[id] = {
				"title": NAMES[trigger][effect],
				"price": 150 + trigger * 7 + effect * 4,
				"trigger": trigger,
				"effect": effect,
				"power": power,
				"cooldown": cooldown,
				"description": "%s %s Перезарядка %.0f с." % [
					TRIGGER_TEXT[trigger], _effect_text(effect, power), cooldown],
			}
	return result


static func _effect_text(effect: int, power: float) -> String:
	match effect:
		Effect.HEAL: return "восстанавливает %.0f ОЗ." % power
		Effect.STAMINA: return "восстанавливает %.0f выносливости." % power
		Effect.PULSE: return "создаёт волну на %.0f урона в радиусе 3 м от места срабатывания." % power
		Effect.SHARD: return "выпускает осколок в ближайшего другого врага в пределах 5 м. Урон %.0f." % power
		Effect.SLOW: return "замедляет до двух ближайших врагов на 45%% на %.1f с." % power
		Effect.STUN: return "оглушает ближайшего доступного для оглушения врага на %.2f с." % power
		Effect.HASTE: return "ускоряет шаг на 28%% на %.1f с." % power
		Effect.RAGE: return "добавляет %.0f%% к шкале ярости." % power
		Effect.COOLDOWN: return "сокращает текущие перезарядки приёмов на %.1f с." % power
		Effect.TRAP: return "оставляет печать, которая через 1 с наносит %.0f урона в радиусе 2 м." % power
	return ""
