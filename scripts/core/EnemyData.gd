# class_name EnemyData — описание врага (P6, Resource).
# Источник данных — res://data/enemies.json (массив записей, DB индексирует по "id").
# Роли (Block 3 промпта): melee / archer / caster / boss — на них смотрит EnemyAI.
# defences — те же 7 ключей, что в StatsFormula.ALL_DEF_TYPES
# (pierce/crush/fire/poison/ice/death/holy); отсутствующий ключ = 0.
# Лор: mortagorn_cleric — клирик Мортаргорна с кристаллами смерти (мануал стр. 11):
# death-защита 80 — «neither magical nor physical protection was effective»,
# у обычных юнитов death-защиты нет — урон Death-магии по ним проходит полностью.
# model_color/model_size — плейсхолдер-модель (правило 5 проекта, как ItemData).
# Мана врага: caster'ы тратят mp на заклинания (spells.json), не-caster'ы — mp=0.
class_name EnemyData
extends Resource

# Допустимые роли (фиксация P6; расширяется только через правку списка).
const VALID_ROLES: Array[String] = ["melee", "archer", "caster", "boss"]


var id: String = ""
var display_name: String = ""
var description: String = ""
var role: String = "melee"
var max_hp: int = 1
var max_mp: int = 0
var str: int = 5          # внимание: затеняет str() — внутри класса String(...) только
var dex: int = 5
var int_stat: int = 5
var vit: int = 5
var luck: int = 5
var melee_power: int = 0
var magic_power: int = 0
var defences: Dictionary = {}          # {"pierce": 0, ...} — до 7 ключей
var crit_chance: float = 0.10
var crit_multiplier: float = 1.50
var initiative: int = 0                # база; итоговая очередь = dex + initiative
var xp_reward: int = 0
var job_xp_reward: Dictionary = {}     # {"fighter": X, "mage": Y} — при победе
var gold_reward_min: int = 0
var gold_reward_max: int = 0
var loot_table: Array[Dictionary] = [] # [{"item_id", "chance" 0..1, "min", "max"}]
var spells: Array[String] = []         # id из spells.json (caster), не-caster — пусто
var model_color: Color = Color(0.45, 0.25, 0.2)
var model_size: Vector3 = Vector3(0.6, 0.4, 0.9)


static func from_dict(d: Dictionary) -> EnemyData:
        var e := EnemyData.new()
        e.id = String(d.get("id", ""))
        e.display_name = String(d.get("display_name", e.id))
        e.description = String(d.get("description", ""))
        var raw_role := String(d.get("role", "melee"))
        e.role = raw_role if VALID_ROLES.has(raw_role) else "melee"
        e.max_hp = maxi(int(d.get("max_hp", 1)), 1)
        e.max_mp = maxi(int(d.get("max_mp", 0)), 0)
        e.str = int(d.get("str", 5))
        e.dex = int(d.get("dex", 5))
        e.int_stat = int(d.get("int_stat", 5))
        e.vit = int(d.get("vit", 5))
        e.luck = int(d.get("luck", 5))
        e.melee_power = maxi(int(d.get("melee_power", 0)), 0)
        e.magic_power = maxi(int(d.get("magic_power", 0)), 0)
        var raw_def: Variant = d.get("defences", {})
        if raw_def is Dictionary:
                for key in raw_def:
                        # Ключи вне 7 защит игнорируются с warning (опечатка в данных).
                        if not StatsFormula.ALL_DEF_TYPES.has(String(key)):
                                push_warning("EnemyData '%s': неизвестная защита '%s' — пропущена" % [e.id, String(key)])
                                continue
                        e.defences[String(key)] = maxi(int(raw_def[key]), 0)
        e.crit_chance = clampf(float(d.get("crit_chance", 0.10)), 0.0, 1.0)
        e.crit_multiplier = maxf(float(d.get("crit_multiplier", 1.50)), 1.0)
        e.initiative = int(d.get("initiative", 0))
        e.xp_reward = maxi(int(d.get("xp_reward", 0)), 0)
        var raw_job: Variant = d.get("job_xp_reward", {})
        if raw_job is Dictionary:
                for key in raw_job:
                        e.job_xp_reward[String(key)] = maxi(int(raw_job[key]), 0)
        e.gold_reward_min = maxi(int(d.get("gold_reward_min", 0)), 0)
        e.gold_reward_max = maxi(int(d.get("gold_reward_max", 0)), 0)
        if e.gold_reward_max < e.gold_reward_min:
                e.gold_reward_max = e.gold_reward_min
        var raw_loot: Variant = d.get("loot_table", [])
        if raw_loot is Array:
                for entry in raw_loot:
                        if entry is Dictionary:
                                e.loot_table.append({
                                        "item_id": String(entry.get("item_id", "")),
                                        "chance": clampf(float(entry.get("chance", 0.0)), 0.0, 1.0),
                                        "min": maxi(int(entry.get("min", 1)), 1),
                                        "max": maxi(int(entry.get("max", 1)), 1),
                                })
        var raw_spells: Variant = d.get("spells", [])
        if raw_spells is Array:
                for entry in raw_spells:
                        e.spells.append(String(entry))
        e.model_color = Color.from_string(String(d.get("model_color", "")), e.model_color)
        var raw_size: Variant = d.get("model_size", null)
        if raw_size is Array and (raw_size as Array).size() >= 3:
                e.model_size = Vector3(float(raw_size[0]), float(raw_size[1]), float(raw_size[2]))
        return e


func to_dict() -> Dictionary:
        var def_copy: Dictionary = {}
        for key in defences:
                def_copy[String(key)] = int(defences[key])
        var loot_copy: Array = []
        for entry in loot_table:
                loot_copy.append(entry.duplicate(true))
        return {
                "id": id,
                "display_name": display_name,
                "description": description,
                "role": role,
                "max_hp": max_hp,
                "max_mp": max_mp,
                "str": str,
                "dex": dex,
                "int_stat": int_stat,
                "vit": vit,
                "luck": luck,
                "melee_power": melee_power,
                "magic_power": magic_power,
                "defences": def_copy,
                "crit_chance": crit_chance,
                "crit_multiplier": crit_multiplier,
                "initiative": initiative,
                "xp_reward": xp_reward,
                "job_xp_reward": job_xp_reward.duplicate(true),
                "gold_reward_min": gold_reward_min,
                "gold_reward_max": gold_reward_max,
                "loot_table": loot_copy,
                "spells": spells.duplicate(),
                "model_color": model_color.to_html(true),
                "model_size": [model_size.x, model_size.y, model_size.z],
        }


## Итоговая инициатива для очереди ходов: dex + база (различает виды, промпт 1.1).
func total_initiative() -> int:
        return dex + initiative


## P10: локализованное имя (Loc.d; en -> канон из enemies.json).
func loc_name() -> String:
        return Loc.d("enemies", id, "display_name", display_name)


## P10: локализованное описание.
func loc_description() -> String:
        return Loc.d("enemies", id, "description", description)
