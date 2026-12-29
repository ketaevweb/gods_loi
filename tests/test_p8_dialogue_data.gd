# test_p8_dialogue_data.gd — данные диалогов (P8 BLOCK 2): entries/nodes,
# next-цели, conditions quest_id, actions quest_id/item_id, npc покрывают мир.
extends RefCounted


func run_all() -> void:
        _test_entries_structure()
        _test_node_graph()
        _test_conditions_and_actions()


func _dialogues() -> Dictionary:
        return DB.get_table("dialogues")


func _world_npc_ids() -> Array[String]:
        var out: Array[String] = []
        for loc in DB.get_table("locations").values():
                for npc_def in loc.get("npcs", []):
                        out.append(String(npc_def.get("id", "")))
        return out


func _test_entries_structure() -> void:
        Assert.begin_case("p8_dialogue_data: 16 entries, npc/текст/nodes.start")
        var dialogues := _dialogues()
        Assert.assert_eq(dialogues.size(), 16, "16 entries (5 greeting_* + 11 квестовых/лорных)")
        var world_npcs := _world_npc_ids()
        for dialogue_id in dialogues.keys():
                var entry: Dictionary = dialogues[dialogue_id]
                var npc := String(entry.get("npc", ""))
                Assert.assert_true(world_npcs.has(npc),
                                "%s: npc '%s' — id NPC локаций" % [dialogue_id, npc])
                Assert.assert_false(String(entry.get("text", "")).is_empty(),
                                "%s: fallback-текст (legacy DialogueWindow)" % dialogue_id)
                var nodes: Dictionary = entry.get("nodes", {})
                Assert.assert_true(nodes is Dictionary and not nodes.is_empty(),
                                "%s: nodes не пусты" % dialogue_id)
                Assert.assert_true(nodes.has("start"), "%s: есть узел start" % dialogue_id)
                var start: Dictionary = nodes.get("start", {})
                Assert.assert_false(String(start.get("text", "")).is_empty(),
                                "%s: start-узел с текстом" % dialogue_id)
                for conditions in entry.get("entry_conditions", []):
                        Assert.assert_true(not (conditions is Dictionary and conditions.has("quest_id"))
                                        or DB.get_quest(String(conditions["quest_id"])).has("id"),
                                "%s: entry_conditions quest_id существует" % dialogue_id)
        # У каждого мирового NPC есть хотя бы один entry.
        for npc_id in world_npcs:
                var found := false
                for entry in dialogues.values():
                        if String(entry.get("npc", "")) == npc_id:
                                found = true
                                break
                Assert.assert_true(found, "NPC '%s' покрыт dialogues.json" % npc_id)
        # P5-конвенция: dialogue_id из locations.json существует.
        for loc in DB.get_table("locations").values():
                for npc_def in loc.get("npcs", []):
                        Assert.assert_true(dialogues.has(String(npc_def.get("dialogue_id", "#"))),
                                        "%s: dialogue_id из locations.json существует" % npc_def.get("id"))
        Assert.end_case()


func _test_node_graph() -> void:
        Assert.begin_case("p8_dialogue_data: все next ведут в узлы или __close__")
        for dialogue_id in _dialogues().keys():
                var nodes: Dictionary = _dialogues()[dialogue_id].get("nodes", {})
                for node_id in nodes.keys():
                        var node: Dictionary = nodes[node_id]
                        var options: Array = node.get("options", [])
                        var next_in_node := String(node.get("next", ""))
                        Assert.assert_true(options.size() > 0 or not next_in_node.is_empty(),
                                        "%s/%s: options или next" % [dialogue_id, node_id])
                        for option in options:
                                var next_id := String(option.get("next", ""))
                                Assert.assert_true(next_id == "__close__" or nodes.has(next_id),
                                        "%s/%s: next '%s' валиден" % [dialogue_id, node_id, next_id])
        Assert.end_case()


func _test_conditions_and_actions() -> void:
        Assert.begin_case("p8_dialogue_data: conditions quest_id + actions валидны")
        var item_ids: Array = DB.get_table("items").keys()
        for dialogue_id in _dialogues().keys():
                var nodes: Dictionary = _dialogues()[dialogue_id].get("nodes", {})
                for node_id in nodes.keys():
                        var node: Dictionary = nodes[node_id]
                        for option in node.get("options", []):
                                for condition in option.get("conditions", []):
                                        if condition is Dictionary and condition.has("quest_id"):
                                                Assert.assert_true(DB.get_quest(String(condition["quest_id"])).has("id"),
                                                        "%s/%s: условие quest_id существует" % [dialogue_id, node_id])
                        for action in node.get("actions", []):
                                var action_type := String(action.get("type", ""))
                                if action.has("quest_id"):
                                        Assert.assert_true(DB.get_quest(String(action["quest_id"])).has("id"),
                                                "%s/%s: действие quest_id существует" % [dialogue_id, node_id])
                                if action.has("item_id"):
                                        Assert.assert_true(item_ids.has(String(action["item_id"])),
                                                "%s/%s: действие item_id существует" % [dialogue_id, node_id])
                                Assert.assert_true(["start_quest", "progress_quest", "complete_quest",
                                        "give_item", "take_item", "give_gold", "unlock_location",
                                        "learn_spell", "journal", "set_flag"].has(action_type),
                                        "%s/%s: тип действия '%s' поддерживается" % [dialogue_id, node_id, action_type])
        # Специфичные проверки промпта: offer-узлы стартуют квесты; hand_over забирает.
        var guard_nodes: Dictionary = _dialogues()["greeting_guard"]["nodes"]
        Assert.assert_true(String(guard_nodes["quest_offer"]["actions"][0].get("quest_id", "")) == "quest_guard_request",
                        "guard quest_offer: start_quest quest_guard_request")
        var mira_offer: Dictionary = _dialogues()["mira_rats_offer"]["nodes"]["start"]
        Assert.assert_true(String(mira_offer["actions"][0].get("quest_id", "")) == "quest_rats_in_cellar",
                        "mira_rats_offer: start_quest quest_rats_in_cellar")
        var guard_done: Dictionary = _dialogues()["guard_quest_done"]["nodes"]["hand_over"]
        Assert.assert_true(String(guard_done["actions"][0].get("item_id", "")) == "wolf_pelt",
                        "guard_quest_done/hand_over: take_item wolf_pelt")
        Assert.end_case()
