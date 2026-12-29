# Autoload QuestManager — состояние квестов и журнал (P8).
# Правила проекта: без class_name; обращение по имени QuestManager.
# Порядок autoload (project.godot): Events, DB, Settings, Game, ModalStack,
# LocationManager, BlackBox, QuestManager, DialogueManager, SaveSystem, Audio.
#
# РЕШЕНИЯ P8 (зафиксированы в docs/STATUS.md):
# 1. Состояние квестов — ОТДЕЛЬНОЕ поле quests_state (не world_flags):
#    сериализуется через Game.serialize()["quests"]. Журнал — в
#    Game.world_flags["journal"] (едет с world_flags, как chests_opened).
# 2. collect-objectives СЧИТАЮТСЯ ПО ЖИВОМУ ИНВЕНТАРЮ: каждый
#    Events.inventory_changed пересчитывает current = суммарное количество
#    предмета в сумках ПАРТИИ (clamp до count). Двойной счёт исключён
#    архитектурно (add/loot/buy/craft), продажа предметов честно снижает
#    прогресс — «сдать квест без предметов» невозможно.
# 3. kill/talk — события: on_enemy_killed (из BattleManager.apply_rewards),
#    on_npc_talked (из DialogueManager.start_dialogue, ПОСЛЕ выбора entry —
#    тексты «сдай квест» показываются уже после завершения).
# 4. kill_and_collect: при убийстве целевого врага предмет выдаётся
#    ДЕТЕРМИНИРОВАННО (не через loot_table с chance 0.5) — квест не
#    софтлокается на рандоме.
# 5. Награды: xp/job_xp — ВСЕМ живым членам партии (как XP боя, полная
#    сумма каждому), gold — Game.add_gold, items — инвентарю активного героя
#    (weight-гейт; непоместившееся теряется + push_warning, как loot боя).
# 6. Метки квестодателей: quest_giver с выполненными start_conditions и
#    not_started → «!» (жёлтый); talk-target текущей стадии активного квеста
#    → «?» (голубой). NPC.gd.set_quest_marker; пересчёт на quest_updated,
#    location_changed, game_loaded.
extends Node

const JOURNAL_FLAG_KEY: String = "journal"

# {quest_id: {state: String, stage_index: int, objectives_current: [[int], ...]}}
var quests_state: Dictionary = {}


func _ready() -> void:
        Events.inventory_changed.connect(_recount_collect)
        Events.level_up.connect(_on_level_up)
        Events.quest_updated.connect(_on_quest_updated)


# ---------- Журнал (Game.world_flags["journal"]) ----------

## Запись в журнал: {timestamp, text, type}. type: dialogue|quest|event|note.
## P9: timestamp — ИГРОВОЕ время «Day N, HH:MM» (было реальное системное —
## в контексте мира выглядит связнее, полировка из приёмки P8).
func journal_add(text: String, entry_type: String = "event") -> void:
        if text.is_empty():
                return
        var journal: Array = Game.world_flags.get(JOURNAL_FLAG_KEY, [])
        if journal is Array:
                Game.world_flags[JOURNAL_FLAG_KEY] = journal
        else:
                journal = []
                Game.world_flags[JOURNAL_FLAG_KEY] = journal
        journal.append({
                "timestamp": game_timestamp(),
                "text": text,
                "type": entry_type,
        })
        Events.journal_updated.emit()
        BlackBox.log("journal.add", {"type": entry_type})


## Единый формат игрового времени журнала: «Day 1, 06:19» (P10: Loc.t —
## «День 1, 06:19» при locale=ru).
func game_timestamp() -> String:
        return Loc.t("Day %d, %02d:%02d") % [Game.day, Game.get_hour(), Game.get_minute()]


func journal_entries() -> Array:
        var journal: Variant = Game.world_flags.get(JOURNAL_FLAG_KEY, [])
        return journal if journal is Array else []


# ---------- Запуск/состояние ----------

## Новый Game: квесты сброшены (журнал чистится вместе с world_flags).
func reset() -> void:
        quests_state.clear()
        Events.quest_updated.emit("")


