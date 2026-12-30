# class_name BattleFormulas — ЧИСТЫЕ формулы боя (P6), аналог StatsFormula для боя.
# Все функции детерминированы: rng передаётся аргументом (правило детерминизма
# P4.6 — только Game.rng; здесь НИКАКИХ randf() — проверяется check_rand.py).
#
# РЕШЕНИЯ P6 (зафиксированы в docs/STATUS.md, раздел «Формулы»):
# 1. hit_chance = 0.75 + (attacker_dex - defender_dex) * 0.01, clamp [0.5 .. 0.95].
#    Промах = 0 урона. Магия НЕ промахивается (hit roll 1.0 — решение по умолчанию,
#    в мануале точной формулы промаха магии нет).
# 2. physical_damage = max(1, round(melee_power * weapon_coeff - defence
#    + rng.randf_range(-0.1, 0.1) * melee_power * weapon_coeff)).
#    Минимум 1 урона — «нет бессмертных» (промпт 2.5).
# 3. weapon_coeff = 1.0 + (min + max) / 100.0 из ItemData.weapon_damage;
#    без оружия (рукопашная) = 0.6.
# 4. crit: если rng.randf() < crit_chance → damage = round(damage * 1.5).
#    Множитель 1.5 — константа (стр. 9 мануала, StatsFormula.CRIT_MULTIPLIER).
# 5. spell_damage: spell.power — АБСОЛЮТНЫЙ урон в масштабе 100 (решение промпта:
#    «spell.power — absolute damage, не %, легче калибровать»), масштабируется
#    силой кастера: damage = max(1, round((magic_power * 0.01 + 1.0) * power
#    - defence(school))). Слабый клирик (magic 45) → ×1.45, маг lvl 14 (156) → ×2.56.
#    Прямой вариант «magic_power * power / 100» давал бы клирику 13 урона —
#    отклонение зафиксировано в STATUS (раздел Решения).
# 6. Задний ряд: melee-атака не-bow/staff оружием — штраф −50% урона (решение
#    вместо полного запрета — промпт допускал оба варианта). bow/staff и магия
#    бьют из заднего ряда без штрафа.
# 7. Defend: защиты цели ×1.5 (оба типа урона) до начала её следующего хода.
class_name BattleFormulas
extends RefCounted

const HIT_BASE: float = 0.75
const HIT_PER_DEX: float = 0.01
const HIT_MIN: float = 0.5
const HIT_MAX: float = 0.95
const UNARMED_COEFF: float = 0.6
const BACK_ROW_MELEE_PENALTY: float = 0.5
const DEFEND_DEFENCE_MULT: float = 1.5
const FLEE_BASE: float = 0.5
const FLEE_PER_DEX: float = 0.02
const FLEE_MIN: float = 0.25
const FLEE_MAX: float = 0.95
const MAGIC_MULT_PER_POWER: float = 0.01  # +1% урона заклинания за 1 magic_power

# damage_type оружия по подтипу (промпт 2.5: sword→pierce, axe/mace→crush...).
# ОТКЛОНЕНИЕ от промпта: staff → crush (а не «magic»): среди 7 защит
# StatsFormula нет типа «magic», а staff в рукопашной — это удар дробящий.
# Магический вклад staff'а (weapon_bonus_magic) уже учтён в magic_power.
const DAMAGE_TYPE_BY_SUBTYPE: Dictionary = {
        "dagger": "pierce",
        "sword": "pierce",
        "bow": "pierce",
        "axe": "crush",
        "mace": "crush",
        "staff": "crush",
        "": "crush",  # рукопашная
}

# Оружие, которое бьёт из заднего ряда без штрафа (типовое правило формаций,
# стр. 14 мануала; точной формулы в доступной выжимке нет — решение P6).
const BACK_ROW_SAFE_SUBTYPES: Array[String] = ["bow", "staff"]

# Школы магии spells.json (проверка данных check_p6.py).
const VALID_SCHOOLS: Array[String] = ["fire", "poison", "ice", "death", "holy"]


