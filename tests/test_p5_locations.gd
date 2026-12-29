# test_p5_locations.gd — локации (P5, блоки 1/2/6): загрузка данных, вход,
# переход через выход, автосейв при входе / отсутствие при загрузке (6.4),
# открытые локации (world_flags).
extends RefCounted

const SLOT0_BEFORE: String = "user://saves/slot_0.json"


func run_all() -> void:
        await _test_location_data_loads()
        await _test_location_enter()
        await _test_player_lands_on_floor()
        await _test_location_transition_via_exit()
        await _test_autosave_on_enter()
        await _test_autosave_not_on_load()
        await _test_unknown_location_rejected()


func _frames(count: int) -> void:
        for i in range(count):
                await Engine.get_main_loop().process_frame


func _attach_manager() -> void:
        LocationManager.parent = Engine.get_main_loop().root


func _read_slot0_text() -> String:
        if not FileAccess.file_exists(SLOT0_BEFORE):
                return ""
        return FileAccess.get_file_as_string(SLOT0_BEFORE)


func _delete_slot0() -> void:
        if SaveSystem.slot_exists(SaveSystem.AUTOSAVE_SLOT):
                SaveSystem.delete_slot(SaveSystem.AUTOSAVE_SLOT)


## locations.json: castle + forest; все exit-цели существуют; npc.dialogue_id
## есть в dialogues.json; ground_items ссылаются на items.json; map_position 0..1.
func _test_location_data_loads() -> void:
        Assert.begin_case("p5_locations: locations.json валиден и согласован")
        var table: Dictionary = DB.get_table("locations")
        Assert.assert_true(table.has("castle"), "локация castle есть")
        Assert.assert_true(table.has("forest"), "локация forest есть")
        var dialogues: Dictionary = DB.get_table("dialogues")
        var items: Dictionary = DB.get_table("items")
        for id in table:
                var data := LocationData.from_dict(table[id])
                Assert.assert_eq(data.id, String(id), "поле id совпадает с ключом таблицы")
                Assert.assert_true(data.map_position.x >= 0.0 and data.map_position.x <= 1.0
                                and data.map_position.y >= 0.0 and data.map_position.y <= 1.0,
                                "%s: map_position в 0..1" % id)
                for exit_def in data.exits:
                        var to_id := String(exit_def.get("to_location", ""))
                        Assert.assert_true(table.has(to_id), "%s: exit '%s' ссылается на существующую локацию" % [id, to_id])
                for npc_def in data.npcs:
                        var dialogue_id := String(npc_def.get("dialogue_id", ""))
                        Assert.assert_true(dialogues.has(dialogue_id),
                                        "%s: npc '%s' -> dialogue '%s' существует" % [id, npc_def.get("id", "?"), dialogue_id])
                for ground_def in data.ground_items:
                        var item_id := String(ground_def.get("item_id", ""))
                        Assert.assert_true(items.has(item_id), "%s: ground item '%s' существует в items.json" % [id, item_id])
        var castle := LocationData.from_dict(table["castle"])
        Assert.assert_eq(castle.builder, "castle", "builder castle")
        Assert.assert_eq(castle.npcs.size(), 4, "castle: 4 NPC (стражник, торговец, маг, алхимик — P7)")
        Assert.assert_false(castle.time_locked, "castle: time_locked=false на P5")
        var forest := LocationData.from_dict(table["forest"])
        Assert.assert_eq(forest.builder, "forest", "builder forest")
        Assert.assert_eq(forest.animals.size(), 2, "forest: 2 вида животных (змеи, бабочки)")
        Assert.end_case()


