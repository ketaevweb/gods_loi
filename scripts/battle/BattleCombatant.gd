# class_name BattleCombatant — участник боя (P6): обёртка над Character
# (партия) или EnemyData (враги). RefCounted — живёт столько же, сколько бой,
# ссылки не протекают в мир (промпт 2.1).
#
# Состояние боя (current_hp/current_mp) хранится ЗДЕСЬ, а не в Character:
# Character.hp/mp синхронизируются обратно только на battle_ended (решение P6 —
# посреди боя герой «на поле», автосейв в это время невозможен; Stats-окно
# в бою не открывается). После победы hp==0 → 1 (решение в STATUS).
class_name BattleCombatant
extends RefCounted

var source_id: String = ""             # id Character'а или id врага + "#N"
var display_name: String = ""
var is_player_side: bool = false
var character: Character = null        # если is_player_side
var enemy_data: EnemyData = null       # если враг
var enemy_index: int = 0               # номер врага в группе (для source_id)

var current_hp: int = 1
var current_mp: int = 0
var current_melee_power: int = 0
var current_magic_power: int = 0
var current_defences: Dictionary = {}

# P11: профессиональные способности — список id (abilities.json) и счётчики
# кулдаунов {ability_id: ходов до готовности, 0 = готово}.
var abilities: Array[String] = []
var ability_cooldowns: Dictionary = {}
var current_crit_chance: float = 0.10
var current_crit_multiplier: float = 1.5
var current_initiative: int = 0
var row: int = 0                       # 0 = front, 1 = back
var alive: bool = true
var statuses: Array[Dictionary] = []   # [{"name": "poisoned"/"burning"/"defending", "turns": n}]
var damage_dealt: int = 0              # статистика для BalanceSimulator
var damage_taken: int = 0


## Игрок: статы берутся из Character (recalc_stats уже учёл экипировку).
## P7: баффы, наложенные ВНЕ боя (bless/shield из SpellbookWindow) едут в
## Character.statuses с флагом until_battle_end — копируем их в бой, тик
## раундов их погасит как обычные статусы.
static func from_character(ch: Character, battle_row: int) -> BattleCombatant:
        var c := BattleCombatant.new()
        c.source_id = ch.data.id
        # P10: имя боевого юнита локализуется ПРИ СОЗДАНИИ — внутри боя все
        # ссылки (лог, поиск модели по имени) консистентны, сейв бой не трогает.
        c.display_name = ch.data.loc_name()
        # P11: профессиональные способности героя (abilities.json по рангам).
        c.abilities = ch.known_abilities()
        c.is_player_side = true
        c.character = ch
        c.row = battle_row
        c.current_hp = ch.hp
        c.current_mp = ch.mp
        c.current_melee_power = ch.get_melee_power()
        c.current_magic_power = ch.get_magic_power()
        c.current_defences = ch.defences.duplicate(true)
        c.current_crit_chance = ch.get_crit_chance()
        c.current_crit_multiplier = ch.get_crit_multiplier()
        c.current_initiative = ch.dex
        for entry in ch.statuses:
                if bool(entry.get("until_battle_end", false)):
                        c.add_status(String(entry.get("name", "?")), int(entry.get("turns", 0)), entry)
        return c


## Враг: применяет difficulty-масштабирование при спавне (промпт 2.4:
## только базовые статы, формулы урона не трогаются).
static func from_enemy(data: EnemyData, index: int, difficulty: int) -> BattleCombatant:
        var c := BattleCombatant.new()
        c.enemy_data = data
        c.enemy_index = index
        c.source_id = "%s#%d" % [data.id, index]
        # P10: см. from_character — локализация на создании.
        c.display_name = data.loc_name()
        c.is_player_side = false
        c.row = 0
        c.current_hp = BattleFormulas.scale_by_difficulty(data.max_hp, difficulty)
        c.current_mp = BattleFormulas.scale_by_difficulty(data.max_mp, difficulty)
        c.current_melee_power = BattleFormulas.scale_by_difficulty(data.melee_power, difficulty)
        c.current_magic_power = BattleFormulas.scale_by_difficulty(data.magic_power, difficulty)
        for def_type in StatsFormula.ALL_DEF_TYPES:
                c.current_defences[def_type] = int(data.defences.get(def_type, 0))
        c.current_crit_chance = data.crit_chance
        c.current_crit_multiplier = data.crit_multiplier
        c.current_initiative = data.total_initiative()
        return c


