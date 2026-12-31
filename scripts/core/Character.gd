# class_name Character — живой персонаж партии (поверх шаблона CharacterData).
# Мануал: статы str/dex/int/vit/luck (p.12), уровни героя и профессий (p.12-13),
# еда/вода и скорости (стр. 9). P4: инвентарь (Inventory) и снаряжение (Equipment)
# подключены к recalc_stats — бонусы надетых предметов идут в формулы P2 до вызова
# StatsFormula; стартовое снаряжение даёт 0 бонусов, калибровка Ervin lvl 14 не смещается.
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
var job_archer: Dictionary = {}   # P11: профессия лучника (kael/lyra)

# Слоты снаряжения (P4): Equipment над слотами weapon..artifact2.
var equipment: Equipment
# Сумка (P4): стаки предметов, вес, split.
var inventory: Inventory
var statuses: Array[Dictionary] = []
# P7: известные заклинания (id из spells.json). Инициализируется из шаблона
# (CharacterData.spells_known), растёт через learn_spell (Magister Orlof);
# состояние едет в сейве вместе с остальными полями героя.
var spells_known: Array[String] = []
# P12 BLOCK 2: перки (id из perks.json; выбор 1 из 3 при level-up в manual
# mode; пропущенные остаются доступными на следующем level-up). Категории
# доступны ВСЕМ героям (решение P12 — свобода билда), эффекты см. recalc_stats.
var perks: Array[String] = []

# Пересчитанные параметры (recalc_stats) — кэш для UI/боя.
var melee_power: int = 0
var magic_power: int = 0
var crit_chance: float = 0.15
var crit_multiplier: float = 1.5
var defences: Dictionary = {}

# Неистраченные очки статов (unspent points, мануал p.12 «free points»).
# P2: тратились сразу (auto-cycle); P12 BLOCK 1: в manual mode копятся между
# level-up и распределяются игроком через LevelUpWindow (allocate_point).
var free_stat_points: int = 0
# Сколько очков роста уже распределено (детерминизм growth_cycle при загрузке).
var _growth_index: int = 0
# Бонусы статов надетых предметов (заполняет _equipment_bonuses в recalc_stats).
var _stat_bonuses: Dictionary = {}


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
        equipment = Equipment.from_dict(data.starting_equipment)
        inventory = Inventory.new()
        for entry in data.starting_inventory:
                # Стартовый набор — без weight-гейта (owner=null): Load'а ещё нет.
                inventory.add_item(String(entry.get("id", "")), int(entry.get("count", 1)), null)
        job_mage = _make_job("mage")
        job_fighter = _make_job("fighter")
        job_archer = _make_job("archer")
        # P7: стартовая книга из шаблона (lyra/vivien — см. characters.json).
        for spell_id in data.spells_known:
                if not spells_known.has(spell_id):
                        spells_known.append(spell_id)
        # Прямое создание с level>1 даёт те же статы, что и level_up_hero() столько раз.
        for i in range(hero_level - 1):
                _apply_growth()
        recalc_stats()
        hp = max_hp
        mp = max_mp


# ---------- Пересчёт ----------

