# BattleManager — логика пошагового боя (P6; промпт 2.x). extends Node, НЕ
# autoload: бой живёт внутри BattleScene и умирает с ней (решение промпта).
#
# Управление ходом принадлежит BattleScene (await-цепочка для анимаций/задержки
# ИИ); manager — чистая логика + сигналы. BalanceSimulator гоняет его БЕЗ сцены:
# Node не в дереве не получает _process — цикл боя крутится вручную.
#
# ПОТОК: start_battle() → round_started(1) → turn_started(actor)
#   игрок: UI → execute_player_action(action) → action_resolved → next
#   враг : BattleScene ждёт 0.6 c → execute_enemy_action() → action_resolved
# Конец: battle_ended(result, rewards) — result: victory|defeat|flee.
#
# РЕШЕНИЯ P6 (полный список в docs/STATUS.md):
# - Defend: защиты ×1.5 до начала следующего хода защищающегося.
# - Статусы poison/burning: тик в начале КАЖДОГО раунда (до первого хода).
# - Синхронизация Character ← combatant ТОЛЬКО на apply_rewards (victory/flee)
#   и на defeat (hp без «подъёма»); hp==0 после победы → 1 («пришёл в себя»).
# - XP: ПОЛНАЯ сумма каждому живому члену партии (решение в STATUS; альтернатива
#   «поровну» была бы несправедлива к соло-прототипу).
# - Job XP: обе профессии всем живым (по действию — P7; manual p.13).
# - Gold: roll gold_reward_min..max на КАЖДОГО врага, сумма → Game.add_gold.
# - Loot: roll loot_table каждого врага → инвентарь АКТИВНОГО героя;
#   переполнение → предмет ПОТЕРЯН + push_warning (решение промпта).
# - Defeat: BattleScene показывает экран; перезагрузку autosave делает WorldRoot.
class_name BattleManager
extends Node

signal round_started(round_number: int)
signal turn_started(actor: BattleCombatant)
signal action_resolved(result: Dictionary)
signal battle_ended(result: String, rewards: Dictionary)

var player_party: Array[BattleCombatant] = []
var enemies: Array[BattleCombatant] = []
var turn_queue: TurnQueue = null
var current_actor: BattleCombatant = null
var round_number: int = 0
var difficulty: int = 1
var finished: bool = false
var result: String = ""                # "" | "victory" | "defeat" | "flee"
var last_rewards: Dictionary = {}
# Статистика для BalanceSimulator: суммарный урон по сторонам и счётчик действий.
var total_damage_out: int = 0
var total_damage_in: int = 0
var actions_count: int = 0


## Подготовка боя. party_rows: Array[int] — ряд каждого персонажа
## (из CharacterData.default_row; промпт 3.2). difficulty: 0/1/2.
func start_battle(party: Array[Character], party_rows: Array[int],
                enemy_ids: Array[String], battle_difficulty: int) -> void:
        difficulty = clampi(battle_difficulty, 0, 2)
        player_party.clear()
        enemies.clear()
        for i in range(party.size()):
                var row := 0
                if i < party_rows.size():
                        row = clampi(party_rows[i], 0, 1)
                player_party.append(BattleCombatant.from_character(party[i], row))
        for i in range(enemy_ids.size()):
                var raw: Dictionary = DB.get_enemy(enemy_ids[i])
                if raw.is_empty():
                        push_warning("BattleManager: враг '%s' не найден в enemies.json — пропущен" % enemy_ids[i])
                        continue
                var data := EnemyData.from_dict(raw)
                var enemy_c := BattleCombatant.from_enemy(data, i, difficulty)
                # P11: способности врагов — опциональное поле abilities.json-стиля
                # в enemies.json (на P11 у врагов пусто; код поддерживает).
                for a in raw.get("abilities", []):
                        enemy_c.abilities.append(String(a))
                enemies.append(enemy_c)
        if enemies.is_empty():
                push_warning("BattleManager: нет валидных врагов — бой не начат")
                finished = true
                result = "victory"
                return
        round_number = 0
        finished = false
        result = ""
        total_damage_out = 0
        total_damage_in = 0
        actions_count = 0
        _end_round()  # формирует очередь раунда 1 и эмитит round_started + turn_started


