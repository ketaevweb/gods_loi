# class_name EnemyAI — ИИ врагов по ролям (P6; промпт 3.1). Статические
# функции, БЕЗ состояния; случайность НЕ используется вовсе (роли
# детерминированы), тай-брейки по source_id — детерминизм промпта.
#
# Роли (enemies.json → EnemyData.role):
# - melee : цель — наименьший HP переднего ряда (row=0) партии; передний
#           ряд пуст → любой ряд.
# - archer: цель — наименьший HP в любом ряду.
# - caster: лечение self при HP < 40%; иначе сильнейшее по итоговому урону
#           заклинание против цели с НАИМЕНЬШЕЙ защитой к этой школе; без
#           маны — melee по наименьшему HP.
# - boss  : при HP < 30% кастует сильнейшее заклинание, иначе melee.
#
# Контракт: {"type": "attack"|"skill"|"defend", "target_idx": int,
# "spell_id": String}. target_idx — индекс в player_party менеджера для целей
# партии или enemy_index для... враги не таргетируют своих — всегда партия.
class_name EnemyAI
extends RefCounted


static func choose_action(actor: BattleCombatant, state: Dictionary) -> Dictionary:
        # foes_all — ПОЛНЫЙ список партии (порядок player_party менеджера):
        # target_idx всегда считается по нему. foes — только живые (кандидаты).
        var foes_all: Array[BattleCombatant] = []
        for f in state.get("enemies", []):
                var c := f as BattleCombatant
                if c != null:
                        foes_all.append(c)
        var foes: Array[BattleCombatant] = []
        for c in foes_all:
                if c.is_alive():
                        foes.append(c)
        if foes.is_empty():
                return {"type": "defend"}
        var role := "melee"
        if actor.enemy_data != null:
                role = actor.enemy_data.role
        # P11 (BLOCK 2): немота — заклинания недоступны, fallback melee/weakest.
        if actor.is_silenced():
                return _attack_lowest(actor, foes, foes_all)
        # P11 (BLOCK 1): taunt — ИИ ОБЯЗАН атаковать носителя, если он жив
        # (для melee — в переднем ряду; стрелки/маги бьют из любого ряда).
        for c in foes:
                if c.has_taunt() and (c.row == 0 or role == "archer" or role == "caster"):
                        return {"type": "attack", "target_idx": _target_index_for(c, foes_all)}
        match role:
                "archer":
                        return _attack_lowest(actor, foes, foes_all)
                "caster":
                        return _caster_action(actor, foes, foes_all)
                "boss":
                        if actor.hp_ratio() < 0.3 and actor.enemy_data.spells.size() > 0:
                                var spell_action := _best_spell(actor, foes, foes_all)
                                if not spell_action.is_empty():
                                        return spell_action
                        return _attack_lowest(actor, foes, foes_all)
                _:
                        # melee: передний ряд партии; пуст — любой.
                        var front: Array[BattleCombatant] = []
                        for c in foes:
                                if c.row == 0:
                                        front.append(c)
                        var pool := front if not front.is_empty() else foes
                        return _attack_lowest(actor, pool, foes_all)


## Атака цели с наименьшим HP (тай-брейк source_id — детерминизм).
## pool — кандидаты; party — полный список партии для target_idx.
static func _attack_lowest(actor: BattleCombatant, pool: Array[BattleCombatant],
                party: Array[BattleCombatant]) -> Dictionary:
        if pool.is_empty():
                return {"type": "defend"}
        var best := pool[0]
        for c in pool:
                if c.current_hp < best.current_hp or \
                                (c.current_hp == best.current_hp and c.source_id < best.source_id):
                        best = c
        return {"type": "attack", "target_idx": _target_index_for(best, party)}


## Индекс цели в списке партии менеджера (-1 → «первая живая» в _side_living).
static func _target_index_for(target: BattleCombatant, party: Array[BattleCombatant]) -> int:
        for i in range(party.size()):
                if party[i] == target:
                        return i
        return -1


## Caster: лечение self при HP < 40%; сильнейшее доступное заклинание против
## минимальной защиты к школе; без маны — melee.
static func _caster_action(actor: BattleCombatant, foes: Array[BattleCombatant],
                foes_all: Array[BattleCombatant]) -> Dictionary:
        if actor.hp_ratio() < 0.4 and actor.enemy_data != null:
                for spell_id in actor.enemy_data.spells:
                        var spell: Dictionary = DB.get_spell(spell_id)
                        if spell.is_empty():
                                continue
                        if String(spell.get("school", "")) == "holy" \
                                        and String(spell.get("target", "")) == "self" \
                                        and actor.current_mp >= int(spell.get("mana_cost", 0)):
                                return {"type": "skill", "spell_id": spell_id, "target_idx": -1}
        var spell_action := _best_spell(actor, foes, foes_all)
        if not spell_action.is_empty():
                return spell_action
        return _attack_lowest(actor, foes, foes_all)


## Самое мощное по (множитель кастера × power − защита цели к школе)
## доступное по мане заклинание; цель — с минимальной защитой к школе.
static func _best_spell(actor: BattleCombatant, foes: Array[BattleCombatant],
                foes_all: Array[BattleCombatant]) -> Dictionary:
        var best_action := {}
        var best_score := -INF
        if actor.enemy_data == null:
                return {}
        for spell_id in actor.enemy_data.spells:
                var spell: Dictionary = DB.get_spell(spell_id)
                if spell.is_empty():
                        continue
                if String(spell.get("target", "")) == "self":
                        continue  # лечение выбирается отдельно в _caster_action
                if actor.current_mp < int(spell.get("mana_cost", 0)):
                        continue
                var school := String(spell.get("school", "fire"))
                var target := foes[0]
                for c in foes:
                        var td := int(c.current_defences.get(school, 0))
                        var best_d := int(target.current_defences.get(school, 0))
                        if td < best_d or (td == best_d and c.source_id < target.source_id):
                                target = c
                var power := float(spell.get("power", 0))
                var magic_mult := float(actor.get_magic_power()) * BattleFormulas.MAGIC_MULT_PER_POWER + 1.0
                var score := magic_mult * power - float(target.current_defences.get(school, 0))
                if score > best_score:
                        best_score = score
                        best_action = {
                                "type": "skill",
                                "spell_id": spell_id,
                                "target_idx": _target_index_for(target, foes_all),
                        }
        return best_action