## Пересчёт всех производных параметров через StatsFormula с учётом снаряжения (P4).
## Эффективные статы = базовые + бонусы предметов; при нулевых бонусах итог
## совпадает с калибровкой P2 (Ervin lvl 14 в допуске ±10%, check_p2 зелёный).
func recalc_stats() -> void:
        var bonuses := _equipment_bonuses()
        var eff_str: int = str + int(_stat_bonuses.get("str", 0))
        var eff_dex: int = dex + int(_stat_bonuses.get("dex", 0))
        var eff_int: int = int_stat + int(_stat_bonuses.get("int", 0))
        var eff_vit: int = vit + int(_stat_bonuses.get("vit", 0))
        var eff_luck: int = luck + int(_stat_bonuses.get("luck", 0))
        max_hp = StatsFormula.calc_max_hp(hero_level, eff_vit) + data.base_hp \
                        + data.growth_hp_per_level * (hero_level - 1)
        max_mp = StatsFormula.calc_max_mp(hero_level, eff_int) + data.base_mp \
                        + data.growth_mp_per_level * (hero_level - 1)
        melee_power = StatsFormula.calc_melee_power(eff_str, eff_dex, hero_level, bonuses["weapon"])
        magic_power = StatsFormula.calc_magic_power(eff_int, hero_level, bonuses["focus"])
        crit_chance = StatsFormula.calc_crit_chance(eff_luck)
        crit_multiplier = StatsFormula.calc_crit_multiplier()
        walk_speed = StatsFormula.calc_walk_speed(data.base_walk_speed, eff_dex, bonuses["armor_penalty"])
        defences.clear()
        var armor_by_type: Dictionary = bonuses["armor_by_type"]
        for def_type in StatsFormula.ALL_DEF_TYPES:
                defences[def_type] = StatsFormula.calc_defence(
                                def_type, eff_vit, eff_str, hero_level, int(armor_by_type.get(def_type, 0)))
        # P12 (BLOCK 2): перки — множители/прибавки ПОВЕРХ базовых формул
        # (аддитивное стакирование в пределах одного effect.type: два +10% ->
        # ×1.20; решение задокументировано в STATUS). Без перков — тождественно
        # прежним формулам: калибровка P2 (Ervin 14: 256 melee / 183 HP) цела.
        max_hp = int(round(float(max_hp) * (1.0 + perk_sum("hp_pct"))))
        max_mp = int(round(float(max_mp) * (1.0 + perk_sum("mp_pct"))))
        melee_power = int(round(float(melee_power) * (1.0 + perk_sum("damage_pct", "melee"))))
        magic_power = int(round(float(magic_power) * (1.0 + perk_sum("damage_pct", "magic"))))
        crit_chance = minf(crit_chance + perk_sum("crit_add"), 1.0)
        walk_speed = walk_speed * (1.0 + perk_sum("speed_pct"))
        var def_bonus: Dictionary = _perk_defence_bonus()
        for def_type in defences.keys():
                defences[def_type] = int(round(float(defences[def_type]) * (1.0 + float(def_bonus.get(def_type, 0.0)))))


## Бонусы от надетых предметов через Equipment.get_all_bonuses() (P4).
## Заполняет _stat_bonuses для эффективных статов и Inventory.get_weight_limit.
## armor_penalty оставлен 0.0 (решение P4 в STATUS): влияние веса брони на скорость
## отложено до P5/P6, чтобы не смещать walk-units приёмки P2.
func _equipment_bonuses() -> Dictionary:
        var agg := equipment.get_all_bonuses()
        _stat_bonuses = agg["stats"]
        return {
                "weapon": int(agg["melee_bonus"]),
                "focus": int(agg["magic_bonus"]),
                "armor_by_type": agg["defences"],
                "armor_penalty": 0.0,
        }


func get_effective_str() -> int:
        return str + int(_stat_bonuses.get("str", 0))


# ---------- Перки (P12 BLOCK 2) ----------

## Сумма value всех perks с данным effect.type (и stat, если задан).
## Стакирование аддитивное; отсутствие перка -> 0.0 (множитель 1.0).
func perk_sum(effect_type: String, stat: String = "") -> float:
        var total := 0.0
        var table: Dictionary = DB.get_table("perks")
        for pid in perks:
                var perk: Dictionary = table.get(pid, {})
                if perk.is_empty():
                        continue
                var effect: Dictionary = perk.get("effect", {})
                if String(effect.get("type", "")) != effect_type:
                        continue
                if not stat.is_empty() and String(effect.get("stat", "")) != stat:
                        continue
                total += float(effect.get("value", 0.0))
        return total


## Сумма ability_bonus для конкретной способности (brutal_strike -> power_strike).
func perk_sum_for_ability(ability_id: String) -> float:
        var total := 0.0
        var table: Dictionary = DB.get_table("perks")
        for pid in perks:
                var perk: Dictionary = table.get(pid, {})
                if perk.is_empty():
                        continue
                var effect: Dictionary = perk.get("effect", {})
                if String(effect.get("type", "")) == "ability_bonus" \
                                and String(effect.get("target_ability", "")) == ability_id:
                        total += float(effect.get("value", 0.0))
        return total