# ---------- Ход игрока ----------

## action: {"type": "attack"|"skill"|"item"|"defend"|"flee",
##          "target_idx": int (индекс в enemies), "spell_id": String,
##          "item_id": String}
func execute_player_action(action: Dictionary) -> void:
        if finished or current_actor == null:
                return
        # P11: ability с активным кулдауном — действие отклоняется (ход не съедается).
        if String(action.get("type", "")) == "ability" \
                        and not current_actor.can_use_ability(String(action.get("ability_id", ""))):
                return
        _perform_action(current_actor, action)


# ---------- Ход врага ----------

## EnemyAI.choose_action → тот же _perform_action. state — словарь для ИИ.
func execute_enemy_action() -> void:
        if finished or current_actor == null:
                return
        # ИИ фильтрует павших сам — передаём ПОЛНЫЙ список партии (порядок
        # player_party): target_idx всегда валиден для _side_living.
        var action := EnemyAI.choose_action(current_actor, {
                "allies": enemies,
                "enemies": player_party,
                "round": round_number,
        })
        _perform_action(current_actor, action)


# ---------- Ядро действия ----------

func _perform_action(actor: BattleCombatant, action: Dictionary) -> void:
        var result := {"type": String(action.get("type", "attack")), "actor": actor.display_name}
        var target: BattleCombatant = null
        var target_idx := int(action.get("target_idx", -1))
        match String(action.get("type", "attack")):
                "attack":
                        target = _side_living(not actor.is_player_side, target_idx)
                        if target == null:
                                result["invalid"] = "нет живой цели"
                        else:
                                result["target"] = target.display_name  # для анимации/лога
                                var weapon := _weapon_for(actor)
                                # P11: прикрытие — живой союзник цели в переднем ряду.
                                var cover := false
                                if target.row == 1:
                                        for ally in (player_party if target.is_player_side else enemies):
                                                if ally != target and ally.is_alive() and ally.row == 0:
                                                        cover = true
                                                        break
                                var outcome := BattleFormulas.physical_attack(Game.rng, actor, target, weapon, cover)
                                result.merge(outcome)
                                if not outcome["miss"]:
                                        _apply_damage(target, int(outcome["damage"]), actor)
                        # Fighter job XP за удар (manual p.13, упрощение P6).
                        if actor.is_player_side and not result.has("invalid"):
                                actor.character.add_job_xp("fighter", 2)
                "skill":
                        var spell_id := String(action.get("spell_id", ""))
                        var spell: Dictionary = DB.get_spell(spell_id)
                        if spell.is_empty():
                                result["invalid"] = "неизвестное заклинание '%s'" % spell_id
                        elif not actor.spend_mana(int(spell.get("mana_cost", 0))):
                                result["invalid"] = "не хватает маны"
                        else:
                                result["spell"] = spell_id
                                _apply_spell_effect(actor, spell, target_idx, result)
                                if actor.is_player_side and not result.has("invalid"):
                                        actor.character.add_job_xp("mage", 3)
                "item":
                        var item_id := String(action.get("item_id", ""))
                        var used := _use_item_in_battle(actor, item_id)
                        result["item"] = item_id
                        if used.is_empty():
                                result["invalid"] = "предмет недоступен"
                        else:
                                result.merge(used)
                "defend":
                        actor.add_status("defending", 2)  # истечёт в начале своего следующего хода
                        result["target"] = actor.display_name
                "flee":
                        var enemy_dexes: Array[int] = []
                        for e in _enemies_living():
                                enemy_dexes.append(e.get_dex())
                        var escaped := BattleFormulas.flee_roll(Game.rng, actor.get_dex(), enemy_dexes)
                        result["flee_success"] = escaped
                        if escaped:
                                _apply_victory_sync("flee")
                                _finish("flee", {})
                                action_resolved.emit(result)
                                return
                        result["target"] = actor.display_name
                "ability":
                        # P11: профессиональные способности (abilities.json).
                        _perform_ability(actor, action, result)
                "ability":
                        # P11: профессиональные способности (abilities.json).
                        _perform_ability(actor, action, result)
                _:
                        result["invalid"] = "неизвестный тип действия"
        actions_count += 1
        # Проверка конца боя и переход хода.
        var end := check_end_condition()
        if not end.is_empty():
                _apply_victory_sync(end)
                var rewards := apply_rewards() if end == "victory" else {}
                _finish(end, rewards)
        elif result.has("invalid"):
                # Недействительное действие НЕ съедает ход игрока (UI запретит
                # кнопку заранее; страховка для прямых вызовов тестов).
                pass
        else:
                _advance_turn()
        action_resolved.emit(result)


