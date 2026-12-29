# test_p8_microfixes.gd — BLOCK 0 P8 (приёмка P7): метки сундука разнесены,
# Mira отодвинута от Elena, 5 крыс, клирик в лесу, bread price задокументирован,
# подсказка Spellbook.
extends RefCounted


func run_all() -> void:
        await _test_chest_labels()
        await _test_npc_positions()
        await _test_enemy_spawns()
        _test_bread_price()
        await _test_spellbook_hint()


func _enter_castle() -> LocationScene:
        Game.new_game(1100)
        LocationManager.parent = Engine.get_main_loop().root
        LocationManager.enter_location("castle", true)
        await _frames(2)
        return LocationManager.current_scene


func _test_chest_labels() -> void:
        Assert.begin_case("p8_microfixes: сундук — два Label3D на разных высотах (BLOCK 0.1)")
        var scene := await _enter_castle()
        Assert.assert_eq(scene.chests_spawned.size(), 1, "1 сундук")
        if scene.chests_spawned.is_empty():
                Assert.end_case()
                return
        var chest := scene.chests_spawned[0]
        var name_label := chest.get_node_or_null("NameLabel") as Label3D
        var hint_label := chest.get_node_or_null("InfoLabel") as Label3D
        Assert.assert_not_null(name_label, "NameLabel существует")
        Assert.assert_not_null(hint_label, "InfoLabel существует")
        if name_label != null and hint_label != null:
            Assert.assert_true(String(name_label.text).contains("Storage chest"),
                            "название 'Storage chest' в NameLabel")
            Assert.assert_true(String(hint_label.text).contains("E"),
                            "подсказка 'E — open' в InfoLabel")
            Assert.assert_true(absf(name_label.position.y - hint_label.position.y) >= 0.3,
                            "Y-разнос меток >= 0.3 (0.6 vs 1.05)")
            Assert.assert_false(name_label.position.is_equal_approx(hint_label.position),
                            "метки не в одной позиции (наложения нет)")
        Assert.end_case()


func _test_npc_positions() -> void:
        Assert.begin_case("p8_microfixes: Elena/Mira раздвинуты (BLOCK 0.2)")
        var scene := await _enter_castle()
        var elena: NPC = null
        var mira: NPC = null
        for npc in scene.npcs:
                if npc.npc_id == "trader":
                        elena = npc
                if npc.npc_id == "mira":
                        mira = npc
        Assert.assert_not_null(elena, "Elena в сцене")
        Assert.assert_not_null(mira, "Mira в сцене")
        if elena != null and mira != null:
                var dist := (elena as Node3D).global_position.distance_to((mira as Node3D).global_position)
                Assert.assert_true(dist >= 8.0,
                                "дистанция Elena-Mira >= 8 юнитов (было ~5.3 — подписи сливались на карте)")
        Assert.end_case()


func _test_enemy_spawns() -> void:
        Assert.begin_case("p8_microfixes: 5 крыс в замке, клирик Мортаргорна в лесу")
        var scene := await _enter_castle()
        var rats := 0
        for enemy_node in scene.enemies_spawned:
                if (enemy_node as EnemyPlaceholder).enemy_id == "rat":
                        rats += 1
        Assert.assert_eq(rats, 5, "5 крыс (kill-objective квеста достижим без респауна)")
        LocationManager.enter_location("forest", true)
        await _frames(2)
        var forest := LocationManager.current_scene
        var clerics := 0
        for enemy_node in forest.enemies_spawned:
                if (enemy_node as EnemyPlaceholder).enemy_id == "mortagorn_cleric":
                        clerics += 1
        Assert.assert_eq(clerics, 1, "1 Cleric of Mortagorn в лесу (quest_pale_crystal stage 2)")
        Assert.end_case()


func _test_bread_price() -> void:
        Assert.begin_case("p8_microfixes: bread buy 3g — price_override задокументирован")
        # bread value 3, у Elena price_override 2 -> buy = round(2*1.5) = 3g.
        # НЕ баг: анти-арбитраж P7 (sell = 0.5*value = 2 < buy 3). Решение в STATUS.
        Assert.assert_eq(TradeManager.buy_price("trader_elena", "bread"), 3,
                        "bread buy_price == 3 (override 2 x1.5)")
        Assert.assert_eq(TradeManager.sell_price("trader_elena", "bread"), 2,
                        "bread sell_price == 2 (0.5*value=3 -> round 2)")
        Assert.assert_true(TradeManager.buy_price("trader_elena", "bread")
                        > TradeManager.sell_price("trader_elena", "bread"),
                        "buy > sell — арбитраж закрыт")
        Assert.end_case()


func _test_spellbook_hint() -> void:
        Assert.begin_case("p8_microfixes: Spellbook — подсказка про Orlof (BLOCK 0.4)")
        Game.new_game(1101)
        var window := SpellbookWindow.new()
        Engine.get_main_loop().root.add_child(window)
        await _frames(2)
        var found := _find_label(window, "Talk to Magister Orlof")
        Assert.assert_true(found, "подсказка 'Talk to Magister Orlof...' в окне книги")
        window.close()
        await _frames(1)
        Assert.end_case()


func _find_label(node: Node, needle: String) -> bool:
        for child in node.get_children():
                var label := child as Label
                if label != null and String(label.text).contains(needle):
                        return true
                if _find_label(child, needle):
                        return true
        return false


func _frames(count: int) -> void:
        for i in range(count):
                await Engine.get_main_loop().process_frame