## defence_pct по типам защиты: effect.def_types (пусто — все типы).
func _perk_defence_bonus() -> Dictionary:
        var out: Dictionary = {}
        var table: Dictionary = DB.get_table("perks")
        for pid in perks:
                var perk: Dictionary = table.get(pid, {})
                if perk.is_empty():
                        continue
                var effect: Dictionary = perk.get("effect", {})
                if String(effect.get("type", "")) != "defence_pct":
                        continue
                var types: Array = effect.get("def_types", [])
                for dt in (types if not types.is_empty() else StatsFormula.ALL_DEF_TYPES):
                        out[dt] = float(out.get(dt, 0.0)) + float(effect.get("value", 0.0))
        return out


## Доступные перки: min_level <= hero_level, prerequisites ⊆ perks, ещё не взят.
## Порядок детерминирован (порядок perks.json), категории — все доступны всем.
func available_perks() -> Array[String]:
        var out: Array[String] = []
        var table: Dictionary = DB.get_table("perks")
        for id in table:
                if perks.has(String(id)):
                        continue
                var perk: Dictionary = table[id]
                if hero_level < int(perk.get("min_level", 2)):
                        continue
                var prereqs_ok := true
                for req in perk.get("prerequisites", []):
                        if not perks.has(String(req)):
                                prereqs_ok = false
                                break
                if prereqs_ok:
                        out.append(String(id))
        return out


## Выбор перка (LevelUpWindow). false — недоступен (уровень/prereq/уже взят/
## неизвестный id); при успехе — perks + recalc_stats + Events.perk_chosen.
func choose_perk(id: String) -> bool:
        if not available_perks().has(id):
                BlackBox.log("perk.choose", {"char": data.id, "perk": id, "ok": false})
                return false
        perks.append(id)
        recalc_stats()
        Events.perk_chosen.emit(data.id, id)
        BlackBox.log("perk.choose", {"char": data.id, "perk": id, "ok": true, "total": perks.size()})
        return true


# ---------- Уровень героя ----------

func xp_to_next() -> int:
        return int(round(XP_BASE * pow(float(hero_level), XP_GROWTH)))


func add_hero_xp(amount: int) -> void:
        if amount <= 0:
                return
        # P12: перк scholar (+% xp) — ко ВСЕМУ hero-XP (решение: источник
        # бонуса не фильтруется по «победы», упрощение задокументировано в STATUS).
        var gained := maxi(1, int(round(float(amount) * (1.0 + perk_sum("xp_bonus")))))
        xp += gained
        Events.xp_gained.emit(data.id, gained)
        while hero_level < MAX_HERO_LEVEL and xp >= xp_to_next():
                xp -= xp_to_next()
                level_up_hero()


func level_up_hero() -> void:
        if hero_level >= MAX_HERO_LEVEL:
                return
        hero_level += 1
        # P12 (BLOCK 1): режим распределения очков — Settings.level_up_mode.
        #   auto (default): рост по growth_cycle как в P2 — калибровка мануала
        #     стр. 9 (Ervin 14: 30/10/18/45/21) сохраняется; окно не показывается.
        #   manual: очки копятся в free_stat_points (growth_cycle НЕ применяется),
        #     игрок распределяет через LevelUpWindow; HP/MP растут по формуле от
        #     lvl (vit/int не меняются — решено, ожидаемо).
        # Смена manual->auto при накопленных очках: НЕ ретроактивна — накопленное
        # распределяется по growth_cycle при СЛЕДУЮЩЕМ level-up (auto_allocate_all
        # внутри auto-ветки), после чего применяются очки нового уровня.
        if _manual_level_up():
                free_stat_points += data.growth_stat_points_per_level
        else:
                if free_stat_points > 0:
                        auto_allocate_all()
                _apply_growth()
        recalc_stats()
        # РЕШЕНИЕ: при получении уровня hp/mp восстанавливаются полностью
        # (упрощение P2; в мануале лечение — через лагерь/зелья, p.10 Camp).
        hp = max_hp
        mp = max_mp
        Events.level_up.emit(data.id, hero_level)


## P12: ручной режим распределения очков (Settings.level_up_mode == "manual").
## Неизвестное/старое значение -> auto (default).
static func _manual_level_up() -> bool:
        return String(Settings.get_value("level_up_mode")) == "manual"


## Детерминированное распределение очков за уровень по growth_cycle шаблона.
func _apply_growth() -> void:
        free_stat_points += data.growth_stat_points_per_level
        _apply_growth_cycle(free_stat_points)


