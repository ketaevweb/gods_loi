# class_name BalanceSimulator — N симуляций боёв без UI (P6; промпт 5.1).
#
# Гарантия «не мутирует Game»: перед прогоном Game.serialize() (снапшот),
# между прогонами Game.deserialize(снапшот) — партия откатывается (hp/mp/xp/
# инвентарь/золото), RNG пересеивается base_seed + run*7919 (разные прогоны,
# воспроизводимость). После батча состояние Game восстанавливается.
#
# BattleManager здесь живёт Node'ом ВНЕ дерева: _process не тикает, цикл боя
# крутится вручную (execute_player_action/execute_enemy_action до finished).
class_name BalanceSimulator
extends RefCounted

const MAX_TURNS: int = 200      # страховка от вечного боя (ИИ-баг = не валидна)
const RUN_SEED_STEP: int = 7919


## Запуск n_runs боёв. Возвращает:
## {"n", "win_rate", "avg_turns", "avg_dps_out", "avg_dps_in",
##  "results": [{run, result, rounds, dps_out, dps_in}]}
## P9 (фиксы изоляции, найдены зонами P9):
##   1) параметр party раньше ИГНОРИРОВАЛСЯ — start_battle(Game.party, ...):
##      «соло»-сценарии молча гоняли партию из 4 героев. Теперь состав
##      ремапится по data.id каждый прогон;
##   2) протухшие ссылки: deserialize пересобирает Game.party НОВЫМИ
##      Character — стартовать боем со старыми объектами нельзя (hp/уровни
##      «залипали»). Объекты берутся ЗАНОВО после каждого deserialize.
static func run_battle_simulation(party: Array[Character], party_rows: Array[int],
                enemy_ids: Array[String], difficulty: int, n_runs: int,
                base_seed: int = 12345) -> Dictionary:
        var snapshot := Game.serialize()
        var ids: Array[String] = []
        for ch in party:
                ids.append(ch.data.id)
        var results: Array = []
        var wins := 0
        var turns_sum := 0
        var dps_out_sum := 0.0
        var dps_in_sum := 0.0
        for run in range(n_runs):
                Game.deserialize(snapshot)
                Game.rng.seed = base_seed + run * RUN_SEED_STEP
                var run_party: Array[Character] = _party_members_by_id(ids)
                var manager := BattleManager.new()
                manager.start_battle(run_party, party_rows, enemy_ids, difficulty)
                var rounds := _run_loop(manager)
                var win := manager.result == "victory"
                if win:
                        wins += 1
                var rounds_f := maxf(1.0, float(rounds))
                var dps_out := float(manager.total_damage_out) / rounds_f
                var dps_in := float(manager.total_damage_in) / rounds_f
                turns_sum += rounds
                dps_out_sum += dps_out
                dps_in_sum += dps_in
                results.append({
                        "run": run, "result": manager.result, "rounds": rounds,
                        "dps_out": dps_out, "dps_in": dps_in,
                })
                manager.free()
        Game.deserialize(snapshot)  # полное восстановление состояния
        var n := maxi(results.size(), 1)
        return {
                "n": results.size(),
                "win_rate": float(wins) / float(n) if results.size() > 0 else 0.0,
                "avg_turns": float(turns_sum) / float(n),
                "avg_dps_out": dps_out_sum / float(n),
                "avg_dps_in": dps_in_sum / float(n),
                "results": results,
        }


## P9: свежие объекты партии по id (после deserialize Game.party — НОВЫЕ
## Character; старт боя по старым ссылкам = протухшие hp/уровни).
static func _party_members_by_id(ids: Array[String]) -> Array[Character]:
        var out: Array[Character] = []
        for id in ids:
                var found: Character = null
                for ch in Game.party:
                        if ch != null and ch.data.id == id:
                                found = ch
                                break
                if found != null:
                        out.append(found)
                else:
                        push_warning("BalanceSimulator: '%s' нет в Game.party — пропущен" % id)
        return out


## Крутит бой до конца. Политика игрока: mage с доступным Damaging-закл. —
## каст по первой живой цели, иначе Attack по первой живой.
static func _run_loop(manager: BattleManager) -> int:
        var guard := 0
        while not manager.finished and guard < MAX_TURNS:
                guard += 1
                var actor := manager.current_actor
                if actor == null:
                        break
                if actor.is_player_side:
                        manager.execute_player_action(_player_policy(actor))
                else:
                        manager.execute_enemy_action()
        return manager.round_number


## Простая детерминированная политика (не «ИИ», а спарринг-партнёр симулятора).
## P7: spells_known (миграция с CharacterData.spells); баффы/debuff casting
## не делаем — симулятор спаррингует уроном, статусные заклинания использует
## только если они damage-типа (all_enemies — по первой итерации targets).
static func _player_policy(actor: BattleCombatant) -> Dictionary:
        if actor.character != null:
                for spell_id in actor.character.spells_known:
                        var spell: Dictionary = DB.get_spell(spell_id)
                        if spell.is_empty():
                                continue
                        if String(spell.get("effect_type", "damage")) != "damage":
                                continue
                        if actor.current_mp >= int(spell.get("mana_cost", 0)):
                                return {"type": "skill", "spell_id": spell_id, "target_idx": 0}
        return {"type": "attack", "target_idx": 0}


## Таблица для консоли/агента (промпт 5.1).
static func format_table(label: String, stats: Dictionary) -> String:
        return "%-46s win %.0f%% | avg turns %.1f | DPS out %.1f | DPS in %.1f (n=%d)" % [
                label,
                float(stats.get("win_rate", 0.0)) * 100.0,
                float(stats.get("avg_turns", 0.0)),
                float(stats.get("avg_dps_out", 0.0)),
                float(stats.get("avg_dps_in", 0.0)),
                int(stats.get("n", 0)),
        ]