## Урон цели + счётчики + лог смерти внутри result (emit делает вызывающий).
func _apply_damage(target: BattleCombatant, damage: int, attacker: BattleCombatant) -> void:
        if damage <= 0:
                return
        var applied := target.take_damage(damage)
        if attacker.is_player_side:
                total_damage_out += applied
        else:
                total_damage_in += applied
        if attacker.is_player_side:
                attacker.damage_dealt += applied


func _apply_spell_status(spell: Dictionary, target: BattleCombatant) -> void:
        var raw_status: Variant = spell.get("status", null)
        if raw_status is Dictionary:
                var chance := float(raw_status.get("chance", 0.0))
                if chance > 0.0 and Game.rng.randf() < chance:
                        target.add_status(String(raw_status.get("name", "poisoned")),
                                        int(raw_status.get("turns", 2)))


# ---------- Эффекты заклинаний в бою (P7: расширение с 4 до 12 заклинаний) ----------

## Единая точка применения эффекта заклинания в бою (эффект-типы из spells.json:
## damage/heal/buff/debuff/utility; цели single/self/all_allies/all_enemies/
## fallen_ally). invalid-случай ВОЗВРАЩАЕТ ману (успешный spend_mana был выше).
func _apply_spell_effect(actor: BattleCombatant, spell: Dictionary, target_idx: int,
                result: Dictionary) -> void:
        var effect := String(spell.get("effect_type", "damage"))
        var target_spec := String(spell.get("target", "single"))
        match effect:
                "heal":
                        # heal/greater_heal — цель self (P6-семантика сохранена).
                        var amount := BattleFormulas.spell_heal_amount(actor, spell)
                        result["heal"] = actor.heal(amount)
                        result["target"] = actor.display_name
                "buff":
                        var duration := int(spell.get("extra", {}).get("duration", 3))
                        for t in _spell_targets(actor, target_spec, -1):
                                t.add_status(spell_id_for(spell), duration, spell.get("extra", {}))
                        result["target"] = "party" if target_spec == "all_allies" else actor.display_name
                        result["status"] = String(spell.get("id", "?"))
                "debuff":
                        var target := _side_living(not actor.is_player_side, target_idx)
                        if target == null:
                                actor.restore_mana(int(spell.get("mana_cost", 0)))
                                result["invalid"] = "нет живой цели"
                                return
                        var duration2 := int(spell.get("extra", {}).get("duration", 3))
                        target.add_status(spell_id_for(spell), duration2, spell.get("extra", {}))
                        result["target"] = target.display_name
                        result["status"] = String(spell.get("id", "?"))
                "utility":
                        # resurrection: первый павший союзник своей стороны (target
                        # выбирается автоматически — UI павших в списке целей не даёт).
                        var revived := _revive_fallen_ally(actor, spell)
                        if revived.is_empty():
                                actor.restore_mana(int(spell.get("mana_cost", 0)))
                                result["invalid"] = "нет павших союзников"
                                return
                        result["revived"] = revived
                        result["target"] = revived
                _:
                        # damage: single или all_enemies.
                        if target_spec == "all_enemies":
                                var total := 0
                                var hits: Array[String] = []
                                for t in _spell_targets(actor, "all_enemies", -1):
                                        var outcome := BattleFormulas.spell_attack(actor, t, spell)
                                        outcome["damage"] = _apply_arcane_surge(actor, int(outcome["damage"]))
                                        _apply_damage(t, int(outcome["damage"]), actor)
                                        _apply_spell_status(spell, t)
                                        total += int(outcome["damage"])
                                        hits.append("%s %d" % [t.display_name, int(outcome["damage"])])
                                result["damage"] = total
                                result["targets"] = hits
                                result["target"] = "all foes"
                        else:
                                var target_single := _side_living(not actor.is_player_side, target_idx)
                                if target_single == null:
                                        actor.restore_mana(int(spell.get("mana_cost", 0)))
                                        result["invalid"] = "нет живой цели"
                                        return
                                var outcome2 := BattleFormulas.spell_attack(actor, target_single, spell)
                                outcome2["damage"] = _apply_arcane_surge(actor, int(outcome2["damage"]))
                                result["target"] = target_single.display_name
                                result.merge(outcome2)
                                _apply_damage(target_single, int(outcome2["damage"]), actor)
                                _apply_spell_status(spell, target_single)