## P12: общий внутренний цикл распределения по growth_cycle (используется
## _apply_growth и auto_allocate_all; _growth_index продолжает цикл).
func _apply_growth_cycle(points: int) -> void:
        var cycle := data.growth_cycle
        if cycle.is_empty():
                return  # некуда тратить — очки копятся в free_stat_points
        for i in range(points):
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


## P12 (BLOCK 1): ручное распределение одного очка (LevelUpWindow [+]).
## false — очков нет или стат неизвестен; при успехе stat += 1 и recalc_stats().
func allocate_point(stat: String) -> bool:
        if not ["str", "dex", "int", "vit", "luck"].has(stat):
                BlackBox.log("level_up.allocate", {"char": data.id, "stat": stat, "ok": false, "reason": "unknown stat"})
                return false
        if free_stat_points <= 0:
                BlackBox.log("level_up.allocate", {"char": data.id, "stat": stat, "ok": false, "reason": "no points"})
                return false
        free_stat_points -= 1
        match stat:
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
        recalc_stats()
        Events.stat_allocated.emit(data.id, stat)
        BlackBox.log("level_up.allocate", {"char": data.id, "stat": stat, "ok": true, "left": free_stat_points})
        return true


## P12: авто-распределение всех накопленных очков по growth_cycle
## (кнопка «Авто» в LevelUpWindow; также ветка auto при смене режима).
func auto_allocate_all() -> void:
        if free_stat_points <= 0:
                return
        _apply_growth_cycle(free_stat_points)
        recalc_stats()


# ---------- Профессии ----------

func add_job_xp(job: String, amount: int) -> void:
        if amount <= 0:
                return
        if job != "mage" and job != "fighter" and job != "archer":
                push_warning("Character.add_job_xp: неизвестная профессия '%s'" % job)
                return
        var job_state: Dictionary = job_mage if job == "mage" \
                        else (job_fighter if job == "fighter" else job_archer)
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


## Текущий ранг Mage (имя из DEFAULT_JOB_RANKS/job_defs — Apprentice..Master).
func mage_rank() -> String:
        return String(job_mage.get("rank", ""))


## P11: ранг профессии лучника.
func archer_rank() -> String:
        return String(job_archer.get("rank", ""))


## P11: ранг по имени профессии; профессия недоступна у героя -> "".
## (abilities.json ссылается на job: fighter|mage|archer|any.)
func job_rank(job: String) -> String:
        if job == "mage":
                return mage_rank()
        if job == "fighter":
                return String(job_fighter.get("rank", ""))
        if job == "archer":
                # Профессия доступна, только если объявлена в job_defs героя.
                if data.job_defs.has("archer"):
                        return archer_rank()
                return ""
        return ""


## P11: доступные способности героя (abilities.json по рангу профессии).
## "any" — доступна всем; job не из job_defs героя — недоступна.
func known_abilities() -> Array[String]:
        var out: Array[String] = []
        for raw in DB.get_table("abilities").values():
                var ab: Dictionary = raw
                var ab_job := String(ab.get("job", "any"))
                if ab_job != "any" and not data.job_defs.has(ab_job):
                        continue
                var min_rank := String(ab.get("min_rank", "Apprentice"))
                var current := "Master" if ab_job == "any" else job_rank(ab_job)
                if current.is_empty():
                        continue
                if SpellData.rank_sufficient(current, min_rank):
                        out.append(String(ab.get("id", "")))
        return out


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


# ---------- Инвентарь и снаряжение (P4) ----------

## Load: вес надетого + вес сумки (формат мануала «Load: 39.9 kg», стр. 11).
func get_total_load() -> float:
        return equipment.get_total_weight() + inventory.get_total_weight()


## Лимит переносимого веса (формула в Inventory.get_weight_limit: 20 + str*1.5).
func get_weight_limit() -> float:
        return Inventory.get_weight_limit(self)


## P13 BLOCK 1: надетый предмет слота (панель «Сравнение» инвентаря);
## null — слот пуст. Equipment.get_equipped возвращает item_id (P4),
## ItemData достаёт из DB.
func get_equipped_in_slot(slot: String) -> ItemData:
        var item_id := equipment.get_equipped(slot)
        if item_id.is_empty():
                return null
        return DB.get_item_data(item_id)


