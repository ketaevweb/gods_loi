# Autoload DialogueManager — выбор диалога-ветвления и выполнение узлов (P8).
# Правила проекта: без class_name; обращение по имени DialogueManager.
# Порядок autoload: ... BlackBox, QuestManager, DialogueManager, SaveSystem ...
# (нужен QuestManager для условий {quest_id, state}).
#
# ФОРМАТ dialogues.json (решение P8, зафиксировано в docs/STATUS.md):
#   entry = {npc, text (fallback), journal?, entry_conditions?, nodes}.
#   node = {text, options?: [{text, next, conditions?}], next? (если options
#   пусто), actions?: [...], journal?}.
#   next: "__close__" — закрыть диалог.
#   УСЛОВИЯ: {quest_id, state: not_started|in_progress|completed},
#   {flag, value}, {item_id, min}, {hero_level, min}, {job_rank, job, min}.
#   ДЕЙСТВИЯ: start_quest, progress_quest, complete_quest, give_item,
#   take_item, give_gold, unlock_location, learn_spell, journal, set_flag.
#
# ПРАВИЛА ВЫПОЛНЕНИЯ (решения P8):
# 1. start_dialogue: СНАЧАЛА QuestManager.on_npc_talked (состояние квеста
#    обновляется), ПОТОМ выбор entry по entry_conditions — текст «сдай квест»
#    показывается уже после завершения квеста.
# 2. Entry выбирается по условиям: сначала entries С условиями (в порядке
#    файла), затем безусловные greeting_*. Нет ни одного — fallback «...».
# 3. actions узла выполняются при ВХОДЕ в узел (в т.ч. в start-узел entry):
#    выбор опции ведёт в узел — действия узла срабатывают при переходе.
#    start_quest/complete_quest идемпотентны (повтор невозможен по guard'ам).
# 4. Журнал диалога пишется ТОЛЬКО при флаге journal (entry или узел) —
#    решение против спама «Spoke with X» на каждый разговор.
# 5. options фильтруются по conditions: get_visible_options() — единый
#    источник для UI и choose_option(index).
extends Node

var active_npc_id: String = ""
var active_dialogue_id: String = ""
var current_node_id: String = ""
var _visible_options: Array[Dictionary] = []


# ---------- Запуск/закрытие ----------

## Выбрать dialogue entry по условиям, открыть start-узел. Возвращает
## dialogue_id ("" — диалога нет; окно покажет fallback-текст).
func start_dialogue(npc_id: String) -> String:
	if npc_id.is_empty():
		return ""
	# 1) Событие разговора ДО выбора entry (см. правило 1 в шапке).
	QuestManager.on_npc_talked(npc_id)
	# 2) Выбор entry по условиям.
	var entry_id := _select_entry(npc_id)
	if entry_id.is_empty():
		return ""
	active_npc_id = npc_id
	active_dialogue_id = entry_id
	current_node_id = "start"
	var node := get_current_node()
	# 3) Журнал: только диалоги с флагом journal (решение 4).
	var entry := _entry(entry_id)
	if bool(entry.get("journal", false)) or bool(node.get("journal", false)):
		QuestManager.journal_add(Loc.t("Spoke with %s.") % Loc.npc_instrumental(npc_id, _npc_display_name(npc_id)), "dialogue")
	# 4) Действия start-узла (решение 3: действия выполняются при входе).
	apply_actions(node.get("actions", []))
	Events.dialogue_started.emit(npc_id)
	BlackBox.log("dialogue.start", {"npc": npc_id, "entry": entry_id})
	return entry_id


func close_dialogue() -> void:
	if active_npc_id.is_empty():
		return
	BlackBox.log("dialogue.manager_close", {"npc": active_npc_id})
	active_npc_id = ""
	active_dialogue_id = ""
	current_node_id = ""
	_visible_options.clear()


func is_active() -> bool:
	return not active_npc_id.is_empty()


# ---------- Текущий узел ----------

func get_current_node() -> Dictionary:
	var entry := _entry(active_dialogue_id)
	var nodes: Dictionary = entry.get("nodes", {})
	var node: Variant = nodes.get(current_node_id, {})
	return node if node is Dictionary else {}


## Опции, видимые при текущих условиях (единый источник для UI и выбора).
func get_visible_options() -> Array[Dictionary]:
	var node := get_current_node()
	var out: Array[Dictionary] = []
	if node.is_empty():
		_visible_options = out
		return out
	var options: Array = node.get("options", [])
	if options.is_empty() and not String(node.get("next", "")).is_empty():
		out.append({"text": "Next", "next": String(node["next"])})
	else:
		for option in options:
			if not (option is Dictionary):
				continue
			if evaluate_conditions(option.get("conditions", [])):
				out.append(option)
	_visible_options = out
	return out


## Выбор видимой опции по индексу. Возвращает "next node id" или "__close__".
func choose_option(index: int) -> String:
	var options := get_visible_options()
	if index < 0 or index >= options.size():
		return ""
	var option := options[index]
	var next_id := String(option.get("next", "__close__"))
	if next_id == "__close__":
		close_dialogue()
		return "__close__"
	current_node_id = next_id
	var node := get_current_node()
	if bool(node.get("journal", false)):
		QuestManager.journal_add(Loc.t("Spoke with %s.") % Loc.npc_instrumental(active_npc_id, _npc_display_name(active_npc_id)), "dialogue")
	apply_actions(node.get("actions", []))
	BlackBox.log("dialogue.node", {"npc": active_npc_id, "node": next_id})
	return next_id