## P11: arcane_surge — следующее заклинание +30% урона; статус снимается.
func _apply_arcane_surge(actor: BattleCombatant, damage: int) -> int:
        if actor.has_status("arcane_surge"):
                actor.remove_status("arcane_surge")
                return int(round(float(damage) * 1.3))
        return damage


## P11: исполнение способности (abilities.json). Цели по target_type;
## эффекты: damage_mult / heal_pct / status / absorb.
func _perform_ability(actor: BattleCombatant, action: Dictionary, result: Dictionary) -> void:
        var ability_id := String(action.get("ability_id", ""))
        var ab: Dictionary = DB.get_table("abilities").get(ability_id, {})
        if ab.is_empty() or not actor.can_use_ability(ability_id):
                result["invalid"] = "способность недоступна"
                return
        result["ability_id"] = ability_id
        var effect: Dictionary = ab.get("effect", {})
        var effect_type := String(effect.get("type", ""))
        var target_type := String(ab.get("target_type", "self"))
        var targets: Array[BattleCombatant] = []
        match target_type:
                "self":
                        targets.append(actor)
                "all_enemies":
                        for t in _spell_targets(actor, "all_enemies", -1):
                                targets.append(t)
                "front_row":
                        for t in _side_living(not actor.is_player_side, -1) if false else _living_foes_of(actor):
                                if t.row == 0:
                                        targets.append(t)
                "two_random_enemies":
                        var foes := _living_foes_of(actor)
                        var picked: Array[BattleCombatant] = []
                        while picked.size() < 2 and foes.size() > 0:
                                var idx := Game.rng.randi_range(0, foes.size() - 1)
                                picked.append(foes[idx])
                                foes.remove_at(idx)
                        targets = picked
                "ally":
                        pass  # на P11 не используется
                _:
                        var single := _side_living(not actor.is_player_side, int(action.get("target_idx", -1)))
                        if single != null:
                                targets.append(single)
        if targets.is_empty() and effect_type != "heal_pct":
                result["invalid"] = "нет живой цели"
                return
        match effect_type:
                "damage_mult":
                        var value := float(effect.get("value", 1.0))
                        var crit_bonus := float(effect.get("crit_bonus", 0.0))
                        # P12 (BLOCK 2): перк ability_bonus (brutal_strike/sniper) —
                        # множитель способности × (1 + бонус) (у врагов character == null
                        # — бонуса нет). Урон power_strike с brutal_strike: ×1.5 × 1.1 = ×1.65.
                        var ability_bonus := 0.0
                        if actor.character != null:
                                ability_bonus = actor.character.perk_sum_for_ability(ability_id)
                        var total := 0
                        var hits: Array[String] = []
                        for t in targets:
                                var dmg := _ability_damage(actor, t, String(ab.get("scaling", "melee")),
                                                value * (1.0 + ability_bonus), crit_bonus)
                                _apply_damage(t, dmg, actor)
                                total += dmg
                                hits.append("%s %d" % [t.display_name, dmg])
                        result["damage"] = total
                        result["targets"] = hits
                        result["target"] = targets[0].display_name if targets.size() == 1 else "multiple"
                "heal_pct":
                        var amount := int(round(float(actor.max_hp_of()) * float(effect.get("value", 0.2))))
                        result["heal"] = actor.heal(amount)
                        result["target"] = actor.display_name
                "status":
                        var status_id := String(effect.get("status_id", ""))
                        var duration := int(effect.get("duration", 1))
                        for t in targets:
                                t.add_status(status_id, duration)
                        result["status"] = status_id
                        result["target"] = targets[0].display_name if targets.size() == 1 else "multiple"
                "absorb":
                        actor.add_status("mana_shield", 99, {"absorb_hp": int(effect.get("value", 50))})
                        result["status"] = "mana_shield"
                        result["target"] = actor.display_name
                _:
                        result["invalid"] = "неизвестный эффект способности"
                        return
        actor.set_ability_cooldown(ability_id, int(ab.get("cooldown", 0)))
        BlackBox.log("battle.ability", {"actor": actor.display_name, "ability_id": ability_id,
                        "targets": targets.size()})