func start_conditions_met(data: QuestData) -> bool:
        var before := String(data.start_conditions.get("quest_before", ""))
        if before.is_empty():
                return true
        return get_state(before).get("state", "not_started") == "completed"


## start_quest: условия старта + повторный запуск запрещены.
func start_quest(quest_id: String) -> bool:
        if quests_state.has(quest_id):
                return false
        var data := QuestData.from_id(quest_id)
        if data == null:
                push_warning("QuestManager.start_quest: неизвестный квест '%s'" % quest_id)
                return false
        if not start_conditions_met(data):
                BlackBox.log("quest.start_refused", {"id": quest_id, "reason": "start_conditions"})
                return false
        var objectives_current: Array = []
        for stage_objectives in data.stages:
                var zeros: Array = []
                for _obj in stage_objectives.get("objectives", []):
                        zeros.append(0)
                objectives_current.append(zeros)
        quests_state[quest_id] = {
                "state": "in_progress",
                "stage_index": 0,
                "objectives_current": objectives_current,
                "completed_at": "",
        }
        var start_text := Loc.d("quests", quest_id, "journal_entry_on_start", data.journal_entry_on_start)
        if start_text.is_empty():
                start_text = Loc.t("Quest started: %s") % data.loc_name()
        journal_add(start_text, "quest")
        Events.quest_updated.emit(quest_id)
        BlackBox.log("quest.start", {"id": quest_id})
        _recount_collect()
        return true


## Состояние квеста (или not_started).
func get_state(quest_id: String) -> Dictionary:
        if quests_state.has(quest_id):
                return quests_state[quest_id]
        return {"state": "not_started", "stage_index": 0, "objectives_current": [], "completed_at": ""}


func is_completed(quest_id: String) -> bool:
        return get_state(quest_id).get("state", "not_started") == "completed"


# ---------- Прогресс ----------

## kill/talk/kill_and_collect: увеличить счётчик matching objectives ТЕКУЩЕЙ
## стадии. collect считается отдельно (_recount_collect по инвентарю).
func progress_objective(quest_id: String, objective_type: String, target: String, delta: int = 1) -> void:
        var state: Dictionary = quests_state.get(quest_id, {})
        if String(state.get("state", "")) != "in_progress":
                return
        var data := QuestData.from_id(quest_id)
        if data == null:
                return
        var stage_index := int(state.get("stage_index", 0))
        var objectives := data.objectives_of(stage_index)
        var currents: Array = _stage_currents(state, stage_index)
        var changed := false
        for i in range(objectives.size()):
                var obj := objectives[i]
                if String(obj.get("type", "")) != objective_type:
                        continue
                if String(obj.get("target", "")) != target:
                        continue
                var current := int(currents[i]) + delta
                currents[i] = clampi(current, 0, int(obj.get("count", 1)))
                changed = true
        if changed:
                Events.quest_updated.emit(quest_id)
                _check_stage_complete(quest_id)


func _stage_currents(state: Dictionary, stage_index: int) -> Array:
        var all_currents: Array = state.get("objectives_current", [])
        if stage_index >= 0 and stage_index < all_currents.size():
                return all_currents[stage_index]
        return []


## collect: current = живое количество предмета в сумках партии (clamp).
func _recount_collect() -> void:
        if quests_state.is_empty():
                return
        for quest_id in quests_state.keys():
                var state: Dictionary = quests_state[quest_id]
                if String(state.get("state", "")) != "in_progress":
                        continue
                var data := QuestData.from_id(String(quest_id))
                if data == null:
                        continue
                var stage_index := int(state.get("stage_index", 0))
                var objectives := data.objectives_of(stage_index)
                var currents: Array = _stage_currents(state, stage_index)
                var changed := false
                for i in range(objectives.size()):
                        if String(objectives[i].get("type", "")) != "collect":
                                continue
                        var live_count := _party_item_count(String(objectives[i].get("target", "")))
                        var clamped := clampi(live_count, 0, int(objectives[i].get("count", 1)))
                        if int(currents[i]) != clamped:
                                currents[i] = clamped
                                changed = true
                if changed:
                        Events.quest_updated.emit(String(quest_id))
                        _check_stage_complete(String(quest_id))