## Добавить в сумку (с weight-гейтом); false — «Инвентарь полон» (вызывающий
## оставляет GroundItem на земле — мануал p.10).
func add_to_inventory(item_id: String, count: int = 1) -> bool:
        var ok := inventory.add_item(item_id, count, self)
        if ok:
                Events.inventory_changed.emit()
        BlackBox.log("inv.add", {"item": item_id, "count": count, "ok": ok, "weight": get_total_load()})
        return ok


## Выбросить из сумки (GroundItem спавнит TestBoot по сигналу UI).
func drop_from_inventory(item_id: String, count: int = 1) -> bool:
        if not inventory.remove_item(item_id, count):
                BlackBox.log("inv.drop", {"item": item_id, "count": count, "ok": false})
                return false
        Events.inventory_changed.emit()
        BlackBox.log("inv.drop", {"item": item_id, "count": count, "ok": true})
        return true


## Надеть предмет из сумки (slot пустой -> preferred_slot: для artifact первый
## свободный из artifact1/artifact2). Двуручное снимает щит автоматически (решение P4).
func equip_from_inventory(item_id: String, slot_arg: String = "") -> bool:
        var item := DB.get_item_data(item_id)
        if item == null:
                push_warning("Character.equip_from_inventory: неизвестный предмет '%s'" % item_id)
                BlackBox.log("equip", {"item": item_id, "slot": slot_arg, "ok": false})
                return false
        if inventory.count_item(item_id) < 1:
                BlackBox.log("equip", {"item": item_id, "slot": slot_arg, "ok": false})
                return false
        if item.soulbound or data.soulbound_items.has(item_id):
                push_warning("Character.equip_from_inventory: '%s' soul-bound — нельзя надеть из инвентаря" % item_id)
                BlackBox.log("equip", {"item": item_id, "slot": slot_arg, "ok": false})
                return false
        var slot := slot_arg if not slot_arg.is_empty() else equipment.preferred_slot(item)
        if not equipment.can_equip(item, slot):
                BlackBox.log("equip", {"item": item_id, "slot": slot, "ok": false})
                return false
        if item.item_type == "weapon" and item.two_handed and not equipment.get_equipped("shield").is_empty():
                var shield_id := equipment.unequip("shield")
                if not shield_id.is_empty():
                        # Щит уже переносился — возврат без weight-гейта (Load не меняется).
                        inventory.add_item(shield_id, 1, null)
        var old_id := equipment.unequip(slot)
        if not old_id.is_empty():
                inventory.add_item(old_id, 1, null)
        if not inventory.remove_item(item_id, 1):
                BlackBox.log("equip", {"item": item_id, "slot": slot, "ok": false})
                return false
        equipment.equip(item_id, slot)
        recalc_stats()
        Events.inventory_changed.emit()
        BlackBox.log("equip", {"item": item_id, "slot": slot, "ok": true})
        return true


## Снять слот в сумку; false — слот пуст или soul-bound (мануал p.11).
func unequip_to_inventory(slot: String) -> bool:
        var item_id := equipment.unequip(slot)
        if item_id.is_empty():
                BlackBox.log("unequip", {"slot": slot, "item": "", "ok": false})
                return false
        # Предмет уже переносился — возврат без weight-гейта (Load не меняется).
        inventory.add_item(item_id, 1, null)
        recalc_stats()
        Events.inventory_changed.emit()
        BlackBox.log("unequip", {"slot": slot, "item": item_id, "ok": true})
        return true


## Использовать предмет (potion/food/water, мануал p.10): лечит/кормит/лечит
## статусы и расходует 1 из стака. Не-расходуемое (в т.ч. зелье без эффекта
## до P6-статусов) — false и предмет не тратится.
func use_item(item_id: String) -> bool:
        var item := DB.get_item_data(item_id)
        if item == null or inventory.count_item(item_id) < 1:
                BlackBox.log("item.use", {"item": item_id, "ok": false})
                return false
        if not item.is_usable():
                BlackBox.log("item.use", {"item": item_id, "ok": false})
                return false
        if item.heal_hp > 0:
                heal(item.heal_hp)
        if item.heal_mp > 0:
                restore_mana(item.heal_mp)
        if item.food_value > 0.0:
                food = minf(food + item.food_value, FOOD_MAX)
        if item.water_value > 0.0:
                water = minf(water + item.water_value, WATER_MAX)
        if not item.cure_statuses.is_empty():
                var kept: Array[Dictionary] = []
                for entry in statuses:
                        if not item.cure_statuses.has(String(entry.get("name", ""))):
                                kept.append(entry)
                statuses = kept
        if not inventory.remove_item(item_id, 1):
                BlackBox.log("item.use", {"item": item_id, "ok": false})
                return false
        Events.inventory_changed.emit()
        BlackBox.log("item.use", {"item": item_id, "ok": true})
        return true


