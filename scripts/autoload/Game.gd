# Autoload Game — состояние партии, времени, золота и мира.
# Правила проекта: без class_name; обращение по имени Game.
# Не ссылается на несуществующие классы (Character, BattleManager и т.п.) —
# персонажи это Dictionary, бой пока заглушка через Events.
extends Node

const MINUTES_PER_DAY: int = 1440
const START_HOUR_MINUTES: int = 360  # 06:00 — рассвет (мануал, p.8)
const NIGHT_START_HOUR: int = 19     # сумерки после 19:00 (мануал, p.8)
const DAWN_HOUR: int = 6             # солнце встаёт в 6:00 (мануал, p.8)
const START_GOLD: int = 100

var gold: int = START_GOLD
var time_minutes: int = START_HOUR_MINUTES
var day: int = 1
var difficulty: int = 1
var current_location: String = "castle"
var world_flags: Dictionary = {}
var party: Array[Dictionary] = []
var active_index: int = 0
var formation: Array[Dictionary] = []


# ---------- Новая игра ----------

func new_game() -> void:
	gold = START_GOLD
	time_minutes = START_HOUR_MINUTES
	day = 1
	difficulty = int(Settings.get_value("difficulty"))
	current_location = "castle"
	world_flags = {}
	party.clear()
	# Прототипные значения hp/mp/speed — в мануале их нет, будут балансироваться позже.
	party.append(_make_character("vivien", "Vivien", "Гибрид (воин/маг)", 120, 60, 5.0))
	party.append(_make_character("ervin", "Ervin", "Воин", 160, 30, 4.5))
	party.append(_make_character("lyra", "Lyra", "Маг/лучник", 90, 90, 4.5))
	party.append(_make_character("kael", "Kael", "Лучник", 100, 50, 5.0))
	active_index = 0
	formation.clear()
	Events.gold_changed.emit(gold)
	Events.location_changed.emit(current_location)


func _make_character(id: String, char_name: String, role: String, max_hp: int, max_mp: int, walk_speed: float) -> Dictionary:
	return {
		"id": id,
		"name": char_name,
		"role": role,
		"hp": max_hp,
		"max_hp": max_hp,
		"mp": max_mp,
		"max_mp": max_mp,
		"walk_speed": walk_speed,
		"level": 1,
	}


# ---------- Партия ----------

func get_active_character() -> Dictionary:
	if party.is_empty():
		return {}
	return party[clampi(active_index, 0, party.size() - 1)]


func set_active(index: int) -> void:
	if party.is_empty():
		active_index = 0
		return
	active_index = clampi(index, 0, party.size() - 1)


# ---------- Экономика ----------

func add_gold(amount: int) -> void:
	gold = maxi(gold + amount, 0)
	Events.gold_changed.emit(gold)


# ---------- Время (мануал, p.8: рассвет 06:00, сумерки после 19:00) ----------

func advance_time(minutes: int) -> void:
	time_minutes += minutes
	while time_minutes >= MINUTES_PER_DAY:
		time_minutes -= MINUTES_PER_DAY
		day += 1
	Events.time_changed.emit(get_hour(), get_minute(), day)


@warning_ignore("integer_division")
func get_hour() -> int:
	return time_minutes / 60


func get_minute() -> int:
	return time_minutes % 60


func is_night() -> bool:
	var hour := get_hour()
	return hour < DAWN_HOUR or hour >= NIGHT_START_HOUR


# ---------- Бой (заглушка этапа P1) ----------

func start_battle(enemy_ids: Array) -> void:
	Events.battle_started.emit(enemy_ids)


func end_battle(result: String) -> void:
	Events.battle_ended.emit(result)


# ---------- Сериализация ----------

func serialize() -> Dictionary:
	var party_copy: Array = []
	for ch in party:
		party_copy.append(ch.duplicate(true))
	var formation_copy: Array = []
	for slot in formation:
		formation_copy.append(slot.duplicate(true))
	return {
		"gold": gold,
		"time_minutes": time_minutes,
		"day": day,
		"difficulty": difficulty,
		"current_location": current_location,
		"world_flags": world_flags.duplicate(true),
		"party": party_copy,
		"active_index": active_index,
		"formation": formation_copy,
	}


func deserialize(data: Dictionary) -> void:
	gold = int(data.get("gold", START_GOLD))
	time_minutes = int(data.get("time_minutes", START_HOUR_MINUTES))
	day = int(data.get("day", 1))
	difficulty = int(data.get("difficulty", 1))
	current_location = String(data.get("current_location", "castle"))
	var flags: Variant = data.get("world_flags", {})
	if flags is Dictionary:
		world_flags = flags
	party.clear()
	var loaded_party: Variant = data.get("party", [])
	if loaded_party is Array:
		for entry in loaded_party:
			if entry is Dictionary:
				party.append(entry)
	var loaded_formation: Variant = data.get("formation", [])
	formation.clear()
	if loaded_formation is Array:
		for entry in loaded_formation:
			if entry is Dictionary:
				formation.append(entry)
	active_index = int(data.get("active_index", 0))
	set_active(active_index)
	# Синхронизируем слушателей (HUD и пр.) после загрузки.
	Events.gold_changed.emit(gold)
	Events.location_changed.emit(current_location)
	Events.time_changed.emit(get_hour(), get_minute(), day)
