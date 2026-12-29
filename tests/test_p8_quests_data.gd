# test_p8_quests_data.gd — данные квестов (P8 BLOCK 1): 4 квеста, стадии,
# objectives (target существуют в enemies/items/npc), rewards, roundtrip.
extends RefCounted


func run_all() -> void:
        _test_quests_table()
        _test_objective_targets()
        _test_rewards()
        _test_questdata_roundtrip()


func _quests() -> Dictionary:
        return DB.get_table("quests")


func _items() -> Dictionary:
        return DB.get_table("items")


func _npc_ids() -> Array[String]:
        var out: Array[String] = []
        for loc in DB.get_table("locations").values():
                for npc_def in loc.get("npcs", []):
                        out.append(String(npc_def.get("id", "")))
        return out


func _enemy_ids() -> Array:
        var out: Array = []
        for e in DB.get_table("enemies").values():
                out.append(String(e.get("id", "")))
        return out


func _test_quests_table() -> void:
        Assert.begin_case("p8_quests_data: 4 квеста, id/типы/stages структура")
        var quests := _quests()
        var expected := {"quest_rats_in_cellar": "side", "quest_ingredients_for_mira": "side",
                        "quest_guard_request": "side", "quest_pale_crystal": "main"}
        Assert.assert_eq(quests.size(), 4, "4 квеста (3 side + 1 main)")
        Assert.assert_true(quests.keys().size() == expected.size(), "множество id квестов")
        for quest_id in expected.keys():
                var raw: Dictionary = quests.get(quest_id, {})
                Assert.assert_true(not raw.is_empty(), "квест %s существует" % quest_id)
                Assert.assert_eq(String(raw.get("type", "")), expected[quest_id],
                                "%s: type == %s" % [quest_id, expected[quest_id]])
                var stages: Array = raw.get("stages", [])
                Assert.assert_true(stages.size() >= 2 and stages.size() <= 3,
                                "%s: стадий 2-3 (цепочки >3 — P9+)" % quest_id)
                for stage in stages:
                        Assert.assert_true(stage is Dictionary and stage.has("id"),
                                        "%s: стадия с id" % quest_id)
                        Assert.assert_false(String(stage.get("description", "")).is_empty(),
                                        "%s: стадия с description (подсказка «что делать»)" % quest_id)
                        var objectives: Array = stage.get("objectives", [])
                        Assert.assert_true(objectives.size() >= 1, "%s: стадии есть objectives" % quest_id)
                        for obj in objectives:
                                Assert.assert_true(QuestData.OBJECTIVE_TYPES.has(String(obj.get("type", ""))),
                                        "%s: objective type валиден (%s)" % [quest_id, obj.get("type")])
                                Assert.assert_true(int(obj.get("count", 0)) >= 1, "%s: objective count >= 1" % quest_id)
                Assert.assert_false(String(raw.get("journal_entry_on_start", "")).is_empty(),
                                "%s: journal_entry_on_start" % quest_id)
                Assert.assert_false(String(raw.get("journal_entry_on_complete", "")).is_empty(),
                                "%s: journal_entry_on_complete" % quest_id)
                Assert.assert_false(bool(raw.get("is_repeatable", false)), "%s: not repeatable (P8)" % quest_id)
                var conditions: Dictionary = raw.get("start_conditions", {})
                if quest_id == "quest_ingredients_for_mira":
                        Assert.assert_eq(String(conditions.get("quest_before", "")), "quest_rats_in_cellar",
                                        "ingredients: quest_before == quest_rats_in_cellar")
        Assert.end_case()