## Живые враги актора (сторона противоположная).
func _living_foes_of(actor: BattleCombatant) -> Array[BattleCombatant]:
        return _enemies_living() if actor.is_player_side else _players_living()


## Урон способности: power по scaling − защита по типу, ±10%, крит опционально.
## P12: scaling "ranged" учитывает перк precise_shot (damage_pct/ranged).
func _ability_damage(actor: BattleCombatant, target: BattleCombatant, scaling: String,
                mult: float, crit_bonus: float) -> int:
        var power := 0
        var defence := 0
        match scaling:
                "magic":
                        power = actor.get_magic_power()
                        defence = target.get_defence("fire")
                "ranged":
                        power = actor.get_melee_power()
                        defence = target.get_defence("pierce")
                        if actor.character != null:
                                power = int(round(float(power) * (1.0 + actor.character.perk_sum("damage_pct", "ranged"))))
                _:
                        power = actor.get_melee_power()
                        defence = target.get_defence("crush")
        var base := int(round(float(power) * mult))
        var spread := Game.rng.randf_range(-0.1, 0.1)
        var dmg := maxi(1, int(round(float(base) * (1.0 + spread)) - defence))
        var crit_chance := actor.get_crit_chance() + crit_bonus
        if Game.rng.randf() < crit_chance:
                dmg = int(round(float(dmg) * actor.get_crit_multiplier()))
        return dmg


## Список живых целей по спецификатору цели (actor — на чьей стороне смотреть).
func _spell_targets(actor: BattleCombatant, target_spec: String, _target_idx: int) -> Array[BattleCombatant]:
        var out: Array[BattleCombatant] = []
        match target_spec:
                "self":
                        out.append(actor)
                "all_allies":
                        for c in player_party if actor.is_player_side else enemies:
                                if c.is_alive():
                                        out.append(c)
                "all_enemies":
                        for c in enemies if actor.is_player_side else player_party:
                                if c.is_alive():
                                        out.append(c)
                _:
                        var single := _side_living(not actor.is_player_side, _target_idx)
                        if single != null:
                                out.append(single)
        return out