# ---------- Выбор entry ----------

func _entry(dialogue_id: String) -> Dictionary:
	var dialogue: Variant = DB.get_dialogue(dialogue_id)
	return dialogue if dialogue is Dictionary else {}


## Все entries одного NPC; entries С условиями имеют приоритет над безусловными.
func _npc_entries(npc_id: String) -> Array[String]:
	var conditioned: Array[String] = []
	var plain: Array[String] = []
	for dialogue_id in DB.get_table("dialogues").keys():
		var entry: Dictionary = DB.get_table("dialogues")[dialogue_id]
		if String(entry.get("npc", "")) != npc_id:
			continue
		var conditions: Array = entry.get("entry_conditions", [])
		if conditions is Array and not conditions.is_empty():
			conditioned.append(String(dialogue_id))
		else:
			plain.append(String(dialogue_id))
	return conditioned + plain


func _select_entry(npc_id: String) -> String:
	for dialogue_id in _npc_entries(npc_id):
		var entry := _entry(dialogue_id)
		if evaluate_conditions(entry.get("entry_conditions", [])):
			return dialogue_id
	# Fallback: greeting_<npc_id> по конвенции P5 (обычно уже покрыт выше).
	var fallback := "greeting_%s" % npc_id
	if not _entry(fallback).is_empty():
		return fallback
	return ""


func _npc_display_name(npc_id: String) -> String:
	var scene := LocationManager.current_scene
	if scene != null:
		for npc in scene.npcs:
			if is_instance_valid(npc) and npc.npc_id == npc_id:
				return npc.display_name
	return npc_id


# ---------- Условия ----------

func evaluate_conditions(conditions: Variant) -> bool:
	if not (conditions is Array):
		return true
	for condition in conditions:
		if not (condition is Dictionary):
			continue
		if not _evaluate_one(condition):
			return false
	return true


func _evaluate_one(condition: Dictionary) -> bool:
	if condition.has("quest_id"):
		var state := String(QuestManager.get_state(String(condition["quest_id"])).get("state", "not_started"))
		return state == String(condition.get("state", "in_progress"))
	if condition.has("flag"):
		var value: Variant = condition.get("value", null)
		var flag: Variant = Game.world_flags.get(String(condition["flag"]), null)
		return flag == value
	if condition.has("item_id"):
		return QuestManager._party_item_count(String(condition["item_id"])) >= int(condition.get("min", 1))
	if condition.has("hero_level"):
		var ch := Game.get_active_character()
		return ch != null and ch.hero_level >= int(condition.get("min", 1))
	if condition.has("job_rank"):
		var ch := Game.get_active_character()
		if ch == null:
			return false
		var job := String(condition.get("job", "mage"))
		if job == "mage":
			return SpellData.rank_sufficient(ch.mage_rank(), String(condition.get("min", "Apprentice")))
		return false
	push_warning("DialogueManager: неизвестное условие %s — трактуется как false" % str(condition.keys()))
	return false


# ---------- Действия ----------

## Выполнить список действий. Возвращает {ok, errors: [String]} — отказ
## отдельных действий не прерывает остальные (журнал/флаги всё равно пишутся).
func apply_actions(actions: Variant) -> Dictionary:
	var errors: Array[String] = []
	if not (actions is Array):
		return {"ok": true, "errors": errors}
	for action in actions:
		if not (action is Dictionary):
			continue
		var result := _apply_one(action)
		if not result.is_empty():
			errors.append(result)
	return {"ok": errors.is_empty(), "errors": errors}


## Пустая строка — успех, иначе текст ошибки.
func _apply_one(action: Dictionary) -> String:
	var action_type := String(action.get("type", ""))
	match action_type:
		"start_quest":
			if not QuestManager.start_quest(String(action.get("quest_id", ""))):
				return "start_quest refused: %s" % String(action.get("quest_id", ""))
		"progress_quest":
			QuestManager.progress_objective(String(action.get("quest_id", "")),
					String(action.get("objective_type", "talk")),
					String(action.get("target", "")), int(action.get("count", 1)))
		"complete_quest":
			QuestManager.complete_quest(String(action.get("quest_id", "")))
		"give_item":
			var ch := Game.get_active_character()
			if ch == null or not ch.add_to_inventory(String(action.get("item_id", "")),
					int(action.get("count", 1))):
				return "give_item failed: inventory full"
		"take_item":
			var ch := Game.get_active_character()
			var item_id := String(action.get("item_id", ""))
			if ch == null or ch.inventory.count_item(item_id) < int(action.get("count", 1)):
				return "take_item failed: %s x%d not in inventory" % [item_id, int(action.get("count", 1))]
			ch.inventory.remove_item(item_id, int(action.get("count", 1)))
			Events.inventory_changed.emit()
		"give_gold":
			Game.add_gold(int(action.get("amount", 0)))
		"unlock_location":
			LocationManager.unlock_location(String(action.get("location_id", "")))
		"learn_spell":
			var ch := Game.get_active_character()
			if ch == null:
				return "learn_spell failed: no active character"
			var result := LearnSpellWindow.learn_for_gold(ch, String(action.get("spell_id", "")))
			if not bool(result.get("ok", false)):
				return "learn_spell failed: %s" % String(result.get("reason", "?"))
		"journal":
			QuestManager.journal_add(String(action.get("text", "")), "dialogue")
		"set_flag":
			Game.world_flags[String(action.get("flag", ""))] = action.get("value", true)
		_:
			return "unknown action type: %s" % action_type
	return ""