## Шанс попадания физической атакой (промпт 2.5, решение 1 выше).
## P11 (BLOCK 4): back-row dodge — стрелок против цели во ВТОРОМ ряду, когда
## её передний ряд жив, получает -0.15 (прикрытие). Evasion-статус — отдельно
## -0.30 (см. combat modifiers). Clamp [0.2, 0.95] сохранён.
static func hit_chance(attacker_dex: int, defender_dex: int) -> float:
        return clampf(HIT_BASE + float(attacker_dex - defender_dex) * HIT_PER_DEX, HIT_MIN, HIT_MAX)


## P11: шанс попадания с учётом позиционирования и уклонения.
## attacker_is_archer — стрелковая атака (bows); target_row — ряд цели (0/1);
## target_has_front_cover — у цели есть живой союзник в переднем ряду;
## target_has_evasion — статус evasion на цели.
## P12: defender_dodge_bonus — перк dodge_master цели (+0.10 к штрафу стрелка
## по back-row dodge: -0.15 -> -0.25; опциональный параметр — старые вызовы
## без него работают как прежде).
static func hit_chance_tactical(attacker_dex: int, defender_dex: int,
                attacker_is_archer: bool, target_row: int,
                target_has_front_cover: bool, target_has_evasion: bool,
                defender_dodge_bonus: float = 0.0) -> float:
        var chance := hit_chance(attacker_dex, defender_dex)
        if attacker_is_archer and target_row == 1 and target_has_front_cover:
                chance -= 0.15 + defender_dodge_bonus
        if target_has_evasion:
                chance -= 0.30
        return clampf(chance, 0.2, 0.95)


## Коэффициент оружия: 1.0 + (min+max)/100; рукопашная (weapon == null или
## не weapon) → UNARMED_COEFF. Пример: sword_rusty (3+6) → 1.09.
static func weapon_coefficient(weapon: ItemData) -> float:
        if weapon == null or weapon.item_type != "weapon" or weapon.weapon_damage.is_empty():
                return UNARMED_COEFF
        var min_d := int(weapon.weapon_damage.get("min", 0))
        var max_d := int(weapon.weapon_damage.get("max", 0))
        return 1.0 + float(min_d + max_d) / 100.0


## Тип урона оружия по подтипу (неизвестный подтип → crush).
static func damage_type_for(weapon: ItemData) -> String:
        var subtype := ""
        if weapon != null and weapon.item_type == "weapon":
                subtype = weapon.weapon_subtype
        return String(DAMAGE_TYPE_BY_SUBTYPE.get(subtype, "crush"))


## Оружие в руке персонажа (Character) или null (рукопашная).
static func weapon_of(character: Character) -> ItemData:
        var weapon_id := character.equipment.get_equipped("weapon")
        if weapon_id.is_empty():
                return null
        return DB.get_item_data(weapon_id)


## Эффективная защита цели с учётом Defend (решение 7: ×1.5).
static func effective_defence(defender: BattleCombatant, damage_type: String) -> int:
        var base := defender.get_defence(damage_type)
        if defender.has_status("defending"):
                return int(round(float(base) * DEFEND_DEFENCE_MULT))
        return base