# ---------- Запросы ----------

func is_alive() -> bool:
        return alive and current_hp > 0


func get_dex() -> int:
        if is_player_side and character != null:
                return character.dex
        if enemy_data != null:
                return enemy_data.dex
        return 5


func get_melee_power() -> int:
        # P7: bless (+20% melee) и прочие stat_bonus — сумма множителей статусов.
        return int(round(float(current_melee_power) * (1.0 + _stat_bonus_total("melee"))))


func get_magic_power() -> int:
        return int(round(float(current_magic_power) * (1.0 + _stat_bonus_total("magic"))))


## Сумма процентных бонусов статов из статусов ({"melee": 0.2, ...}).
func _stat_bonus_total(stat: String) -> float:
        var total := 0.0
        for entry in statuses:
                var bonus: Variant = entry.get("stat_bonus", null)
                if bonus is Dictionary:
                        total += float(bonus.get(stat, 0.0))
        return total


func get_crit_chance() -> float:
        return current_crit_chance


func get_crit_multiplier() -> float:
        return current_crit_multiplier


func get_defence(damage_type: String) -> int:
        var base := float(int(current_defences.get(damage_type, 0)))
        # P7: shield (+50% защит) и curse (-20% защит) — сумма бонусов/штрафов,
        # множитель клампится снизу 0.1 (защита не уходит в минус).
        var modifier := 0.0
        for entry in statuses:
                modifier += float(entry.get("defence_bonus", 0.0))
                modifier -= float(entry.get("defence_penalty", 0.0))
        var value := int(round(base * maxf(0.1, 1.0 + modifier)))
        # P11: shield_wall — защиты x2 на срок статуса.
        if has_status("shield_wall"):
                value = int(round(value * 2.0))
        return value


func has_status(status_name: String) -> bool:
        for entry in statuses:
                if String(entry.get("name", "")) == status_name:
                        return true
        return false


func hp_ratio() -> float:
        var max_hp := max_hp_of()
        if max_hp <= 0:
                return 0.0
        return clampf(float(current_hp) / float(max_hp), 0.0, 1.0)


func max_hp_of() -> int:
        if is_player_side and character != null:
                return character.max_hp
        if enemy_data != null:
                return enemy_data.max_hp
        return 1


func max_mp_of() -> int:
        if is_player_side and character != null:
                return character.max_mp
        if enemy_data != null:
                return enemy_data.max_mp
        return 0


# ---------- Мутации состояния боя ----------

func take_damage(amount: int) -> int:
        if amount <= 0:
                return 0
        # P11: mana_shield — барьер списывает урон раньше HP; исчерпан — снят.
        var absorbed := 0
        for entry in statuses:
                if String(entry.get("name", "")) == "mana_shield":
                        var barrier := int(entry.get("absorb_hp", 0))
                        if barrier > 0:
                                absorbed = mini(barrier, amount)
                                entry["absorb_hp"] = barrier - absorbed
                                if int(entry["absorb_hp"]) <= 0:
                                        remove_status("mana_shield")
                                break
        var rest := amount - absorbed
        var applied := mini(rest, current_hp)
        current_hp -= applied
        damage_taken += applied
        if current_hp <= 0:
                current_hp = 0
                alive = false
        return applied


func heal(amount: int) -> int:
        if amount <= 0 or not alive:
                return 0
        var max_hp := max_hp_of()
        var applied := mini(amount, max_hp - current_hp)
        current_hp += applied
        return applied


func spend_mana(n: int) -> bool:
        if n < 0 or current_mp < n:
                return false
        current_mp -= n
        return true


func restore_mana(n: int) -> void:
        if n <= 0:
                return
        current_mp = mini(current_mp + n, max_mp_of())


## Добавляет статус; существующий тот же — обновляет turns (максимум).
## extra: дополнительные поля (stat_bonus/defence_bonus/defence_penalty) —
## попадают в статус-словарь и читаются get_melee_power/get_defence.
# ---------- Способности (P11 BLOCK 1.3) ----------