## spells.json хранит id записи; словарь из DB.get_spell его содержит.
func spell_id_for(spell: Dictionary) -> String:
        return String(spell.get("id", "status"))


## Resurrection в бою: первый павший союзник своей стороны поднимается с
## revive_ratio долей max_hp (по умолчанию 50%).
func _revive_fallen_ally(actor: BattleCombatant, spell: Dictionary) -> String:
        var ratio := float(spell.get("extra", {}).get("revive_ratio", 0.5))
        for c in player_party if actor.is_player_side else enemies:
                if not c.is_alive():
                        c.alive = true
                        c.current_hp = maxi(1, int(round(float(c.max_hp_of()) * ratio)))
                        return c.display_name
        return ""


## Использование расходника в бою: лечит/кормит АКТОРА (решение P6: цель —
## сам действующий; зелья «союзнику» — P7). Возвращает {} или {"heal": n}...
func _use_item_in_battle(actor: BattleCombatant, item_id: String) -> Dictionary:
        if not actor.is_player_side or actor.character == null:
                return {}
        var ch := actor.character
        var item := DB.get_item_data(item_id)
        if item == null or ch.inventory.count_item(item_id) < 1 or not item.is_usable():
                return {}
        var out := {}
        if item.heal_hp > 0:
                out["heal"] = ch.hp  # до применения (UI покажет дельту через combatant)
        var ok := ch.use_item(item_id)
        if not ok:
                return {}
        # Character.hp изменился напрямую (use_item лечит Character) — зеркалим
        # в combatant, чтобы ход боя видел актуальные значения.
        actor.current_hp = clampi(ch.hp, 0, actor.max_hp_of())
        actor.current_mp = clampi(ch.mp, 0, actor.max_mp_of())
        if out.has("heal"):
                out["heal"] = actor.current_hp - int(out["heal"])
        BlackBox.log("battle.item", {"item": item_id, "actor": actor.source_id, "heal": int(out.get("heal", 0))})
        return out


# ---------- Очередь и раунды ----------

## Начало НОВОГО раунда: remove_dead, тик статусов, новая очередь, round+1.
func _end_round() -> void:
        # Тик статусов в начале раунда — ДО построения очереди (отравленный
        # может умереть и не ходить в этом раунде). Павших НЕ удаляем из
        # player_party/enemies: их enemy_data нужна apply_rewards (loot/xp);
        # живость везде проверяется is_alive(), из очереди павших убирает
        # TurnQueue.remove_dead().
        for c in _all_combatants():
                if c.is_alive():
                        c.tick_round_statuses()
        # Тик мог убить последнюю сторону — проверяем КОНЕЦ до построения
        # очереди, иначе пустая очередь уводит _begin_turn в рекурсию.
        var end := check_end_condition()
        if not end.is_empty():
                _apply_victory_sync(end)
                var rewards := apply_rewards() if end == "victory" else {}
                _finish(end, rewards)
                return
        round_number += 1
        # P12 (BLOCK 2): перк ley_line — +5 MP живым героям в начале каждого
        # раунда (решение: реген каждый раунд, не только в начале боя).
        for c in _players_living():
                if c.character != null and c.character.perks.has("ley_line"):
                        c.restore_mana(int(DB.get_table("perks").get("ley_line", {}).get("effect", {}).get("value", 5.0)))
        var everyone: Array[BattleCombatant] = []
        for c in _all_combatants():
                everyone.append(c)
        turn_queue = TurnQueue.build(everyone)
        round_started.emit(round_number)
        # Защита Defend истекает в начале НОВОГО хода владельца — снимается в
        # _begin_turn, не здесь (держится до конца раунда, решение P6).
        _begin_turn()


## Переход к следующему живому участнику очереди; пустая очередь → новый раунд.
func _advance_turn() -> void:
        if finished:
                return
        turn_queue.remove_dead()
        if turn_queue.is_empty():
                _end_round()
                return
        _begin_turn()


