# class_name Character — живой персонаж партии (поверх шаблона CharacterData).
# Мануал: статы str/dex/int/vit/luck (p.12), уровни героя и профессий (p.12-13),
# еда/вода и скорости (стр. 9). Никаких ссылок на несуществующие классы —
# предметы это строки-id, бонусы снаряжения пока нулевые (точка расширения).
class_name Character
extends RefCounted

const MAX_HERO_LEVEL: int = 50
const XP_BASE: float = 60.0      # xp_to_next(L) = 60 * L^1.35 — кривая опыта
const XP_GROWTH: float = 1.35    # (в мануале таблицы xp нет — решение P2, задокументировано)
const START_FOOD: float = 65.0   # стартовые значения как на скриншоте стр. 9
const START_WATER: float = 88.0
const FOOD_MAX: float = 100.0
const WATER_MAX: float = 100.0

# Упрощённая лестница рангов P2 (промпт); в мануале p.13 ранги покупаются
# у мастеров — таблицы мануала подключим на этапе мастеров/торговли.
const DEFAULT_JOB_THRESHOLDS: Array = [0, 100, 300, 700]
const DEFAULT_JOB_RANKS: Array[String] = ["Apprentice", "Adept", "Expert", "Master"]

var data: CharacterData

var hero_level: int = 1
var xp: int = 0
var hp: int = 1
var max_hp: int = 1
var mp: int = 0
var max_mp: int = 0

# Внимание: поле str затеняет глобальную функцию str() — внутри класса
# глобальную str() не используем (только String(...) и формат "%d").
var str: int = 10
var dex: int = 10
var int_stat: int = 10
var vit: int = 10
var luck: int = 10

var food: float = START_FOOD   # 0..100 (стр. 9: Food 65%)
var water: float = START_WATER # 0..100 (стр. 9: Water 88%)
var walk_speed: float = 5.0    # м/с; в UI показываем units = round(walk_speed*10)

# Профессии: {level, xp, rank}; rank вычисляется из xp по порогам job_defs.
var job_mage: Dictionary = {}
var job_fighter: Dictionary = {}

# Слоты снаряжения: slot -> item_id (строки-заглушки, P2 без эффектов).
var equipment: Dictionary = {}
var statuses: Array[Dictionary] = []

# Пересчитанные параметры (recalc_stats) — кэш для UI/боя.
var melee_power: int = 0
var magic_power: int = 0
var crit_chance: float = 0.15
var crit_multiplier: float = 1.5
var defences: Dictionary = {}

# Неистраченные очки статов. Решение P2: тратятся сразу (auto-cycle);
# поле оставлено под будущий ручной ввод очков (мануал p.12 «free points»).
var free_stat_points: int = 0
# Сколько очков роста уже распределено (детерминизм growth_cycle при загрузке).
var _growth_index: int = 0


func _init(character_data: CharacterData, level: int = 1) -> void:
	data = character_data
	hero_level = maxi(level, 1)
	str = data.base_str
	dex = data.base_dex
	int_stat = data.base_int
	vit = data.base_vit
	luck = data.base_luck
	food = START_FOOD
	water = START_WATER
	equipment = data.starting_equipment.duplicate(true)
	job_mage = _make_job("mage")
	job_fighter = _make_job("fighter")
	# Прямое создание с level>1 даёт те же статы, что и level_up_hero() столько раз.
	for i in range(hero_level - 1):
		_apply_growth()
	recalc_stats()
	hp = max_hp
	mp = max_mp


# ---------- Пересчёт ----------

## Пересчёт всех производных параметров через StatsFormula с учётом снаряжения.
func recalc_stats() -> void:
	var bonuses := _equipment_bonuses()  # P2: все нули — точка расширения под предметы
	max_hp = StatsFormula.calc_max_hp(hero_level, vit) + data.base_hp \
			+ data.growth_hp_per_level * (hero_level - 1)
	max_mp = StatsFormula.calc_max_mp(hero_level, int_stat) + data.base_mp \
			+ data.growth_mp_per_level * (hero_level - 1)
	melee_power = StatsFormula.calc_melee_power(str, dex, hero_level, bonuses["weapon"])
	magic_power = StatsFormula.calc_magic_power(int_stat, hero_level, bonuses["focus"])
	crit_chance = StatsFormula.calc_crit_chance(luck)
	crit_multiplier = StatsFormula.calc_crit_multiplier()
	walk_speed = StatsFormula.calc_walk_speed(data.base_walk_speed, dex, bonuses["armor_penalty"])
	defences.clear()
	for def_type in StatsFormula.ALL_DEF_TYPES:
		defences[def_type] = StatsFormula.calc_defence(def_type, vit, str, hero_level, bonuses["armor"])


