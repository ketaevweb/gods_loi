# class_name SpellData — структурированное описание заклинания (P7).
# Источник правды — data/spells.json (мануал стр. 26-30 MAGIC / MAGIC SPELLS);
# SpellData — типизированная обёртка над сырой записью DB.get_spell(id)
# (аналог ItemData для предметов). RefCounted, не Resource: заклинания
# не ассеты, экземпляры живут пока открыт UI/идёт каст.
#
# Школы: fire/ice/poison/death/holy/arcane (arcane добавлена в P7 для
# magic_missile/shield/chain_lightning — «arcane» в таблицах мануала p.26-30
# обозначает общую магию, у врагов из enemies.json не встречается).
# Эффекты: damage / heal / buff / debuff / utility.
# Цели: single / self / all_allies / all_enemies / fallen_ally (resurrection).
class_name SpellData
extends RefCounted

const SCHOOLS: Array[String] = ["fire", "ice", "poison", "death", "holy", "arcane"]
const EFFECT_TYPES: Array[String] = ["damage", "heal", "buff", "debuff", "utility"]
const TARGET_TYPES: Array[String] = ["single", "self", "all_allies", "all_enemies", "fallen_ally"]
const RANGE_TYPES: Array[String] = ["self", "melee", "any"]
# Лестница рангов Mage (мануал p.13: Neophyte → ...; наши имена — из characters.json
# job_defs, они же в Character.DEFAULT_JOB_RANKS). "" = без требования ранга.
const RANK_ORDER: Array[String] = ["", "Apprentice", "Adept", "Expert", "Master"]

var id: String = ""
var display_name: String = ""
var description: String = ""
var school: String = "arcane"
var effect_type: String = "damage"
var mana_cost: int = 0
var power: int = 0
var target_type: String = "single"
var range_type: String = "any"
var min_mage_rank: String = ""
var min_hero_level: int = 0
var is_learnable: bool = false
var is_starter: bool = false
var learn_price: int = 0            # цена изучения у Magister Orlof (0 — не продаётся)
var icon_path: String = ""
var model_color: Color = Color(0.6, 0.6, 0.85)  # цвет VFX-плейсхолдера
var extra: Dictionary = {}          # длительность/бонусы статусов, revive_ratio и т. п.
var status: Dictionary = {}         # {"name", "chance", "turns"} — шанс статуса при попадании


## Сырая запись spells.json -> SpellData. Допустимые школы/эффекты не валидируются
## здесь (это делает check_p7.py); неизвестные поля игнорируются.
static func from_dict(d: Dictionary) -> SpellData:
        var s := SpellData.new()
        s.id = String(d.get("id", ""))
        s.display_name = String(d.get("display_name", s.id))
        s.description = String(d.get("description", ""))
        s.school = String(d.get("school", "arcane"))
        s.effect_type = String(d.get("effect_type", "damage"))
        s.mana_cost = int(d.get("mana_cost", 0))
        s.power = int(d.get("power", 0))
        # Ключ "target" сохранён с P6 (BattleFormulas.spell_attack читает сырую
        # запись); target_type — типизированный дубль в SpellData.
        s.target_type = String(d.get("target", d.get("target_type", "single")))
        s.range_type = String(d.get("range", "any"))
        s.min_mage_rank = String(d.get("min_mage_rank", ""))
        s.min_hero_level = int(d.get("min_hero_level", 0))
        s.is_learnable = bool(d.get("is_learnable", false))
        s.is_starter = bool(d.get("is_starter", false))
        s.learn_price = int(d.get("learn_price", 0))
        s.icon_path = String(d.get("icon_path", ""))
        s.model_color = Color.from_string(String(d.get("model_color", "")), s.model_color)
        var raw_extra: Variant = d.get("extra", {})
        if raw_extra is Dictionary:
                s.extra = raw_extra
        var raw_status: Variant = d.get("status", {})
        if raw_status is Dictionary:
                s.status = raw_status
        return s


static func from_id(spell_id: String) -> SpellData:
        var raw := DB.get_spell(spell_id)
        if raw.is_empty():
                return null
        return SpellData.from_dict(raw)


func to_dict() -> Dictionary:
        return {
                "id": id,
                "display_name": display_name,
                "description": description,
                "school": school,
                "effect_type": effect_type,
                "mana_cost": mana_cost,
                "power": power,
                "target": target_type,
                "range": range_type,
                "min_mage_rank": min_mage_rank,
                "min_hero_level": min_hero_level,
                "is_learnable": is_learnable,
                "is_starter": is_starter,
                "learn_price": learn_price,
                "icon_path": icon_path,
                "model_color": model_color.to_html(false),
                "extra": extra.duplicate(true),
                "status": status.duplicate(true),
        }


## Ранг Mage достаточен? "" в min_mage_rank — требование нет; неизвестный ранг
## героя считается пустым (Apprentice даёт порог xp 0 — всегда есть).
static func rank_sufficient(hero_rank: String, required_rank: String) -> bool:
        if required_rank.is_empty():
                return true
        var hero_idx := RANK_ORDER.find(hero_rank)
        var req_idx := RANK_ORDER.find(required_rank)
        if hero_idx < 0:
                # Неизвестный ранг героя трактуем как Apprentice (все герои имеют
                # mage-порог xp 0 -> как минимум Apprentice; P7-решение).
                hero_idx = RANK_ORDER.find("Apprentice")
        if req_idx < 0:
                return true  # неизвестный требуемый ранг не блокирует (check_p7 валидирует данные)
        return hero_idx >= req_idx


## Человекочитаемое описание эффекта для окон (Spellbook/Learn). P10: Loc.t.
func effect_text() -> String:
        match effect_type:
                "damage":
                        return Loc.t("damage %d (%s)") % [power, Loc.t(school)]
                "heal":
                        return Loc.t("heal %d") % power
                "buff":
                        if extra.has("stat_bonus"):
                                return Loc.t("buff %s for %d rounds") % [
                                                Loc.t(String(STAT_LABELS_RU.get(String(extra.get("stat_bonus")), String(extra.get("stat_bonus"))))), int(extra.get("duration", 0))]
                        return Loc.t("buff +50% defences for %d rounds") % int(extra.get("duration", 0))
                "debuff":
                        return Loc.t("debuff -%d%% defences for %d rounds") % [
                                        roundi(float(extra.get("defence_penalty", 0.0)) * 100.0),
                                        int(extra.get("duration", 0))]
                "utility":
                        if target_type == "fallen_ally":
                                return Loc.t("revive fallen ally (%d%% HP)") % roundi(
                                                float(extra.get("revive_ratio", 0.5)) * 100.0)
                        return Loc.t("utility")
                _:
                        return effect_type


# P10: подписи статов баффов (значения — английские литералы для Loc.t).
const STAT_LABELS_RU: Dictionary = {
        "str": "Str", "dex": "Dex", "int": "Int", "vit": "Vit", "luck": "Luck",
}


## P10: локализованное имя (Loc.d; en -> канон из spells.json).
func loc_name() -> String:
        return Loc.d("spells", id, "display_name", display_name)


## P10: локализованное описание.
func loc_description() -> String:
        return Loc.d("spells", id, "description", description)