## Способность доступна: в списке и кулдаун истёк.
func can_use_ability(ability_id: String) -> bool:
        if not abilities.has(ability_id):
                return false
        return int(ability_cooldowns.get(ability_id, 0)) <= 0


## Записать кулдаун после применения. СЕМАНТИКА P11: cooldown=N означает
## «пропустить N следующих ХОДОВ» — уменьшение в начале хода актора
## (start_turn_cooldowns), поэтому записываем ровно N.
func set_ability_cooldown(ability_id: String, cooldown: int) -> void:
        ability_cooldowns[ability_id] = maxi(int(cooldown), 0)


## Начало хода актора: все кулдауны -1 (min 0).
func start_turn_cooldowns() -> void:
        for id in ability_cooldowns.keys():
                ability_cooldowns[id] = maxi(int(ability_cooldowns[id]) - 1, 0)


## P11: оглушение — ход пропускается (проверяет BattleManager перед выбором).
func is_stunned() -> bool:
        return has_status("stunned")


## P11: немота — заклинания недоступны (fallback melee).
func is_silenced() -> bool:
        return has_status("silenced")


## P11: носитель насмешки (taunt) — ИИ обязан целиться в него.
func has_taunt() -> bool:
        return has_status("taunt")


## P11: уклонение — -0.30 к шансу попасть по носителю.
func has_evasion() -> bool:
        return has_status("evasion")


func add_status(status_name: String, turns: int, extra: Dictionary = {}) -> void:
        for entry in statuses:
                if String(entry.get("name", "")) == status_name:
                        entry["turns"] = maxi(int(entry.get("turns", 0)), turns)
                        for key in extra:
                                if key != "name" and key != "turns" and not entry.has(key):
                                        entry[key] = extra[key]
                        return
        var new_entry := {"name": status_name, "turns": turns}
        for key in extra:
                if key != "name" and key != "turns":
                        new_entry[key] = extra[key]
        statuses.append(new_entry)


func remove_status(status_name: String) -> void:
        for i in range(statuses.size() - 1, -1, -1):
                if String(statuses[i].get("name", "")) == status_name:
                        statuses.remove_at(i)


## Тик статусов в начале раунда (решение P6: poison/burning жгут в начале
## раунда, срок жизни уменьшается). Возвращает {"poison": n, "burning": m}.
func tick_round_statuses() -> Dictionary:
        var result := {"poison": 0, "burning": 0, "bleeding": 0, "regeneration": 0}
        for i in range(statuses.size() - 1, -1, -1):
                var entry := statuses[i]
                var status_name := String(entry.get("name", ""))
                var turns := int(entry.get("turns", 0))
                match status_name:
                        "poisoned":
                                # Яд: 3 + 10% max_hp за тик, не убивает ниже 1 HP
                                # (отравление «доводит до полумёртвого» — решение P6).
                                var dmg := maxi(1, int(round(float(max_hp_of()) * 0.1)) + 3)
                                var applied := mini(dmg, current_hp - 1)
                                if applied > 0:
                                        current_hp -= applied
                                        damage_taken += applied
                                result["poison"] = applied
                        "burning":
                                var burn := maxi(1, int(round(float(max_hp_of()) * 0.12)) + 2)
                                var applied_burn := take_damage(burn)
                                result["burning"] = applied_burn
                        "bleeding":
                                # P11: кровотечение — 3 урона/раунд, НЕ убивает (min 1 HP).
                                var bleed := mini(3, current_hp - 1)
                                if bleed > 0:
                                        current_hp -= bleed
                                        damage_taken += bleed
                                result["bleeding"] = bleed
                        "regeneration":
                                # P11: регенерация — 5 HP/раунд.
                                result["regeneration"] = heal(5)
                        _:
                                pass
                turns -= 1
                if turns <= 0:
                        statuses.remove_at(i)
                else:
                        entry["turns"] = turns
        return result


# ---------- Сериализация (заготовка P6: бой НЕ сейвится, поле для P7+) ----------

func to_dict() -> Dictionary:
        return {
                "source_id": source_id,
                "current_hp": current_hp,
                "current_mp": current_mp,
                "row": row,
                "alive": alive,
        }