## Бонусы от надетых предметов. Точка расширения: на P4 здесь будет lookup
## item_id -> бонусы через DB.get_item(); сейчас нули, чтобы не ломать калибровку.
func _equipment_bonuses() -> Dictionary:
	return {"weapon": 0, "focus": 0, "armor": 0, "armor_penalty": 0.0}


# ---------- Уровень героя ----------

func xp_to_next() -> int:
	return int(round(XP_BASE * pow(float(hero_level), XP_GROWTH)))


func add_hero_xp(amount: int) -> void:
	if amount <= 0:
		return
	xp += amount
	Events.xp_gained.emit(data.id, amount)
	while hero_level < MAX_HERO_LEVEL and xp >= xp_to_next():
		xp -= xp_to_next()
		level_up_hero()


func level_up_hero() -> void:
	if hero_level >= MAX_HERO_LEVEL:
		return
	hero_level += 1
	_apply_growth()
	recalc_stats()
	# РЕШЕНИЕ: при получении уровня hp/mp восстанавливаются полностью
	# (упрощение P2; в мануале лечение — через лагерь/зелья, p.10 Camp).
	hp = max_hp
	mp = max_mp
	Events.level_up.emit(data.id, hero_level)


## Детерминированное распределение очков за уровень по growth_cycle шаблона.
func _apply_growth() -> void:
	free_stat_points += data.growth_stat_points_per_level
	var cycle := data.growth_cycle
	if cycle.is_empty():
		return  # некуда тратить — очки копятся в free_stat_points
	for i in range(data.growth_stat_points_per_level):
		var stat_name := String(cycle[_growth_index % cycle.size()])
		_growth_index += 1
		free_stat_points -= 1
		match stat_name:
			"str":
				str += 1
			"dex":
				dex += 1
			"int":
				int_stat += 1
			"vit":
				vit += 1
			"luck":
				luck += 1
			_:
				# Неизвестное имя стата не съедает очко.
				free_stat_points += 1
				_growth_index -= 1
				push_warning("Character._apply_growth: неизвестный стат '%s' у %s" % [stat_name, data.id])


# ---------- Профессии ----------

func add_job_xp(job: String, amount: int) -> void:
	if amount <= 0:
		return
	if job != "mage" and job != "fighter":
		push_warning("Character.add_job_xp: неизвестная профессия '%s'" % job)
		return
	var job_state := job_mage if job == "mage" else job_fighter
	job_state["xp"] = int(job_state.get("xp", 0)) + amount
	_update_job_rank(job, job_state)
	Events.xp_gained.emit(data.id, amount)


func _make_job(job: String) -> Dictionary:
	var defs: Variant = data.job_defs.get(job, {})
	var start_xp := 0
	if defs is Dictionary:
		start_xp = int(defs.get("start_xp", 0))
	var state := {"level": 1, "xp": start_xp, "rank": ""}
	_update_job_rank(job, state)
	return state


## rank = старший порог, не превышающий xp; level = индекс ранга + 1 (решение P2).
func _update_job_rank(job: String, job_state: Dictionary) -> void:
	var thresholds: Array = DEFAULT_JOB_THRESHOLDS
	var rank_names := DEFAULT_JOB_RANKS
	var defs: Variant = data.job_defs.get(job, {})
	if defs is Dictionary:
		var raw_thresholds: Variant = defs.get("rank_thresholds", null)
		if raw_thresholds is Array and not (raw_thresholds as Array).is_empty():
			thresholds = raw_thresholds
		var raw_ranks: Variant = defs.get("rank_names", null)
		if raw_ranks is Array and not (raw_ranks as Array).is_empty():
			rank_names = []
			for entry in raw_ranks:
				rank_names.append(String(entry))
	var job_xp := int(job_state.get("xp", 0))
	var rank_idx := 0
	for i in range(thresholds.size()):
		if job_xp >= int(thresholds[i]):
			rank_idx = i
	var names_idx := mini(rank_idx, rank_names.size() - 1)
	job_state["rank"] = rank_names[names_idx]
	job_state["level"] = names_idx + 1