## Физическая атака. Возвращает {damage: int, crit: bool, miss: bool}.
## Оружие отсутствует: у ПЕРСОНАЖА рукопашная coeff UNARMED_COEFF (0.6);
## у ВРАГА melee_power уже его атака — coeff 1.0 (пример промпта: rat melee 8
## vs Ervin def 298 → max(1, round(8 − 298)) = 1).
## Задний ряд (row=1) с не-bow/staff оружием — штраф BACK_ROW_MELEE_PENALTY.
static func physical_attack(rng: RandomNumberGenerator, attacker: BattleCombatant,
                defender: BattleCombatant, weapon: ItemData,
                defender_has_front_cover: bool = false) -> Dictionary:
        var roll := rng.randf()
        # P11 (BLOCK 4): тактический шанс — back-row dodge для стрелков (цель во
        # 2-м ряду при живом прикрытии в 1-м), evasion-статус цели (-0.30).
        var attacker_is_archer := weapon != null and weapon.weapon_subtype == "bow"
        # P12: перк dodge_master ЦЕЛИ — усиленный back-row dodge (see optional param).
        var dodge_bonus := 0.0
        if defender.character != null:
                dodge_bonus = defender.character.perk_sum("back_row_dodge_add")
        var chance := hit_chance_tactical(attacker.get_dex(), defender.get_dex(),
                        attacker_is_archer, defender.row, defender_has_front_cover,
                        defender.has_evasion(), dodge_bonus)
        if roll >= chance:
                return {"damage": 0, "crit": false, "miss": true}
        var coeff := weapon_coefficient(weapon)
        if weapon == null and attacker.enemy_data != null:
                coeff = 1.0
        var base := float(attacker.get_melee_power()) * coeff
        if attacker.row == 1 and not _is_back_row_safe(weapon):
                base *= BACK_ROW_MELEE_PENALTY
        # P12: перк precise_shot АТАКУЮЩЕГО — bow-атаки × (1 + %) (решение:
        # «ranged» = bow; staff остаётся магическим дробящим, задокументировано).
        if attacker_is_archer and attacker.character != null:
                base *= (1.0 + attacker.character.perk_sum("damage_pct", "ranged"))
        var damage_type := damage_type_for(weapon)
        var defence := float(effective_defence(defender, damage_type))
        var damage := maxf(1.0, roundf(base - defence + rng.randf_range(-0.1, 0.1) * base))
        var crit := rng.randf() < attacker.get_crit_chance()
        if crit:
                damage = roundf(damage * attacker.get_crit_multiplier())
        return {"damage": int(damage), "crit": crit, "miss": false}


## Магия (spell: Dictionary из spells.json). Не промахивается, без крита.
## Формула — решение 5 в шапке файла. Школа spell["school"] определяет защиту.
static func spell_attack(caster: BattleCombatant, defender: BattleCombatant,
                spell: Dictionary) -> Dictionary:
        var power := float(spell.get("power", 0))
        var magic_mult := float(caster.get_magic_power()) * MAGIC_MULT_PER_POWER + 1.0
        var school := String(spell.get("school", "fire"))
        var defence := float(effective_defence(defender, school))
        var damage := maxf(1.0, roundf(magic_mult * power - defence))
        return {"damage": int(damage), "crit": false, "miss": false, "school": school}


## Лечение заклинанием: power как абсолютные HP (защиты лечению не мешают).
static func spell_heal_amount(caster: BattleCombatant, spell: Dictionary) -> int:
        var power := float(spell.get("power", 0))
        var magic_mult := float(caster.get_magic_power()) * MAGIC_MULT_PER_POWER + 1.0
        return int(round(magic_mult * power))


## Шанс побега: 0.5 + (actor_dex - max_enemy_dex)*0.02, clamp [0.25 .. 0.95]
## (решение промпта: «roll по Dex vs врага»; против самого быстрого врага).
static func flee_chance(actor_dex: int, enemy_dexes: Array[int]) -> float:
        var fastest := 0
        for d in enemy_dexes:
                fastest = maxi(fastest, d)
        return clampf(FLEE_BASE + float(actor_dex - fastest) * FLEE_PER_DEX, FLEE_MIN, FLEE_MAX)


## Проверка побега через rng (rng = Game.rng — детерминизм).
static func flee_roll(rng: RandomNumberGenerator, actor_dex: int, enemy_dexes: Array[int]) -> bool:
        return rng.randf() < flee_chance(actor_dex, enemy_dexes)


## Difficulty-множители (промпт 2.4): применяются ТОЛЬКО к базовым статам врага
## при спавне (не к формулам урона — калибровка BALANCE.md остаётся валидной).
## 0 Easy ×0.7, 1 Normal ×1.0, 2 Hard ×1.3; округление ВНИЗ (floor).
static func difficulty_mult(difficulty: int) -> float:
        match clampi(difficulty, 0, 2):
                0:
                        return 0.7
                2:
                        return 1.3
                _:
                        return 1.0


static func scale_by_difficulty(value: int, difficulty: int) -> int:
        return int(floor(float(value) * difficulty_mult(difficulty)))


static func _is_back_row_safe(weapon: ItemData) -> bool:
        if weapon == null:
                return false  # рукопашная из заднего ряда — со штрафом
        return BACK_ROW_SAFE_SUBTYPES.has(weapon.weapon_subtype)
