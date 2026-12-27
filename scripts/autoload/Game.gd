# Autoload Game — состояние партии, времени, золота и мира.
# Правила проекта: без class_name; обращение по имени Game.
# С P2 партия — Array[Character]: шаблоны грузятся из DB (res://data/characters.json).
extends Node

const MINUTES_PER_DAY: int = 1440
const START_HOUR_MINUTES: int = 360  # 06:00 — рассвет (мануал, p.8)
const NIGHT_START_HOUR: int = 19     # сумерки после 19:00 (мануал, p.8)
const DAWN_HOUR: int = 6             # солнце встаёт в 6:00 (мануал, p.8)
const START_GOLD: int = 100
const START_LOCATION: String = "castle"
const PARTY_IDS: Array[String] = ["vivien", "ervin", "lyra", "kael"]

var gold: int = START_GOLD
var time_minutes: int = START_HOUR_MINUTES
var day: int = 1
var difficulty: int = 1
var current_location: String = START_LOCATION
var world_flags: Dictionary = {}
var party: Array[Character] = []
var active_index: int = 0
var formation: Array[Dictionary] = []


# ---------- Новая игра ----------

func new_game() -> void:
	gold = START_GOLD
	time_minutes = START_HOUR_MINUTES
	day = 1
	difficulty = int(Settings.get_value("difficulty"))
	current_location = START_LOCATION
	world_flags = {}
	party.clear()
	for id in PARTY_IDS:
		var new_char := make_character(id, 1)
		if new_char != null:
			party.append(new_char)
	active_index = 0
	formation.clear()
	Events.gold_changed.emit(gold)
	Events.location_changed.emit(current_location)
	Events.active_character_changed.emit(active_index)


## Сборка Character из данных DB; пустой шаблон -> push_warning и null (не падаем).
func make_character(id: String, level: int) -> Character:
	var raw: Dictionary = DB.get_character(id)
	if raw.is_empty():
		push_warning("Game.make_character: нет данных персонажа '%s' в DB" % id)
		return null
	var character_data := CharacterData.from_dict(raw)
	return Character.new(character_data, level)


# ---------- Партия ----------

func get_active_character() -> Character:
	if party.is_empty():
		return null
	return party[clampi(active_index, 0, party.size() - 1)]


func set_active(index: int) -> void:
	if party.is_empty():
		active_index = 0
	else:
		active_index = clampi(index, 0, party.size() - 1)
	Events.active_character_changed.emit(active_index)


# ---------- Отладка ----------

## F9: +1 уровень активному герою (для теста калибровки по мануалу, стр. 9).
func debug_levelup() -> void:
	var ch := get_active_character()
	if ch == null:
		push_warning("Game.debug_levelup: партия пуста")
		return
	ch.level_up_hero()
	print("[Game] debug_levelup: %s -> lvl %d (str %d dex %d int %d vit %d luck %d)" % [
		ch.data.display_name, ch.hero_level, ch.str, ch.dex, ch.int_stat, ch.vit, ch.luck,
	])


## Отладка калибровки: выставить уровень и статы вручную (без 13 нажатий F9).
## Пример: set_stats_for_test(14, 30, 10, 18, 45, 21) -> цифры скриншота стр. 9.
func set_stats_for_test(level: int, str_v: int, dex_v: int, int_v: int, vit_v: int, luck_v: int) -> void:
	var ch := get_active_character()
	if ch == null:
		push_warning("Game.set_stats_for_test: партия пуста")
		return
	ch.hero_level = maxi(level, 1)
	ch.str = str_v
	ch.dex = dex_v
	ch.int_stat = int_v
	ch.vit = vit_v
	ch.luck = luck_v
	ch.recalc_stats()
	ch.hp = ch.max_hp
	ch.mp = ch.max_mp
	Events.level_up.emit(ch.data.id, ch.hero_level)
	print("[Game] set_stats_for_test: %s lvl %d str %d dex %d int %d vit %d luck %d -> hp %d mp %d melee %d magic %d" % [
		ch.data.display_name, ch.hero_level, ch.str, ch.dex, ch.int_stat, ch.vit, ch.luck,
		ch.max_hp, ch.max_mp, ch.get_melee_power(), ch.get_magic_power(),
	])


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


# ---------- Бой (заглушка до этапа боя) ----------

func start_battle(enemy_ids: Array) -> void:
	Events.battle_started.emit(enemy_ids)


func end_battle(result: String) -> void:
	Events.battle_ended.emit(result)


# ---------- Сериализация ----------

func serialize() -> Dictionary:
	var party_copy: Array = []
	for ch in party:
		party_copy.append(ch.to_dict())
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
	current_location = String(data.get("current_location", START_LOCATION))
	var flags: Variant = data.get("world_flags", {})
	if flags is Dictionary:
		world_flags = flags
	party.clear()
	var loaded_party: Variant = data.get("party", [])
	if loaded_party is Array:
		for entry in loaded_party:
			if not (entry is Dictionary):
				push_warning("Game.deserialize: элемент party не Dictionary — пропущен")
				continue
			var ch := _character_from_save(entry)
			if ch != null:
				party.append(ch)
	var loaded_formation: Variant = data.get("formation", [])
	formation.clear()
	if loaded_formation is Array:
		for entry in loaded_formation:
			if entry is Dictionary:
				formation.append(entry)
	active_index = int(data.get("active_index", 0))
	set_active(active_index)
	# Синхронизируем слушателей (HUD, окна) после загрузки.
	Events.gold_changed.emit(gold)
	Events.location_changed.emit(current_location)
	Events.time_changed.emit(get_hour(), get_minute(), day)


## Сборка Character из записи сейва; старый формат P1 (id/name/hp/level) тоже читается.
func _character_from_save(entry: Dictionary) -> Character:
	var id := String(entry.get("id", ""))
	var raw := DB.get_character(id)
	if raw.is_empty():
		push_warning("Game.deserialize: неизвестный персонаж '%s' — пропущен" % id)
		return null
	var character_data := CharacterData.from_dict(raw)
	return Character.from_dict(entry, character_data)