# P13 BLOCK 3: приоритет авто-подкрепления (решение P13, промпт):
# еда — хлеб (+15%) -> сушёное мясо (+35%) -> паёк (+30%); вода — малая фляга
# (+25%) -> полная (+50%) — «сначала маленькое, чтобы не тратить большое».
const AUTO_CONSUME_FOOD_IDS: Array[String] = ["bread", "dried_meat", "trail_ration"]
const AUTO_CONSUME_WATER_IDS: Array[String] = ["waterskin_small", "waterskin_full"]
const AUTO_CONSUME_MAX_ITEMS: int = 3  # защита от бесконечного цикла на шкалу


## P13 BLOCK 3: авто-подкрепление (мануал p.35, критика «непонятно, когда
## есть/пить»). Вызывается из Game.advance_time (после пассивного дренажа)
## для КАЖДОГО живого героя партии (решение P13: все, не только активный).
## Если food (water) < threshold (% шкалы) — ест/пьёт первый доступный
## предмет приоритета, пока шкала не поднимется выше порога (или припасы
## кончатся). Журнал НЕ пишется (спам — решение P13), только BlackBox.
## Возвращает {"consumed": [{item_id, count}], "skipped": [{item_type, reason}]}.
func try_auto_consume(threshold: float) -> Dictionary:
        var consumed: Array[Dictionary] = []
        var skipped: Array[Dictionary] = []
        var guard := 0
        while food < threshold and guard < AUTO_CONSUME_MAX_ITEMS:
                guard += 1
                var food_id := ""
                for fid in AUTO_CONSUME_FOOD_IDS:
                        if inventory.count_item(fid) > 0:
                                food_id = fid
                                break
                if food_id.is_empty():
                        skipped.append({"item_type": "food", "reason": "no_food_items"})
                        break
                if not use_item(food_id):
                        skipped.append({"item_type": "food", "reason": "use_failed"})
                        break
                consumed.append({"item_id": food_id, "count": 1})
                BlackBox.log("auto_consume", {
                        "char_id": data.id, "item_id": food_id, "count": 1,
                        "food_after": food, "water_after": water,
                })
        guard = 0
        while water < threshold and guard < AUTO_CONSUME_MAX_ITEMS:
                guard += 1
                var water_id := ""
                for wid in AUTO_CONSUME_WATER_IDS:
                        if inventory.count_item(wid) > 0:
                                water_id = wid
                                break
                if water_id.is_empty():
                        skipped.append({"item_type": "water", "reason": "no_water_items"})
                        break
                if not use_item(water_id):
                        skipped.append({"item_type": "water", "reason": "use_failed"})
                        break
                consumed.append({"item_id": water_id, "count": 1})
                BlackBox.log("auto_consume", {
                        "char_id": data.id, "item_id": water_id, "count": 1,
                        "food_after": food, "water_after": water,
                })
        return {"consumed": consumed, "skipped": skipped}


# ---------- Заклинания (P7: книга заклинаний, мануал стр. 26-30) ----------

## Проверка возможности каста. in_battle=false добавляет требование
## применимости эффекта вне боя (damage/debuff вне боя не работают).
## Возвращает "" если каст возможен, иначе строку-причину (для UI/тестов).
func cast_blocker(spell_id: String, in_battle: bool = false) -> String:
        var spell := SpellData.from_id(spell_id)
        if spell == null:
                return "unknown spell '%s'" % spell_id
        if not spells_known.has(spell_id):
                return "spell not known"
        if not SpellData.rank_sufficient(mage_rank(), spell.min_mage_rank):
                return "needs %s rank" % spell.min_mage_rank
        if hero_level < spell.min_hero_level:
                return "needs hero level %d" % spell.min_hero_level
        if mp < spell.mana_cost:
                return "not enough mana (%d/%d)" % [mp, spell.mana_cost]
        if not in_battle and not _castable_out_of_battle(spell):
                return "battle only"
        return ""