## Суммарное количество предмета в инвентарях всех членов партии.
func _party_item_count(item_id: String) -> int:
        var total := 0
        for ch in Game.party:
                if ch != null and ch.inventory != null:
                        total += ch.inventory.count_item(item_id)
        return total


# ---------- События мира (hooks) ----------

## BattleManager.apply_rewards: каждый враг проигранного боя.
func on_enemy_killed(enemy_id: String) -> void:
        for quest_id in quests_state.keys():
                var state: Dictionary = quests_state[quest_id]
                if String(state.get("state", "")) != "in_progress":
                        continue
                var data := QuestData.from_id(String(quest_id))
                if data == null:
                        continue
                var stage_index := int(state.get("stage_index", 0))
                var objectives := data.objectives_of(stage_index)
                var currents: Array = _stage_currents(state, stage_index)
                var changed := false
                for i in range(objectives.size()):
                        var obj := objectives[i]
                        var obj_type := String(obj.get("type", ""))
                        if String(obj.get("target", "")) != enemy_id:
                                continue
                        if obj_type == "kill" or obj_type == "kill_and_collect":
                                currents[i] = clampi(int(currents[i]) + 1, 0, int(obj.get("count", 1)))
                                changed = true
                                if obj_type == "kill_and_collect":
                                        _give_quest_item(String(obj.get("item", "")), 1)
                if changed:
                        Events.quest_updated.emit(String(quest_id))
                        _check_stage_complete(String(quest_id))


## DialogueManager.start_dialogue: событие разговора (вызывается ДО выбора
## entry — тексты «сдай квест» показываются уже после завершения).
func on_npc_talked(npc_id: String) -> void:
        for quest_id in quests_state.keys():
                progress_objective(String(quest_id), "talk", npc_id)


## LocationManager.enter_location: reach-objectives.
func on_location_entered(location_id: String) -> void:
        for quest_id in quests_state.keys():
                progress_objective(String(quest_id), "reach", location_id)


func _give_quest_item(item_id: String, count: int) -> void:
        if item_id.is_empty():
                return
        var ch := Game.get_active_character()
        if ch == null:
                return
        if ch.add_to_inventory(item_id, count):
                BlackBox.log("quest.item", {"item": item_id, "count": count, "ok": true})
        else:
                push_warning("QuestManager: инвентарь полон — '%s' x%d потеряно" % [item_id, count])
                BlackBox.log("quest.item", {"item": item_id, "ok": false})


# ---------- Стадии и завершение ----------

func _check_stage_complete(quest_id: String) -> void:
        var state: Dictionary = quests_state.get(quest_id, {})
        if String(state.get("state", "")) != "in_progress":
                return
        var data := QuestData.from_id(quest_id)
        if data == null:
                return
        var stage_index := int(state.get("stage_index", 0))
        if not _stage_objectives_done(data, state, stage_index):
                return
        _advance_stage(quest_id, data, state, stage_index)


func _stage_objectives_done(data: QuestData, state: Dictionary, stage_index: int) -> bool:
        var objectives := data.objectives_of(stage_index)
        var currents: Array = _stage_currents(state, stage_index)
        for i in range(objectives.size()):
                var obj := objectives[i]
                var needed := int(obj.get("count", 1))
                if int(currents[i]) < needed:
                        return false
        return objectives.size() > 0


func _advance_stage(quest_id: String, data: QuestData, state: Dictionary, stage_index: int) -> void:
        # on_complete действия завершённой стадии.
        var stage := data.stage_at(stage_index)
        var on_complete: Dictionary = stage.get("on_complete", {})
        var journal_text := String(on_complete.get("journal", ""))
        if not journal_text.is_empty():
                journal_add(Loc.d("quests", quest_id, "on_complete_%d_journal" % stage_index, journal_text), "quest")
        var unlock := String(on_complete.get("unlock_location", ""))
        if not unlock.is_empty():
                LocationManager.unlock_location(unlock)
        var next_index := stage_index + 1
        if next_index >= data.stages.size():
                complete_quest(quest_id)
                return
        state["stage_index"] = next_index
        BlackBox.log("quest.stage", {"id": quest_id, "stage": next_index})
        Events.quest_updated.emit(quest_id)
        _recount_collect()
        _check_stage_complete(quest_id)


