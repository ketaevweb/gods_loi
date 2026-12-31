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
# P13 BLOCK 3 (мануал p.35 FOOD AND CAMPING «еда/вода убывают»): пассивный
# расход за ЧАС игрового времени (решение P13: 1%/1.5% — полная шкала еды
# ~4 дня, воды ~2.8 дня; баланс P9 не задет — бой время не тратит).
# Лагерь (CampWindow) списывает СВОЙ расход и зовёт advance_time(..., false).
const FOOD_DRAIN_PER_HOUR: float = 1.0
const WATER_DRAIN_PER_HOUR: float = 1.5

var gold: int = START_GOLD
var time_minutes: int = START_HOUR_MINUTES
var day: int = 1
var difficulty: int = 1
var current_location: String = START_LOCATION
var world_flags: Dictionary = {}
# P13 BLOCK 2: боевой флаг НЕ сериализуется (бой не переживает сейв/лоад) —
# гейты fast travel/меню; start_battle/end_battle — единые точки смены.
var in_battle: bool = false
var party: Array[Character] = []
var active_index: int = 0
var formation: Array[Dictionary] = []
# P5: true между успешным deserialize() и первым enter_location() —
# LocationManager по ней понимает, что мир строится ПОСЛЕ загрузки (без автосейва).
var _loading_from_save: bool = false

# Детерминизм (P4.6): ЕДИНСТВЕННЫЙ источник случайности в геймплейных скриптах.
# Правило (docs/TESTING.md, раздел Determinism): randf()/randi_range()/randomize()
# в скриптах геймплея ЗАПРЕЩЕНЫ — только Game.rng.* (исключение: Game.gd и tests/,
# проверяется зеркалом check_rand.py). Поле public — get_rng() не нужен.
var rng := RandomNumberGenerator.new()
## Seed, реально применённый к rng в последней new_game(): >= 0 — детерминированный,
## -1 — randomize(). Пишется в сейв (seed_applied) для отладки/воспроизведения.
var _seed_applied: int = -1


# ---------- Новая игра ----------

## seed >= 0 — детерминированная игра (тесты/фикстуры/воспроизведение бага);
## seed < 0 (по умолчанию): берётся CLI "--seed=N" (аргументы после "--",
## OS.get_cmdline_user_args()), иначе rng.randomize().
func new_game(seed: int = -1) -> void:
        _apply_rng_seed(seed)
        gold = START_GOLD
        time_minutes = START_HOUR_MINUTES
        day = 1
        difficulty = int(Settings.get_value("difficulty"))
        current_location = START_LOCATION
        world_flags = {}
        # Открытые локации (P5): обе открыты для тестирования переходов;
        # story-разблокирование через диалоги — P8 (решение зафиксировано).
        world_flags["unlocked_locations"] = ["castle", "forest"]
        # P13 BLOCK 2: посещённые локации (fast travel) — стартуем в замке.
        world_flags["visited_locations"] = [START_LOCATION]
        # LocationManager — зеркало флагов (sync сразу, до первого enter).
        LocationManager.sync_from_flags()
        _loading_from_save = false
        in_battle = false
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
        # P8: квесты и журнал сбрасываются новой игрой (journal в world_flags —
        # уже пуст; quests_state — отдельное поле QuestManager).
        QuestManager.reset()
        BlackBox.log("game.new_game", {"seed": _seed_applied, "party_size": party.size()})


## Применяет seed к rng (см. new_game). _seed_applied — для serialize/отладки.
func _apply_rng_seed(seed: int) -> void:
        if seed >= 0:
                rng.seed = seed
                _seed_applied = seed
                return
        var cli := _cli_seed()
        if cli >= 0:
                rng.seed = cli
                _seed_applied = cli
        else:
                rng.randomize()
                _seed_applied = -1


## Ищет "--seed=N" в пользовательских аргументах командной строки
## (всё после "--"; в Godot 4.x это get_cmdline_user_args, НЕ get_cmdline_args).
func _cli_seed() -> int:
        for arg in OS.get_cmdline_user_args():
                var text := String(arg)
                if text.begins_with("--seed="):
                        var value := text.trim_prefix("--seed=")
                        if value.is_valid_int():
                                return int(value)
        return -1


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
        if not party.is_empty():
                BlackBox.log("party.set_active", {"index": active_index, "id": party[active_index].data.id})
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
        BlackBox.log("gold.add", {"amount": amount, "total": gold})


# ---------- Время (мануал, p.8: рассвет 06:00, сумерки после 19:00) ----------

## P13 BLOCK 3: пассивный расход еды/воды + авто-подкрепление (мануал p.35,
## критика «непонятно, когда есть/пить»). drain_supplies=false — вызывающий
## сам учёл расход (лагерь P9: свой FOOD_DRAIN/WATER_DRAIN + съеденное) или
## тест гейта. В time_locked-локациях время не идёт — расхода нет (решение P13:
## подземелья не морят голодом). Мёртвые (hp <= 0) не едят и не пьют.
func _drain_supplies(minutes: int) -> void:
        var hours := float(minutes) / 60.0
        var food_drain := FOOD_DRAIN_PER_HOUR * hours
        var water_drain := WATER_DRAIN_PER_HOUR * hours
        for ch in party:
                if ch.hp <= 0:
                        continue
                ch.food = maxf(ch.food - food_drain, 0.0)
                ch.water = maxf(ch.water - water_drain, 0.0)
        # Авто-подкрепление: ПОСЛЕ дренажа (шаклы просели — едим). Отключается
        # опцией; порог в Settings.auto_consume_threshold (% шкалы, 10..50).
        if bool(Settings.get_value("auto_consume_food")):
                var threshold := float(int(Settings.get_value("auto_consume_threshold")))
                for ch in party:
                        if ch.hp > 0:
                                ch.try_auto_consume(threshold)


