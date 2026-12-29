# class_name QuestData — описание квеста (P8, Resource; данные read-only).
# Источник — data/quests.json (DB.get_quest). Состояние выполнения живёт в
# QuestManager.quests_state (сериализуется с сейвом), НЕ здесь — чтобы один
# QuestData описывал квест для всех игр.
#
# ФОРМАТ (решение P8, зафиксировано в docs/STATUS.md):
#   quest = stages — ЛИНЕЙНАЯ последовательность стадий (не независимые
#   objectives): каждая стадия = {id, description, objectives: [...],
#   on_complete: {...}}; переход к следующей — когда ВСЕ objectives стадии
#   выполнены. Покрывает ~90% квестов RPG; цепочки >3 стадий — P9+.
#   objectives: [{type: kill|collect|talk|reach|kill_and_collect, target,
#   count, (item: item_id для kill_and_collect)}].
#   rewards_on_complete: {xp, gold, items: [{item_id, count}], job_xp}.
#   start_conditions: {quest_before: quest_id} — квест-предшественник должен
#   быть completed ({} — доступен сразу).
class_name QuestData
extends Resource

const OBJECTIVE_TYPES: Array[String] = ["kill", "collect", "talk", "reach", "kill_and_collect"]

var id: String = ""
var display_name: String = ""
var description: String = ""
var type: String = "side"                     # "main" | "side"
var quest_giver: String = ""                  # npc_id из locations.json (метки «!»)
var journal_entry_on_start: String = ""
var journal_entry_on_complete: String = ""
var start_conditions: Dictionary = {}         # {quest_before: quest_id} или {}
var is_repeatable: bool = false               # на P8 — false у всех
var stages: Array[Dictionary] = []
var rewards_on_complete: Dictionary = {}      # {xp, gold, items, job_xp}


static func from_dict(d: Dictionary) -> QuestData:
	var q := QuestData.new()
	q.id = String(d.get("id", ""))
	q.display_name = String(d.get("display_name", q.id))
	q.description = String(d.get("description", ""))
	q.type = String(d.get("type", "side"))
	q.quest_giver = String(d.get("quest_giver", ""))
	q.journal_entry_on_start = String(d.get("journal_entry_on_start", ""))
	q.journal_entry_on_complete = String(d.get("journal_entry_on_complete", ""))
	var raw_conditions: Variant = d.get("start_conditions", {})
	if raw_conditions is Dictionary:
		q.start_conditions = raw_conditions
	q.is_repeatable = bool(d.get("is_repeatable", false))
	var raw_rewards: Variant = d.get("rewards_on_complete", {})
	if raw_rewards is Dictionary:
		q.rewards_on_complete = raw_rewards
	var raw_stages: Variant = d.get("stages", [])
	if raw_stages is Array:
		for stage in raw_stages:
			if stage is Dictionary:
				q.stages.append(stage)
	return q


static func from_id(quest_id: String) -> QuestData:
	var raw := DB.get_quest(quest_id)
	if raw.is_empty():
		return null
	return QuestData.from_dict(raw)


static func to_dict(q: QuestData) -> Dictionary:
	return {
		"id": q.id,
		"display_name": q.display_name,
		"description": q.description,
		"type": q.type,
		"quest_giver": q.quest_giver,
		"journal_entry_on_start": q.journal_entry_on_start,
		"journal_entry_on_complete": q.journal_entry_on_complete,
		"start_conditions": q.start_conditions.duplicate(true),
		"is_repeatable": q.is_repeatable,
		"stages": q.stages.duplicate(true),
		"rewards_on_complete": q.rewards_on_complete.duplicate(true),
	}


## Стадия по индексу (или пустой Dictionary).
func stage_at(index: int) -> Dictionary:
	if index < 0 or index >= stages.size():
		return {}
	return stages[index]

## P10: локализованное имя квеста (Loc.d; en -> канон из quests.json).
func loc_name() -> String:
	return Loc.d("quests", id, "display_name", display_name)


## P10: локализованное описание квеста.
func loc_description() -> String:
	return Loc.d("quests", id, "description", description)


## Objectives текущей стадии: [{type, target, count, item?}].
func objectives_of(stage_index: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for obj in stage_at(stage_index).get("objectives", []):
		if obj is Dictionary:
			out.append(obj)
	return out


## Отладка/журнал: краткое описание стадии.
func stage_text(stage_index: int) -> String:
	return String(stage_at(stage_index).get("description", ""))