## Начало хода текущего участника: снимаем его "defending", эмитим turn_started.
func _begin_turn() -> void:
        var actor := turn_queue.next()
        if actor == null:
                _end_round()
                return
        # P11: кулдауны способностей тикают в начале хода актора.
        actor.start_turn_cooldowns()
        # P11: оглушение — ход пропускается (статус снимается), очередь идёт дальше.
        var stun_guard := 0
        while actor != null and actor.is_stunned() and stun_guard < 16:
                stun_guard += 1
                actor.remove_status("stunned")
                BlackBox.log("battle.stun_skip", {"actor": actor.display_name})
                actor = turn_queue.next()
        if actor == null:
                _end_round()
                return
        current_actor = actor
        if actor.has_status("defending"):
                actor.remove_status("defending")
        turn_started.emit(actor)


# ---------- Конец боя и награды ----------

## "" — бой идёт; "victory"/"defeat" — сторона пала.
func check_end_condition() -> String:
        if _enemies_living().is_empty():
                return "victory"
        if _players_living().is_empty():
                return "defeat"
        return ""


func _finish(final_result: String, rewards: Dictionary) -> void:
        finished = true
        result = final_result
        last_rewards = rewards
        current_actor = null
        battle_ended.emit(final_result, rewards)


## Синхронизация состояния партии в Character: victory — hp==0 → 1
## («пришёл в себя», решение в STATUS); defeat — hp как есть (0 допустим,
## перезагрузка autosave восстановит состояние до боя).
## P7: баффы until_battle_end (bless/shield из книги) СНИМАЮТСЯ после боя —
## решение P7 «бафф живёт до конца следующего боя».
func _apply_victory_sync(final_result: String) -> void:
        for c in player_party:
                if c.character == null:
                        continue
                c.character.hp = c.current_hp if final_result != "victory" else maxi(c.current_hp, 1)
                c.character.mp = c.current_mp
                var kept: Array[Dictionary] = []
                for entry in c.character.statuses:
                        if not bool(entry.get("until_battle_end", false)):
                                kept.append(entry)
                c.character.statuses = kept