## Завершение квеста: награды + журнал. Повторный вызов безопасен.
func complete_quest(quest_id: String) -> void:
        var state: Dictionary = quests_state.get(quest_id, {})
        if String(state.get("state", "")) != "in_progress":
                return
        var data := QuestData.from_id(quest_id)
        if data == null:
                return
        state["state"] = "completed"
        state["completed_at"] = game_timestamp()
        _apply_rewards(data)
        var complete_text := Loc.d("quests", quest_id, "journal_entry_on_complete", data.journal_entry_on_complete)
        if complete_text.is_empty():
                complete_text = Loc.t("Quest completed: %s") % data.loc_name()
        journal_add(complete_text, "quest")
        Events.quest_updated.emit(quest_id)
        Events.quest_completed.emit(quest_id, data.loc_name())
        BlackBox.log("quest.complete", {
                "id": quest_id,
                "xp": int(data.rewards_on_complete.get("xp", 0)),
                "gold": int(data.rewards_on_complete.get("gold", 0)),
        })
        BlackBox.flush()


## Награды: xp/job_xp всем живым, gold в Game, items — активному герою.
func _apply_rewards(data: QuestData) -> void:
        var rewards := data.rewards_on_complete
        var xp := int(rewards.get("xp", 0))
        var gold := int(rewards.get("gold", 0))
        var job_xp: Dictionary = rewards.get("job_xp", {})
        if gold > 0:
                Game.add_gold(gold)
        for ch in Game.party:
                if ch == null or ch.hp <= 0:
                        continue
                if xp > 0:
                        ch.add_hero_xp(xp)
                var fighter_xp := int(job_xp.get("fighter", 0))
                var mage_xp := int(job_xp.get("mage", 0))
                if fighter_xp > 0:
                        ch.add_job_xp("fighter", fighter_xp)
                if mage_xp > 0:
                        ch.add_job_xp("mage", mage_xp)
        var active := Game.get_active_character()
        for item in rewards.get("items", []):
                if not (item is Dictionary):
                        continue
                var item_id := String(item.get("item_id", ""))
                var count := int(item.get("count", 1))
                if active != null:
                        for i in range(count):
                                if not active.add_to_inventory(item_id, 1):
                                        push_warning("QuestManager: инвентарь полон — '%s' потеряно" % item_id)
                                        break


# ---------- Запросы для UI ----------

## Активные квесты: [{id, display_name, type, stage_text, objectives: [...]}].
func get_active_quests() -> Array[Dictionary]:
        var out: Array[Dictionary] = []
        for quest_id in quests_state.keys():
                var state: Dictionary = quests_state[quest_id]
                if String(state.get("state", "")) != "in_progress":
                        continue
                var data := QuestData.from_id(String(quest_id))
                if data == null:
                        continue
                var stage_index := int(state.get("stage_index", 0))
                var objective_lines: Array[Dictionary] = []
                for i in range(data.objectives_of(stage_index).size()):
                        var obj := data.objectives_of(stage_index)[i]
                        objective_lines.append({
                                "type": String(obj.get("type", "")),
                                "target": String(obj.get("target", "")),
                                "count": int(obj.get("count", 1)),
                                "current": int(_stage_currents(state, stage_index)[i]),
                        })
                out.append({
                        "id": String(quest_id),
                        "display_name": data.loc_name(),
                        "type": data.type,
                        "stage_index": stage_index,
                        "stage_text": data.stage_text(stage_index),
                        "objectives": objective_lines,
                })
        return out


## Завершённые: [{id, display_name, completed_at}].
func get_completed_quests() -> Array[Dictionary]:
        var out: Array[Dictionary] = []
        for quest_id in quests_state.keys():
                var state: Dictionary = quests_state[quest_id]
                if String(state.get("state", "")) != "completed":
                        continue
                var data := QuestData.from_id(String(quest_id))
                if data == null:
                        continue
                out.append({
                        "id": String(quest_id),
                        "display_name": data.loc_name(),
                        "completed_at": String(state.get("completed_at", "")),
                })
        return out