## Булева обёртка над cast_blocker (контракт промпта 1.3):
## can_cast(spell_id, in_battle) -> bool — ранг/уровень/мана/(вне боя: тип эффекта).
func can_cast(spell_id: String, in_battle: bool = false) -> bool:
        return cast_blocker(spell_id, in_battle).is_empty()


## Каст вне боя (SpellbookWindow). В бою заклинания идут через
## BattleManager._perform_action — этот метод там НЕ вызывается.
## Результат: {ok: bool, reason: String, ...эффекты}.
func cast_spell(spell_id: String, target: Character = null) -> Dictionary:
        var blocker := cast_blocker(spell_id, false)
        if not blocker.is_empty():
                BlackBox.log("spell.cast", {"spell": spell_id, "caster": data.id, "ok": false, "reason": blocker})
                return {"ok": false, "reason": blocker}
        var spell := SpellData.from_id(spell_id)
        var out := {"ok": true, "spell": spell_id}
        match spell.effect_type:
                "heal":
                        var amount := maxi(1, power_of_spell(spell))
                        var before := hp
                        heal(amount)
                        out["heal"] = hp - before
                "buff":
                        apply_buff_status(spell)
                        out["status"] = spell.display_name
                "utility":
                        if spell.target_type == "fallen_ally":
                                var revived := _revive_ally(spell)
                                if revived.is_empty():
                                        # Мана не тратится: цель не найдена (решение P7).
                                        return {"ok": false, "reason": "no fallen ally"}
                                out["revived"] = revived
                        else:
                                return {"ok": false, "reason": "unsupported utility target"}
                _:
                        return {"ok": false, "reason": "battle only"}
        mp -= spell.mana_cost
        add_job_xp("mage", 2)  # каст вне боя тоже учит (manual p.13, упрощение P7)
        Events.spell_cast.emit(spell_id, data.id, "" if target == null else target.data.id)
        BlackBox.log("spell.cast", {"spell": spell_id, "caster": data.id, "ok": true})
        return out


## Урон заклинания вне боя: та же формула множителя, что в бою (BattleFormulas
## .spell_heal_amount для heal — с защитой holy в P6; вне боя защиты нет —
## чистая мощность × множитель кастера).
func power_of_spell(spell: SpellData) -> int:
        return int(round((float(magic_power) * 0.01 + 1.0) * float(spell.power)))


## Бафф вне боя: статус в Character.statuses с флагом until_battle_end —
## живёт до конца СЛЕДУЮЩЕГО боя (решение P7: «до конца боя/до сна»;
## сна (лагерь) на P7 нет — снимается после боя в BattleManager).
func apply_buff_status(spell: SpellData) -> void:
        var entry := {"name": spell.id, "turns": int(spell.extra.get("duration", 3)), "until_battle_end": true}
        if spell.extra.has("stat_bonus"):
                entry["stat_bonus"] = spell.extra["stat_bonus"]
        if spell.extra.has("defence_bonus"):
                entry["defence_bonus"] = float(spell.extra["defence_bonus"])
        if spell.extra.has("defence_penalty"):
                entry["defence_penalty"] = float(spell.extra["defence_penalty"])
        # Тот же бафф — обновляем срок (максимум), не дублируем.
        for existing in statuses:
                if String(existing.get("name", "")) == spell.id:
                        existing["turns"] = maxi(int(existing.get("turns", 0)), entry["turns"])
                        return
        statuses.append(entry)


## Resurrection вне боя: первый павший член партии (hp == 0) поднимается
## с revive_ratio долей max_hp. Возвращает id поднятого или "".
func _revive_ally(spell: SpellData) -> String:
        var ratio := float(spell.extra.get("revive_ratio", 0.5))
        for member in Game.party:
                if member != null and member != self and member.hp <= 0:
                        member.hp = maxi(1, int(round(float(member.max_hp) * ratio)))
                        return member.data.id
        return ""