func advance_time(minutes: int, drain_supplies: bool = true) -> void:
        # time_locked-локации (подземелья будущего): время не идёт (решение P5).
        # Доступ через LocationManager (в тестах сцены может не быть — null).
        var scene: LocationScene = LocationManager.current_scene
        if scene != null and is_instance_valid(scene) and scene.location_data != null \
                        and scene.location_data.time_locked:
                return
        time_minutes += minutes
        var prev_day := day
        while time_minutes >= MINUTES_PER_DAY:
                time_minutes -= MINUTES_PER_DAY
                day += 1
        # P13 BLOCK 3: расход припасов и авто-подкрепление (см. _drain_supplies).
        if drain_supplies:
                _drain_supplies(minutes)
        # BlackBox: логируем только переход суток (иначе спам от каждого шага времени).
        if day > prev_day:
                BlackBox.log("time.day_change", {"day": day})
                # P8: смена дня — запись в журнал (JournalWindow, событие).
                QuestManager.journal_add(Loc.t("Day %d begins.") % day, "event")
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
        in_battle = true
        Events.battle_started.emit(enemy_ids)


func end_battle(result: String) -> void:
        in_battle = false
        Events.battle_ended.emit(result)


# ---------- Сериализация ----------

## P9 (BLOCK 3): ряд героя по умолчанию для СЛЕДУЮЩИХ боёв.
## Оверрайды в formation (поле P2): {"char_id", "row"}; −1 = оверрайда нет.
func formation_row_for(char_id: String) -> int:
        for slot in formation:
                if String(slot.get("char_id", "")) == char_id:
                        return clampi(int(slot.get("row", 0)), 0, 1)
        return -1


## P9: установка оверрайда ряда (из панели формации в бою/в мире).
## new_game сбрасывает formation (решение P9: расстановка — на одну игру).
func set_formation_row(char_id: String, row: int) -> void:
        var clamped := clampi(row, 0, 1)
        for slot in formation:
                if String(slot.get("char_id", "")) == char_id:
                        slot["row"] = clamped
                        return
        formation.append({"char_id": char_id, "row": clamped})


func serialize() -> Dictionary:
        var party_copy: Array = []
        for ch in party:
                party_copy.append(ch.to_dict())
        var formation_copy: Array = []
        for slot in formation:
                formation_copy.append(slot.duplicate(true))
        # unlocked_locations едут в world_flags (LocationManager пишет их туда
        # при мутациях — unlock_location); отдельный вызов serialize_state здесь
        # НЕ нужен и опасен: он затирал бы флаги списком manager'а (баг P5).
        return {
                "gold": gold,
                "time_minutes": time_minutes,
                "day": day,
                "difficulty": difficulty,
                "current_location": current_location,
                "world_flags": world_flags.duplicate(true),
                # P8: quests_state отдельным полем (journal едет в world_flags).
                "quests": QuestManager.serialize(),
                "party": party_copy,
                "active_index": active_index,
                "formation": formation_copy,
                # RNG-состояние строкой: uint64 в JSON-number теряет точность > 2^53 (решение P4.6).
                "rng_state": str(rng.state),
                "seed_applied": _seed_applied,
        }


func deserialize(data: Dictionary) -> void:
        gold = int(data.get("gold", START_GOLD))
        # RNG: восстановление состояния детерминизма (P4.6). Старый сейв без rng_state
        # — warning + randomize(): игра не падает, но продолжение старой игры не
        # воспроизводимо (осознанный компромисс миграции).
        var raw_rng_state: Variant = data.get("rng_state", null)
        if raw_rng_state != null:
                rng.state = int(str(raw_rng_state))
        else:
                push_warning("Game.deserialize: старый сейв — rng-состояние не восстановлено, состояние рандома сброшено")
                rng.randomize()
                _seed_applied = -1
        _seed_applied = int(data.get("seed_applied", _seed_applied))
        time_minutes = int(data.get("time_minutes", START_HOUR_MINUTES))
        day = int(data.get("day", 1))
        difficulty = int(data.get("difficulty", 1))
        current_location = String(data.get("current_location", START_LOCATION))
        var flags: Variant = data.get("world_flags", {})
        if flags is Dictionary:
                world_flags = flags
        # P13 BLOCK 2: миграция старых сейвов (P5-P12 без visited_locations) —
        # текущая локация считается посещённой (иначе fast travel недоступен).
        var visited: Variant = world_flags.get("visited_locations", null)
        if not (visited is Array) or (visited as Array).is_empty():
                world_flags["visited_locations"] = [current_location]
        in_battle = false
        # LocationManager — зеркало флагов (sync сразу, до первого enter).
        LocationManager.sync_from_flags()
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
        # P8: квесты — ПОСЛЕ восстановления party (collect-цели пересчитываются
        # по живым инвентарям). Старый сейв P1-P7 без ключа "quests": ровно один
        # warning, пустое состояние (журнал в world_flags — тоже пуст).
        if data.has("quests"):
                QuestManager.deserialize(data.get("quests", {}))
        else:
                push_warning("Game.deserialize: старый сейв без квестов — quests_state пуст, журнал пуст")
                QuestManager.deserialize({})
        # P5: мир строится после загрузки — следующий enter_location без автосейва.
        _loading_from_save = true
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