## enter_location("castle"): сцена в дереве, current_location обновлён,
## NPC/животные/предметы заспавнены.
func _test_location_enter() -> void:
        Assert.begin_case("p5_locations: enter_location('castle') строит мир")
        _attach_manager()
        Game.new_game(12345)
        Assert.assert_true(LocationManager.enter_location("castle", false), "enter_location вернул true")
        await _frames(2)
        var scene := LocationManager.current_scene
        Assert.assert_not_null(scene, "LocationScene создана")
        if scene != null:
                Assert.assert_true(scene.is_inside_tree(), "сцена в дереве")
                Assert.assert_eq(Game.current_location, "castle", "Game.current_location == castle")
                Assert.assert_eq(scene.npcs.size(), 4, "4 NPC в сцене (P7: + Orlof, Mira)")
                Assert.assert_eq(scene.animals.size(), 6, "6 животных (3 курицы+1 собака+2 мыши)")
                Assert.assert_eq(scene.enemies_spawned.size(), 5, "5 крыс (P8: квест «Rats in the Cellar» — kill 5)")
                Assert.assert_eq(scene.exits.size(), 1, "1 выход в лес")
                var ground_count: int = Engine.get_main_loop().root.get_tree().get_nodes_in_group("ground_items").size()
                Assert.assert_eq(ground_count, 0, "0 предметов на земле (P7 BLOCK 0.4: набор переехал в сундук)")
                var chest_count: int = Engine.get_main_loop().root.get_tree().get_nodes_in_group("chests").size()
                Assert.assert_eq(chest_count, 1, "1 сундук в замке (P7 BLOCK 0.4)")
                Assert.assert_true(scene.sun != null, "солнце создано")
                Assert.assert_true(scene.lamps.size() >= 6, "фонари созданы (>=6)")
        # Чистим мир после кейса (не мешаем следующим модулям).
        LocationManager.current_scene = null
        LocationManager.parent = null
        for child in Engine.get_main_loop().root.get_children():
                if child is LocationScene:
                        child.queue_free()
        await _frames(2)
        Assert.end_case()