## Изучение заклинания (требования ранга/уровня; золото проверяет окно NPC).
func learn_spell(spell_id: String) -> bool:
        var spell := SpellData.from_id(spell_id)
        if spell == null:
                push_warning("Character.learn_spell: неизвестное заклинание '%s'" % spell_id)
                return false
        if spells_known.has(spell_id):
                BlackBox.log("spell.learn", {"spell": spell_id, "char": data.id, "ok": false, "reason": "known"})
                return false
        if not spell.is_learnable:
                BlackBox.log("spell.learn", {"spell": spell_id, "char": data.id, "ok": false, "reason": "not learnable"})
                return false
        if not SpellData.rank_sufficient(mage_rank(), spell.min_mage_rank):
                BlackBox.log("spell.learn", {"spell": spell_id, "char": data.id, "ok": false, "reason": "rank"})
                return false
        if hero_level < spell.min_hero_level:
                BlackBox.log("spell.learn", {"spell": spell_id, "char": data.id, "ok": false, "reason": "level"})
                return false
        spells_known.append(spell_id)
        Events.spell_cast.emit(spell_id, data.id, "learn")
        BlackBox.log("spell.learn", {"spell": spell_id, "char": data.id, "ok": true})
        return true


## Вне боя применимы: heal/buff и utility-воскрешение. damage/debuff — только в бою.
func _castable_out_of_battle(spell: SpellData) -> bool:
        return spell.effect_type in ["heal", "buff"] \
                        or (spell.effect_type == "utility" and spell.target_type == "fallen_ally")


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
                "job_archer": job_archer.duplicate(true),
                "inventory": inventory.to_dict(),
                "equipment": equipment.to_dict(),
                "statuses": statuses_copy,
                "spells_known": spells_known.duplicate(),
                "perks": perks.duplicate(),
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
        # P11: job_archer; старые сейвы без ключа — дефолт _make_job (Apprentice,
        # миграция без warning: поле новых боевых способностей, не прогресс).
        var raw_jobs_archer: Variant = d.get("job_archer", {})
        if raw_jobs_archer is Dictionary and not (raw_jobs_archer as Dictionary).is_empty():
                ch.job_archer = raw_jobs_archer
        var raw_equipment: Variant = d.get("equipment", null)
        if raw_equipment is Dictionary:
                # Формат P2/P3 и P4 совпадает (slot -> item_id): старые сейвы читаются как есть.
                ch.equipment = Equipment.from_dict(raw_equipment)
        else:
                missing.append("equipment")  # P1-сейвы: дефолт из starting_equipment
        var raw_inventory: Variant = d.get("inventory", null)
        if raw_inventory is Dictionary:
                ch.inventory = Inventory.from_dict(raw_inventory)
        else:
                # Миграция P1-P3 -> P4 (решение в STATUS): сумка пуста, снаряжение стартовое.
                missing.append("inventory")
                ch.inventory.clear()
        var raw_statuses: Variant = d.get("statuses", [])
        if raw_statuses is Array:
                for entry in raw_statuses:
                        if entry is Dictionary:
                                ch.statuses.append(entry)
        # P7: известные заклинания. Отсутствуют в сейвах P4-P6 — берём шаблон
        # (миграция: одна строка в missing не пишется — это ожидаемый путь).
        var raw_spells_known: Variant = d.get("spells_known", null)
        if raw_spells_known is Array:
                ch.spells_known.clear()
                for entry in raw_spells_known:
                        ch.spells_known.append(String(entry))
        # P12: перки; старые сейвы без ключа — пусто (миграция без warning,
        # как job_archer в P11: поле новых механик выбора, не прогресса).
        var raw_perks: Variant = d.get("perks", [])
        if raw_perks is Array:
                for entry in raw_perks:
                        ch.perks.append(String(entry))
        # Пересчёт всегда по текущим формулам; сохранённые max_* игнорируем намеренно
        # (формулы могут правиться между этапами).
        ch.recalc_stats()
        ch.hp = clampi(int(d.get("hp", ch.max_hp)), 0, ch.max_hp)
        ch.mp = clampi(int(d.get("mp", ch.max_mp)), 0, ch.max_mp)
        if not missing.is_empty():
                push_warning("Character.from_dict: в сейве %s нет полей %s — использованы дефолты" % [ch.data.id, ", ".join(missing)])
        return ch