func _test_objective_targets() -> void:
        Assert.begin_case("p8_quests_data: все objective target существуют")
        var npc_ids := _npc_ids()
        for raw_quest in _quests().values():
                var quest_id := String(raw_quest.get("id", "?"))
                for stage in raw_quest.get("stages", []):
                        for obj in stage.get("objectives", []):
                                var obj_type := String(obj.get("type", ""))
                                var target := String(obj.get("target", ""))
                                match obj_type:
                                        "kill", "kill_and_collect":
                                                Assert.assert_true(_enemy_ids().has(target),
                                                        "%s: enemy '%s' в enemies.json" % [quest_id, target])
                                        "collect":
                                                Assert.assert_true(_items().has(target),
                                                        "%s: item '%s' в items.json" % [quest_id, target])
                                        "talk":
                                                Assert.assert_true(npc_ids.has(target),
                                                        "%s: talk target '%s' — npc_id локаций" % [quest_id, target])
                                        "reach":
                                                var locs: Array = DB.get_table("locations").keys()
                                                Assert.assert_true(locs.has(target),
                                                        "%s: reach '%s' — location" % [quest_id, target])
                                if obj_type == "kill_and_collect":
                                        Assert.assert_true(_items().has(String(obj.get("item", ""))),
                                                "%s: kill_and_collect item существует" % quest_id)
                var giver := String(raw_quest.get("quest_giver", ""))
                Assert.assert_true(npc_ids.has(giver), "%s: quest_giver '%s' — npc_id" % [quest_id, giver])
        Assert.end_case()


func _test_rewards() -> void:
        Assert.begin_case("p8_quests_data: rewards_on_complete (items/job_xp валидны)")
        for raw_quest in _quests().values():
                var quest_id := String(raw_quest.get("id", "?"))
                var rewards: Dictionary = raw_quest.get("rewards_on_complete", {})
                Assert.assert_true(int(rewards.get("xp", -1)) > 0, "%s: xp > 0" % quest_id)
                Assert.assert_true(int(rewards.get("gold", -1)) >= 0, "%s: gold >= 0" % quest_id)
                var job_xp: Dictionary = rewards.get("job_xp", {})
                Assert.assert_true(job_xp.has("fighter") and job_xp.has("mage"),
                                "%s: job_xp {fighter, mage}" % quest_id)
                for item in rewards.get("items", []):
                        Assert.assert_true(_items().has(String(item.get("item_id", ""))),
                                        "%s: reward item '%s' существует" % [quest_id, item.get("item_id")])
        var rats: Dictionary = _quests().get("quest_rats_in_cellar", {})
        var rewards: Dictionary = rats.get("rewards_on_complete", {})
        Assert.assert_eq(int(rewards.get("xp", 0)), 30, "rats: xp 30 (промпт)")
        Assert.assert_eq(int(rewards.get("gold", 0)), 25, "rats: gold 25 (промпт)")
        var crystal: Dictionary = _quests().get("quest_pale_crystal", {})
        Assert.assert_eq(int(crystal.get("rewards_on_complete", {}).get("xp", 0)), 100,
                        "pale_crystal: xp 100 (промпт)")
        Assert.end_case()


func _test_questdata_roundtrip() -> void:
        Assert.begin_case("p8_quests_data: QuestData.from_id/from_dict/to_dict roundtrip")
        Game.new_game(9001)
        var data := QuestData.from_id("quest_pale_crystal")
        Assert.assert_not_null(data, "from_id quest_pale_crystal")
        if data != null:
                Assert.assert_eq(data.display_name, "The Pale Crystal", "display_name")
                Assert.assert_eq(data.type, "main", "type main")
                Assert.assert_eq(data.stages.size(), 3, "3 стадии")
                Assert.assert_eq(data.objectives_of(1).size(), 1, "стадия 2: 1 objective")
                Assert.assert_eq(String(data.objectives_of(1)[0].get("type", "")), "kill_and_collect",
                                "стадия 2: kill_and_collect")
                Assert.assert_eq(String(data.objectives_of(1)[0].get("item", "")), "crystal_shard",
                                "kill_and_collect: item crystal_shard")
                Assert.assert_false(data.stage_text(0).is_empty(), "stage_text не пуст")
                var copy := QuestData.from_dict(QuestData.to_dict(data))
                Assert.assert_not_null(copy, "from_dict(to_dict)")
                Assert.assert_eq(copy.stages.size(), data.stages.size(), "roundtrip: стадии")
                Assert.assert_true(QuestData.from_id("no_such_quest") == null,
                                "неизвестный id -> null (правило 5)")
        Assert.end_case()