## Метка над NPC: "offer" («!»), "turn_in" («?»), "none".
func marker_for_npc(npc_id: String) -> String:
        for quest_id in quests_state.keys():
                var state: Dictionary = quests_state[quest_id]
                if String(state.get("state", "")) != "in_progress":
                        continue
                var data := QuestData.from_id(String(quest_id))
                if data == null:
                        continue
                for obj in data.objectives_of(int(state.get("stage_index", 0))):
                        if String(obj.get("type", "")) == "talk" and String(obj.get("target", "")) == npc_id:
                                return "turn_in"
        for raw_quest in DB.get_table("quests").values():
                var data := QuestData.from_dict(raw_quest)
                if data.quest_giver != npc_id:
                        continue
                if quests_state.has(data.id):
                        continue
                if start_conditions_met(data):
                        return "offer"
        return "none"


## Цель для стрелки компаса/маркера карты (мировые координаты) или null:
## talk → позиция NPC в текущей локации; kill → ближайший враг этого типа;
## collect → null (нет направления); reach → позиция выхода.
func compass_target_position() -> Variant:
        for quest in get_active_quests():
                for obj in quest["objectives"]:
                        var obj_type := String(obj["type"])
                        var target := String(obj["target"])
                        if int(obj["current"]) >= int(obj["count"]):
                                continue
                        if obj_type == "talk":
                                var scene := LocationManager.current_scene
                                if scene == null:
                                        return null
                                for npc in scene.npcs:
                                        if is_instance_valid(npc) and npc.npc_id == target:
                                                return (npc as Node3D).global_position
                                return null
                        if obj_type == "kill" or obj_type == "kill_and_collect":
                                var scene := LocationManager.current_scene
                                if scene == null:
                                        return null
                                var best: Node3D = null
                                var best_dist := INF
                                for node in scene.enemies_spawned:
                                        var enemy := node as EnemyPlaceholder
                                        if enemy == null or not is_instance_valid(enemy):
                                                continue
                                        if enemy.enemy_id != target:
                                                continue
                                        var dist := (node as Node3D).global_position.distance_to(
                                                        scene.player.global_position if scene.player != null else Vector3.ZERO)
                                        if dist < best_dist:
                                                best_dist = dist
                                                best = node
                                return best.global_position if best != null else null
                        if obj_type == "reach":
                                var scene := LocationManager.current_scene
                                if scene == null or scene.location_data == null:
                                        return null
                                for exit_def in scene.location_data.exits:
                                        if String(exit_def.get("to_location", "")) == target:
                                                return LocationData._vec3(exit_def.get("position", [0, 0, 0]))
                                return null
        return null


# ---------- Метки NPC в живой сцене ----------

## Метки NPC в живой сцене (scene — для вызова во время build, когда
## current_scene ещё не назначен; null — берём LocationManager.current_scene).
func update_npc_markers(for_scene: LocationScene = null) -> void:
        var scene := for_scene if for_scene != null else LocationManager.current_scene
        if scene == null:
                return
        for npc in scene.npcs:
                if is_instance_valid(npc):
                        npc.set_quest_marker(marker_for_npc(npc.npc_id))


func _on_quest_updated(_quest_id: String) -> void:
        update_npc_markers()


func _on_level_up(character_id: String, new_level: int) -> void:
        var hero_name := Loc.d("characters", character_id, "display_name", character_id.capitalize())
        journal_add(Loc.t("Level up: %s reached level %d.") % [hero_name, new_level], "event")


# ---------- Сериализация ----------

func serialize() -> Dictionary:
        return {"quests_state": quests_state.duplicate(true)}


func deserialize(d: Dictionary) -> void:
        quests_state.clear()
        var raw: Variant = d.get("quests_state", {})
        if raw is Dictionary:
                for quest_id in raw.keys():
                        if raw[quest_id] is Dictionary:
                                quests_state[String(quest_id)] = raw[quest_id]
                        else:
                                push_warning("QuestManager.deserialize: запись '%s' не Dictionary — пропущена" % quest_id)
        _recount_collect()
        update_npc_markers()