# ---------- Доступ к производным параметрам ----------

func get_melee_power() -> int:
	return melee_power


func get_magic_power() -> int:
	return magic_power


func get_crit_chance() -> float:
	return crit_chance


func get_crit_multiplier() -> float:
	return crit_multiplier


func get_defence(def_type: String) -> int:
	return int(defences.get(def_type, 0))


func get_walk_speed_units() -> int:
	return int(round(walk_speed * 10.0))


# ---------- Состояние ----------

func heal(amount: int) -> void:
	if amount <= 0:
		return
	hp = mini(hp + amount, max_hp)


## Тратит ману; false — если её не хватает (мане нужен mage-профессия, мануал p.12).
func spend_mana(amount: int) -> bool:
	if amount < 0 or mp < amount:
		return false
	mp -= amount
	return true


func restore_mana(amount: int) -> void:
	if amount <= 0:
		return
	mp = mini(mp + amount, max_mp)


# ---------- Сериализация ----------

func to_dict() -> Dictionary:
	var statuses_copy: Array = []
	for entry in statuses:
		statuses_copy.append(entry.duplicate(true))
	return {
		"id": data.id,
		"hero_level": hero_level,
		"xp": xp,
		"hp": hp,
		"max_hp": max_hp,
		"mp": mp,
		"max_mp": max_mp,
		"str": str,
		"dex": dex,
		"int": int_stat,
		"vit": vit,
		"luck": luck,
		"food": food,
		"water": water,
		"walk_speed": walk_speed,
		"job_mage": job_mage.duplicate(true),
		"job_fighter": job_fighter.duplicate(true),
		"equipment": equipment.duplicate(true),
		"statuses": statuses_copy,
		"growth_index": _growth_index,
		"free_stat_points": free_stat_points,
	}


## Восстановление из сейва. Отсутствующие поля — push_warning (один на персонажа)
## и дефолты; старый формат P1 (ключ "level", только id/hp/mp) поддерживается.
static func from_dict(d: Dictionary, character_data: CharacterData) -> Character:
	var ch := Character.new(character_data, int(d.get("hero_level", d.get("level", 1))))
	var missing: Array[String] = []
	ch.xp = int(d.get("xp", 0))
	if not d.has("str"):
		missing.append("str")
	ch.str = int(d.get("str", character_data.base_str))
	if not d.has("dex"):
		missing.append("dex")
	ch.dex = int(d.get("dex", character_data.base_dex))
	if not d.has("int"):
		missing.append("int")
	ch.int_stat = int(d.get("int", character_data.base_int))
	if not d.has("vit"):
		missing.append("vit")
	ch.vit = int(d.get("vit", character_data.base_vit))
	if not d.has("luck"):
		missing.append("luck")
	ch.luck = int(d.get("luck", character_data.base_luck))
	ch.food = float(d.get("food", START_FOOD))
	ch.water = float(d.get("water", START_WATER))
	ch._growth_index = int(d.get("growth_index", 0))
	ch.free_stat_points = int(d.get("free_stat_points", 0))
	var raw_jobs_mage: Variant = d.get("job_mage", {})
	if raw_jobs_mage is Dictionary and not (raw_jobs_mage as Dictionary).is_empty():
		ch.job_mage = raw_jobs_mage
	var raw_jobs_fighter: Variant = d.get("job_fighter", {})
	if raw_jobs_fighter is Dictionary and not (raw_jobs_fighter as Dictionary).is_empty():
		ch.job_fighter = raw_jobs_fighter
	var raw_equipment: Variant = d.get("equipment", {})
	if raw_equipment is Dictionary:
		ch.equipment = raw_equipment
	var raw_statuses: Variant = d.get("statuses", [])
	if raw_statuses is Array:
		for entry in raw_statuses:
			if entry is Dictionary:
				ch.statuses.append(entry)
	# Пересчёт всегда по текущим формулам; сохранённые max_* игнорируем намеренно
	# (формулы могут правиться между этапами).
	ch.recalc_stats()
	ch.hp = clampi(int(d.get("hp", ch.max_hp)), 0, ch.max_hp)
	ch.mp = clampi(int(d.get("mp", ch.max_mp)), 0, ch.max_mp)
	if not missing.is_empty():
		push_warning("Character.from_dict: в сейве %s нет полей %s — использованы дефолты" % [ch.data.id, ", ".join(missing)])
	return ch