## РЕГРЕССИЯ P5 (баг «провал сквозь пол», пойман скриншотами): коллизия пола —
## под StaticBody3D; игрок с высоты обязан приземлиться на y≈0, а не падать в
## бесконечность (physics_process работает и в headless — тест детерминирован).
func _test_player_lands_on_floor() -> void:
        Assert.begin_case("p5_locations: игрок приземляется на пол (коллизия пола)")
        var world: Node = (load("res://scripts/world/WorldRoot.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(world)
        Game.new_game(12345)
        LocationManager.enter_location("castle", false)
        await _frames(2)
        # Подбрасываем игрока на 5 м с нулевой скоростью; после 90 кадров
        # физики он обязан стоять на полу (замер: y=0 к кадру 60).
        var player: CharacterBody3D = world._player
        player.velocity = Vector3.ZERO
        player.global_position = Vector3(0.0, 5.0, 10.0)
        for i in range(90):
                await Engine.get_main_loop().physics_frame
        var y := player.global_position.y
        Assert.assert_true(y > -0.6 and y < 2.0,
                        "игрок на полу (y=%.2f, а не в бесконечном падении)" % y)
        Assert.assert_true(player.is_on_floor(), "is_on_floor() == true")
        # Лес: пол с коллизией тоже.
        LocationManager.enter_location("forest", false)
        await _frames(2)
        player.velocity = Vector3.ZERO
        player.global_position = Vector3(0.0, 5.0, 25.0)
        for i in range(90):
                await Engine.get_main_loop().physics_frame
        y = player.global_position.y
        Assert.assert_true(y > -0.6 and y < 2.0, "лес: игрок на полу (y=%.2f)" % y)
        world.queue_free()
        await _frames(2)
        LocationManager.current_scene = null
        LocationManager.parent = null
        for child in Engine.get_main_loop().root.get_children():
                if child is LocationScene:
                        child.queue_free()
        await _frames(2)
        Assert.end_case()


## Переход: exit_triggered от сцены -> enter_location(forest) -> castle -> forest.
func _test_location_transition_via_exit() -> void:
        Assert.begin_case("p5_locations: переход castle -> forest через exit_triggered")
        _attach_manager()
        Game.new_game(12345)
        LocationManager.enter_location("castle", false)
        await _frames(2)
        var scene := LocationManager.current_scene
        Assert.assert_not_null(scene, "стартовая сцена (castle)")
        if scene != null:
                scene.exit_triggered.emit("forest")
                await _frames(2)
                Assert.assert_eq(Game.current_location, "forest", "current_location == forest")
                Assert.assert_eq(LocationManager.current_scene.location_data.id, "forest",
                                "новая сцена построена (forest)")
                Assert.assert_eq(LocationManager.current_scene.npcs.size(), 1, "1 NPC (отшельник)")
                Assert.assert_eq(LocationManager.current_scene.enemies_spawned.size(), 5,
                                "5 врагов: 4 волка + Mortagorn cleric (P8: quest_pale_crystal)")
        # Обратно: сцена forest -> exit -> castle.
        LocationManager.current_scene.exit_triggered.emit("castle")
        await _frames(2)
        Assert.assert_eq(Game.current_location, "castle", "возврат: current_location == castle")
        LocationManager.current_scene = null
        LocationManager.parent = null
        for child in Engine.get_main_loop().root.get_children():
                if child is LocationScene:
                        child.queue_free()
        await _frames(2)
        Assert.end_case()


## Автосейв (6.4): enter castle -> slot_0 создан; enter forest -> содержимое
## обновлено (time/location меняются — сравниваем ТЕКСТ файла).
func _test_autosave_on_enter() -> void:
        Assert.begin_case("p5_autosave: autosave при каждом enter_location (не при load)")
        _attach_manager()
        _delete_slot0()
        Game.new_game(12345)
        LocationManager.enter_location("castle", false)
        await _frames(2)
        Assert.assert_true(SaveSystem.slot_exists(SaveSystem.AUTOSAVE_SLOT),
                        "после New Game slot_0.json создан")
        var text_castle := _read_slot0_text()
        Assert.assert_true(text_castle.contains("\"castle\""), "автосейв содержит castle")
        LocationManager.enter_location("forest", false)
        await _frames(2)
        var text_forest := _read_slot0_text()
        Assert.assert_false(text_forest.is_empty(), "после перехода в лес slot_0 существует")
        Assert.assert_true(text_forest != text_castle, "содержимое автосейва обновлено при переходе")
        Assert.assert_true(text_forest.contains("\"forest\""), "автосейв теперь содержит forest")
        # Чистим: слот 0 — пользовательский, после теста не оставляем мусор.
        _delete_slot0()
        LocationManager.current_scene = null
        LocationManager.parent = null
        for child in Engine.get_main_loop().root.get_children():
                if child is LocationScene:
                        child.queue_free()
        await _frames(2)
        Assert.end_case()


## 6.4: load_slot -> enter_location(is_from_load=true) -> автосейв НЕ перезаписан
## (защита от бесконечного цикла save/load).
func _test_autosave_not_on_load() -> void:
        Assert.begin_case("p5_autosave: загрузка сейва НЕ перезаписывает автосейв")
        _attach_manager()
        _delete_slot0()
        Game.new_game(12345)
        LocationManager.enter_location("castle", false)
        await _frames(2)
        LocationManager.enter_location("forest", false)
        await _frames(2)
        var before_load := _read_slot0_text()
        Assert.assert_false(before_load.is_empty(), "pre: автосейв есть")
        # Ручной сейв слота 2 и загрузка.
        Assert.assert_true(SaveSystem.save_slot(2), "save_slot(2)")
        Assert.assert_true(SaveSystem.load_slot(2), "load_slot(2)")
        # Мир после загрузки: enter_location с is_from_load=true (как делает WorldRoot).
        LocationManager.enter_location(Game.current_location, true)
        await _frames(2)
        Assert.assert_eq(Game._loading_from_save, false, "флаг загрузки погашен enter_location")
        var after_load := _read_slot0_text()
        Assert.assert_eq(after_load, before_load, "slot_0 НЕ перезаписан при загрузке")
        # Уборка слотов теста.
        SaveSystem.delete_slot(2)
        _delete_slot0()
        LocationManager.current_scene = null
        LocationManager.parent = null
        for child in Engine.get_main_loop().root.get_children():
                if child is LocationScene:
                        child.queue_free()
        await _frames(2)
        Assert.end_case()


## Неизвестная локация — false + warning, игра не падает.
func _test_unknown_location_rejected() -> void:
        Assert.begin_case("p5_locations: неизвестная локация -> false")
        Assert.assert_false(LocationManager.enter_location("dungeon_of_doom", false),
                        "enter_location('dungeon_of_doom') == false")
        Assert.end_case()