## Награды победы: XP/JobXP всем живым, gold суммой по врагам, loot активному.
func apply_rewards() -> Dictionary:
        var rewards := {"xp": {}, "job_xp": {}, "gold": 0, "loot": [], "level_ups": [], "lost_loot": []}
        var total_xp := 0
        var gold := 0
        var loot_counts: Dictionary = {}
        for e in enemies:
                var data := e.enemy_data
                if data == null:
                        continue
                # XP врага масштабирован difficulty при спавне? НЕТ (решение P6):
                # xp/gold в enemies.json уже сбалансированы под Normal; масштабируем
                # тут явно, чтобы Easy/Hard меняли и награду (промпт 2.4).
                total_xp += BattleFormulas.scale_by_difficulty(data.xp_reward, difficulty)
                gold += Game.rng.randi_range(
                                BattleFormulas.scale_by_difficulty(data.gold_reward_min, difficulty),
                                maxi(BattleFormulas.scale_by_difficulty(data.gold_reward_max, difficulty),
                                        BattleFormulas.scale_by_difficulty(data.gold_reward_min, difficulty)))
                for entry in data.loot_table:
                        if Game.rng.randf() < float(entry.get("chance", 0.0)):
                                var count := Game.rng.randi_range(
                                                int(entry.get("min", 1)), int(entry.get("max", 1)))
                                var item_id := String(entry.get("item_id", ""))
                                loot_counts[item_id] = int(loot_counts.get(item_id, 0)) + count
        rewards["gold"] = gold
        if gold > 0:
                Game.add_gold(gold)
        # Living members get the full XP sum (decision above).
        for c in _players_living():
                if c.character == null:
                        continue
                var before_level := c.character.hero_level
                var before_xp := c.character.xp
                c.character.add_hero_xp(total_xp)
                rewards["xp"][c.source_id] = total_xp
                # Job XP: сумма job_xp_reward всех врагов группы (упрощение P6 —
                # обе профессии всем живым; по действию — P7, manual p.13).
                var job_entry := {"fighter": 0, "mage": 0}
                for e in enemies:
                        if e.enemy_data != null:
                                job_entry["fighter"] += int(e.enemy_data.job_xp_reward.get("fighter", 0))
                                job_entry["mage"] += int(e.enemy_data.job_xp_reward.get("mage", 0))
                job_entry["fighter"] = BattleFormulas.scale_by_difficulty(job_entry["fighter"], difficulty)
                job_entry["mage"] = BattleFormulas.scale_by_difficulty(job_entry["mage"], difficulty)
                if job_entry["fighter"] > 0:
                        c.character.add_job_xp("fighter", job_entry["fighter"])
                if job_entry["mage"] > 0:
                        c.character.add_job_xp("mage", job_entry["mage"])
                rewards["job_xp"][c.source_id] = job_entry
                if c.character.hero_level > before_level:
                        rewards["level_ups"].append({
                                "char_id": c.source_id,
                                "new_level": c.character.hero_level,
                                "xp_before": before_xp,
                        })
        # Loot активному герою (weight-гейт; переполнение — потеря, решение P6).
        var active := Game.get_active_character()
        for item_id in loot_counts:
                var count := int(loot_counts[item_id])
                var delivered := 0
                if active != null:
                        # add_to_inventory либо кладёт всё, либо отклоняет стак;
                        # пробуем поштучно, чтобы вместить частично.
                        for i in range(count):
                                if active.add_to_inventory(item_id, 1):
                                        delivered += 1
                                else:
                                        break
                if delivered < count:
                        var lost := count - delivered
                        rewards["lost_loot"].append({"item_id": item_id, "count": lost})
                        push_warning("BattleManager: инвентарь полон — потеряно '%s' x%d" % [item_id, lost])
                if delivered > 0:
                        rewards["loot"].append({"item_id": item_id, "count": delivered})
        BlackBox.log("battle.rewards", {
                "result": "victory", "xp_total": total_xp, "gold": gold,
                "loot": rewards["loot"], "lost": rewards["lost_loot"],
        })
        # P8: hook квестов — каждый враг проигранного боя идёт в kill/kill_and_collect
        # objectives (kill_and_collect детерминированно выдаёт предмет квеста).
        for e in enemies:
                if e.enemy_data != null:
                        QuestManager.on_enemy_killed(e.enemy_data.id)
        return rewards


# ---------- Вспомогательные ----------

func _all_combatants() -> Array[BattleCombatant]:
        var out: Array[BattleCombatant] = []
        for c in player_party:
                out.append(c)
        for e in enemies:
                out.append(e)
        return out


func _players_living() -> Array[BattleCombatant]:
        var out: Array[BattleCombatant] = []
        for c in player_party:
                if c.is_alive():
                        out.append(c)
        return out


func _enemies_living() -> Array[BattleCombatant]:
        var out: Array[BattleCombatant] = []
        for e in enemies:
                if e.is_alive():
                        out.append(e)
        return out


## Живая цель с указанной стороны: target_idx >= 0 → по индексу (если жив),
## иначе первая живая. is_player_side=false ищет в enemies и наоборот.
func _side_living(player_side: bool, target_idx: int = -1) -> BattleCombatant:
        var pool: Array[BattleCombatant] = player_party if player_side else enemies
        if target_idx >= 0 and target_idx < pool.size() and pool[target_idx].is_alive():
                return pool[target_idx]
        for c in pool:
                if c.is_alive():
                        return c
        return null


func _weapon_for(actor: BattleCombatant) -> ItemData:
        if actor.is_player_side and actor.character != null:
                return BattleFormulas.weapon_of(actor.character)
        return null  # у врагов weapon-объекта нет: melee_power уже в данных
