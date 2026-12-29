# Данные персонажа — неизменяемый «шаблон» героя (class_name CharacterData).
# Загружается из res://data/characters.json через CharacterData.from_dict(dict).
# Обычный класс (не autoload), уникальный class_name — правило 3 проекта.
class_name CharacterData
extends Resource

var id: String = ""
var display_name: String = ""
var role: String = ""

# Базовые статы уровня 1 (мануал, p.12: str/dex/int/vit/luck).
var base_str: int = 10
var base_dex: int = 10
var base_int: int = 10
var base_vit: int = 10
var base_luck: int = 10

# Плоские бонусы поверх формул StatsFormula. На P2 у всех 0, чтобы не ломать
# калибровку по скриншоту мануала (стр. 9, Ervin lvl 14).
var base_hp: int = 0
var base_mp: int = 0
var base_walk_speed: float = 5.0

# Прибавка за уровень ПОВЕРХ формулы. На P2 у всех 0: HP/MP растут через
# vit/int в StatsFormula. Поля оставлены как точка расширения (предметы/таланты).
var growth_hp_per_level: int = 0
var growth_mp_per_level: int = 0

# Сколько очков статов даёт уровень и как они распределяются.
# Решение P2: 1 очко за уровень, распределяется детерминированно по growth_cycle.
# Мануал p.12 описывает ручное распределение «free points» — UI инвестиций
# появится позже; auto-cycle — временная замена, а set_stats_for_test даёт
# точные статы для проверки калибровки.
var growth_stat_points_per_level: int = 1
var growth_cycle: Array[String] = []

# Профессии: job -> {rank_thresholds, rank_names, start_xp, xp_sources}.
# Решение P2: ранг = старший порог xp (упрощение промпта); в мануале p.13
# уровни профессий покупаются у мастеров — торговля/мастера будут позже.
var job_defs: Dictionary = {}

# Слоты снаряжения: slot -> item_id (с P4 валидируются через DB.get_item_data).
var starting_equipment: Dictionary = {}
# Стартовая сумка: [{"id": "bread", "count": 3}, ...] (решение P4 — см. STATUS).
var starting_inventory: Array[Dictionary] = []
# Нельзя снять/перенести (мануал, p.11 Equipment: soul-bounded).
var soulbound_items: Array[String] = []

# P6: ряд в бою (0 = front, 1 = back). Решение промпта 3.2: warriors/archers
# front, mage — back; задаётся в characters.json, читает BattleManager.
var default_row: int = 0
# P7: заклинания, известные персонажу (id из spells.json). Миграция P6->P7:
# ключ characters.json переименован "spells" -> "spells_known"; from_dict читает
# ОБА ключа (старые данные/фикстуры не ломаются). Стартовые книги (решение P7):
# Lyra — magic_missile/fire_bolt/ice_shard/heal, Vivien — magic_missile;
# Ervin/Kael начинают без магии и учатся у Magister Orlof.
var spells_known: Array[String] = []

# Портрет/модель: пути проверяются через Assets.exists(); отсутствующий
# ассет -> цветной квадрат-заглушка (portrait_color), правило 5 проекта.
var portrait_path: String = ""
var portrait_color: Color = Color(0.3, 0.4, 0.55)
var model_path: String = ""


static func from_dict(d: Dictionary) -> CharacterData:
        var cd := CharacterData.new()
        cd.id = String(d.get("id", ""))
        cd.display_name = String(d.get("display_name", cd.id))
        cd.role = String(d.get("role", ""))
        cd.base_str = int(d.get("base_str", 10))
        cd.base_dex = int(d.get("base_dex", 10))
        cd.base_int = int(d.get("base_int", 10))
        cd.base_vit = int(d.get("base_vit", 10))
        cd.base_luck = int(d.get("base_luck", 10))
        cd.base_hp = int(d.get("base_hp", 0))
        cd.base_mp = int(d.get("base_mp", 0))
        cd.base_walk_speed = float(d.get("base_walk_speed", 5.0))
        cd.growth_hp_per_level = int(d.get("growth_hp_per_level", 0))
        cd.growth_mp_per_level = int(d.get("growth_mp_per_level", 0))
        cd.growth_stat_points_per_level = maxi(int(d.get("growth_stat_points_per_level", 1)), 0)

        var raw_cycle: Variant = d.get("growth_cycle", [])
        if raw_cycle is Array:
                for entry in raw_cycle:
                        cd.growth_cycle.append(String(entry))

        var raw_jobs: Variant = d.get("job_defs", {})
        if raw_jobs is Dictionary:
                cd.job_defs = raw_jobs

        var raw_equipment: Variant = d.get("starting_equipment", {})
        if raw_equipment is Dictionary:
                cd.starting_equipment = raw_equipment

        var raw_starting_inv: Variant = d.get("starting_inventory", [])
        if raw_starting_inv is Array:
                for entry in raw_starting_inv:
                        if entry is Dictionary:
                                cd.starting_inventory.append({
                                        "id": String(entry.get("id", "")),
                                        "count": maxi(int(entry.get("count", 1)), 1),
                                })

        var raw_soulbound: Variant = d.get("soulbound_items", [])
        if raw_soulbound is Array:
                for entry in raw_soulbound:
                        cd.soulbound_items.append(String(entry))

        cd.default_row = clampi(int(d.get("default_row", 0)), 0, 1)
        # P7: spells_known (новый ключ) или spells (миграция P6-записей).
        var raw_spells: Variant = d.get("spells_known", d.get("spells", []))
        if raw_spells is Array:
                for entry in raw_spells:
                        cd.spells_known.append(String(entry))

        cd.portrait_path = String(d.get("portrait_path", ""))
        # Некорректная строка цвета -> fallback-цвет (Color.from_string не падает).
        cd.portrait_color = Color.from_string(String(d.get("portrait_color", "")), cd.portrait_color)
        cd.model_path = String(d.get("model_path", ""))
        return cd


func to_dict() -> Dictionary:
        return {
                "id": id,
                "display_name": display_name,
                "role": role,
                "base_str": base_str,
                "base_dex": base_dex,
                "base_int": base_int,
                "base_vit": base_vit,
                "base_luck": base_luck,
                "base_hp": base_hp,
                "base_mp": base_mp,
                "base_walk_speed": base_walk_speed,
                "growth_hp_per_level": growth_hp_per_level,
                "growth_mp_per_level": growth_mp_per_level,
                "growth_stat_points_per_level": growth_stat_points_per_level,
                "growth_cycle": growth_cycle.duplicate(),
                "job_defs": job_defs.duplicate(true),
                "starting_equipment": starting_equipment.duplicate(true),
                "starting_inventory": starting_inventory.duplicate(true),
                "soulbound_items": soulbound_items.duplicate(),
                "default_row": default_row,
                "spells_known": spells_known.duplicate(),
                "portrait_path": portrait_path,
                "portrait_color": portrait_color.to_html(true),
                "model_path": model_path,
        }


## P10: локализованное имя героя (Loc.d; en -> канон из characters.json).
func loc_name() -> String:
        return Loc.d("characters", id, "display_name", display_name)
