# playtest_p7.gd — полный флоу P7 (промпт 5.2) на РЕАЛЬНОМ WorldRoot:
# New Game -> замок (autosave) -> Trader Elena: TradeWindow -> Buy minor_heal_potion
# (gold 100 -> 62, предмет в сумке) -> Sell bread (gold +2) -> Magister Orlof:
# Learn magic_missile за 60 (gold -> 2) + отказ fire_bolt (нужны 100) ->
# Alchemist Mira: AlchemyWindow -> Craft minor_heal_potion из стартовых трав
# (детерминированный исход, обе ветви валидны) -> StatsWindow -> Spellbook ->
# Cast heal (mp списан) -> бой с крысой: Lyra кастует fire_bolt -> victory ->
# Save/load roundtrip: заклинания и инвентарь сохранены.
# Кнопки жмутся через ТЕ ЖЕ обработчики, что клики (документировано в TESTING.md).
extends RefCounted


func run_all() -> void:
        Assert.begin_case("playtest_p7: new_game -> замок -> autosave -> NPC P7 в сцене")
        Game.new_game(12345)
        var world: Node = (load("res://scripts/world/WorldRoot.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(world)
        await _frames(4)
        Assert.assert_eq(Game.current_location, "castle", "стартовая локация castle")
        var scene := LocationManager.current_scene
        Assert.assert_not_null(scene, "LocationScene замка в дереве")
        Assert.assert_eq(scene.npcs.size(), 4, "4 NPC: guard/Elena/Orlof/Mira")
        var trader_npc: NPC = null
        for npc in scene.npcs:
                if npc.npc_id == "trader":
                        trader_npc = npc
        Assert.assert_not_null(trader_npc, "Trader Elena найдена")
        Assert.assert_eq(trader_npc.trader_id, "trader_elena", "у Elena trader_id")
        Assert.assert_true(SaveSystem.slot_exists(SaveSystem.AUTOSAVE_SLOT), "autosave создан")
        Assert.end_case()

        await _trade_step(world, trader_npc)
        await _learn_step(world)
        await _alchemy_step(world)
        await _spellbook_step(world)
        await _battle_fire_bolt_step(world)
        await _save_load_step(world)
        _cleanup(world)


# ---------- Шаг 1: торговля (TradeWindow Buy/Sell) ----------

func _trade_step(world: Node, trader_npc: NPC) -> void:
        Assert.begin_case("playtest_p7: Elena -> TradeWindow -> Buy potion -> Sell bread")
        world._player.global_position = (trader_npc as Node3D).global_position + Vector3(1.0, 0.0, 0.0)
        await _frames(2)
        _send_action("interact")
        await _frames(3)
        var dialogue: DialogueWindow = world._dialogue_window
        Assert.assert_not_null(dialogue, "диалог Elena открыт (E)")
        Assert.assert_true(ModalStack.is_any_open(), "диалог в ModalStack")
        dialogue._on_trade_pressed()  # тот же обработчик, что кнопка Trade
        await _frames(2)
        var trade: TradeWindow = ModalStack.top()
        Assert.assert_true(trade is TradeWindow, "TradeWindow сверху стека (поверх диалога)")
        Assert.assert_eq(trade.trader_id, "trader_elena", "trader_id передан окну")
        var gold_before := Game.gold  # 100
        var inv_before: int = Game.get_active_character().inventory.count_item("minor_heal_potion")
        trade._on_buy_pressed("minor_heal_potion")  # тот же путь, что кнопка Buy
        await _frames(2)
        Assert.assert_eq(Game.gold, gold_before - 38, "gold 100 -> 62 (buy 38)")
        Assert.assert_eq(Game.get_active_character().inventory.count_item("minor_heal_potion"),
                        inv_before + 1, "minor_heal_potion в сумке")
        # Sell: у героя есть стартовый bread x3 -> продаём 1.
        var sell_gold := Game.gold
        trade._set_mode("sell")
        await _frames(1)
        Assert.assert_true(trade._sell_tab_btn.button_pressed, "вкладка Sell активна")
        trade._on_sell_pressed("bread")
        await _frames(2)
        Assert.assert_eq(Game.gold, sell_gold + 2, "sell bread: gold +2")
        Assert.assert_eq(TradeManager.get_trader_gold("trader_elena"), 538 - 2,
                        "золото Elena 538 -> 536 (sell)")
        # Esc закрывает верхнее окно (Trade), диалог остаётся под ним.
        _send_action("pause")
        await _frames(2)
        Assert.assert_false(ModalStack.top() is TradeWindow, "Esc закрыл TradeWindow")
        Assert.assert_true(ModalStack.is_any_open(), "диалог ещё открыт под окном")
        if ModalStack.top() is DialogueWindow:
                (ModalStack.top() as DialogueWindow)._close()
        await _frames(2)
        Assert.assert_false(ModalStack.is_any_open(), "диалог закрыт — стек пуст")
        Assert.end_case()


# ---------- Шаг 2: обучение у мага (LearnSpellWindow) ----------

func _learn_step(world: Node) -> void:
        Assert.begin_case("playtest_p7: Orlof -> Learn magic_missile (60) + отказ fire_bolt (100)")
        Game.set_active(3)  # kael — без стартовой магии
        var scene := LocationManager.current_scene
        var orlof: NPC = null
        for npc in scene.npcs:
                if npc.npc_id == "orlof":
                        orlof = npc
        Assert.assert_not_null(orlof, "Magister Orlof в замке")
        world._player.global_position = (orlof as Node3D).global_position + Vector3(1.0, 0.0, 0.0)
        await _frames(2)
        _send_action("interact")
        await _frames(3)
        var dialogue: DialogueWindow = world._dialogue_window
        Assert.assert_not_null(dialogue, "диалог Orlof открыт")
        dialogue._on_learn_pressed()  # кнопка Learn
        await _frames(2)
        var learn: Node = ModalStack.top()
        Assert.assert_true(learn is LearnSpellWindow, "LearnSpellWindow сверху стека")
        var kael := Game.get_active_character()
        var gold_before := Game.gold  # 62 после торговли
        var result := LearnSpellWindow.learn_for_gold(kael, "magic_missile")  # 60
        Assert.assert_true(bool(result.get("ok", false)), "learn magic_missile ok")
        Assert.assert_eq(Game.gold, gold_before - 60, "gold -60")
        Assert.assert_true(kael.spells_known.has("magic_missile"), "kael знает magic_missile")
        # Недостаток золота: fire_bolt стоит 100, у нас 2.
        var refused := LearnSpellWindow.learn_for_gold(kael, "fire_bolt")
        Assert.assert_false(bool(refused.get("ok", true)), "fire_bolt отказ (нужно 100)")
        Assert.assert_true(String(refused.get("reason", "")).contains("needs gold"),
                        "причина needs gold")
        if ModalStack.top() is DialogueWindow:
                (ModalStack.top() as DialogueWindow)._close()
        elif ModalStack.is_any_open():
                ModalStack.pop()  # LearnSpellWindow, затем диалог
                await _frames(1)
                if ModalStack.top() is DialogueWindow:
                        (ModalStack.top() as DialogueWindow)._close()
        await _frames(2)
        Assert.end_case()


# ---------- Шаг 3: алхимия у Mira (AlchemyWindow) ----------

func _alchemy_step(world: Node) -> void:
        Assert.begin_case("playtest_p7: Mira -> AlchemyWindow -> Craft minor_heal_potion")
        Game.set_active(3)  # kael: стартовые herb_bloodroot x2
        var scene := LocationManager.current_scene
        var mira: NPC = null
        for npc in scene.npcs:
                if npc.npc_id == "mira":
                        mira = npc
        Assert.assert_not_null(mira, "Alchemist Mira в замке")
        world._player.global_position = (mira as Node3D).global_position + Vector3(1.0, 0.0, 0.0)
        await _frames(2)
        _send_action("interact")
        await _frames(3)
        var dialogue: DialogueWindow = world._dialogue_window
        Assert.assert_not_null(dialogue, "диалог Mira открыт")
        dialogue._on_alchemy_pressed()  # кнопка Alchemy
        await _frames(2)
        var alchemy: Node = ModalStack.top()
        Assert.assert_true(alchemy is AlchemyWindow, "AlchemyWindow сверху стека")
        var kael := Game.get_active_character()
        Assert.assert_true(AlchemyManager.can_craft(kael, "r_minor_heal_potion"),
                        "стартовые травы дают can_craft")
        var herbs_before: int = kael.inventory.count_item("herb_bloodroot")  # 2
        var potion_before: int = kael.inventory.count_item("minor_heal_potion")
        var result := AlchemyManager.craft(kael, "r_minor_heal_potion")
        Assert.assert_true(bool(result.get("ok", false)), "craft выполнен (окно craft-кнопки)")
        if bool(result.get("success", false)):
                Assert.assert_eq(kael.inventory.count_item("minor_heal_potion"), potion_before + 1,
                                "успех: зелье создано")
                Assert.assert_eq(kael.inventory.count_item("herb_bloodroot"), 0,
                                "успех: обе травы списаны")
        else:
                Assert.assert_eq(kael.inventory.count_item("herb_bloodroot"), herbs_before - 1,
                                "провал: потеряна половина (1 из 2)")
        Assert.assert_true(String(BlackBox.dump_tail(20)).contains("alchemy.craft"),
                        "alchemy.craft в blackbox")
        if ModalStack.top() is DialogueWindow:
                (ModalStack.top() as DialogueWindow)._close()
        elif ModalStack.is_any_open():
                ModalStack.pop()
                await _frames(1)
                if ModalStack.top() is DialogueWindow:
                        (ModalStack.top() as DialogueWindow)._close()
        await _frames(2)
        Assert.end_case()


# ---------- Шаг 4: книга заклинаний (SpellbookWindow, Cast heal) ----------

func _spellbook_step(world: Node) -> void:
        Assert.begin_case("playtest_p7: StatsWindow -> Spellbook -> Cast heal (mp списан)")
        Game.set_active(2)  # lyra знает heal
        var lyra := Game.get_active_character()
        world._open_stats_window()  # Alt+I путь
        await _frames(2)
        var stats: Node = ModalStack.top()
        Assert.assert_true(stats != null and stats.has_method("_on_spellbook_pressed"),
                        "StatsWindow открыта, кнопка Spellbook доступна")
        stats._on_spellbook_pressed()  # кнопка Spellbook
        await _frames(2)
        var book: Node = ModalStack.top()
        Assert.assert_true(book is SpellbookWindow, "SpellbookWindow поверх статистики")
        lyra.hp = maxi(1, lyra.hp - 30)  # раним для лечения
        var hp_before := lyra.hp
        var mp_before := lyra.mp
        book._on_cast_pressed("heal")  # кнопка Cast
        await _frames(2)
        Assert.assert_true(lyra.hp > hp_before, "heal вылечил")
        Assert.assert_eq(mp_before - lyra.mp, 10, "mp -10 (mana_cost heal)")
        Assert.assert_true(String(book._result_label.text).contains("healed"),
                        "строка результата в окне")
        # damage-заклинание вне боя — Info, не Cast.
        var book_win := book as SpellbookWindow
        Assert.assert_not_null(book_win, "тип окна")
        _send_action("pause")  # Esc — закрывает Spellbook
        await _frames(2)
        Assert.assert_false(ModalStack.top() is SpellbookWindow, "Esc закрыл книгу")
        if ModalStack.top() is CanvasLayer and ModalStack.top().has_method("close"):
                (ModalStack.top() as CanvasLayer).call("close")  # StatsWindow
        await _frames(2)
        Assert.assert_false(ModalStack.is_any_open(), "стек пуст")
        Assert.end_case()


# ---------- Шаг 5: бой с кастом fire_bolt ----------

func _battle_fire_bolt_step(world: Node) -> void:
        Assert.begin_case("playtest_p7: бой с крысой — Lyra кастует fire_bolt -> victory")
        var scene := LocationManager.current_scene
        var rat: EnemyPlaceholder = scene.enemies_spawned[0]
        Game.set_active(2)  # lyra — она кастует
        # Инициатива = dex: даём Lyra первый ход (крыса умирает от fire_bolt —
        # без этого бой кончается до её очереди: атака бойцов 200+ vs hp 20).
        Game.party[2].dex = 99
        Game.party[2].recalc_stats()
        world._player.global_position = rat.global_position + Vector3(1.0, 0.0, 0.0)
        await _frames(2)
        _send_action("interact")
        await _frames(4)
        var battle: BattleScene = world._battle_scene
        Assert.assert_true(world._battle_active, "бой начат")
        Assert.assert_not_null(battle, "BattleScene создана")
        var fire_bolt_seen := [false]
        var guard := 0
        while not battle.manager.finished and guard < 30:
                guard += 1
                await _wait_player_turn(battle)
                if battle.manager.finished:
                        break
                var actor: Variant = battle.manager.current_actor
                if actor != null and actor.character != null and actor.character.data.id == "lyra":
                        # Каст fire_bolt ТОЙ ЖЕ кнопкой, что попап заклинаний
                        # (single -> цель): _on_target_chosen — метод BattleUI.
                        battle._ui._on_target_chosen(0, "fire_bolt")
                        await _frames(50)
                        fire_bolt_seen[0] = true
                else:
                        battle._on_player_action_chosen({"type": "attack", "target_idx": 0})
                        await _frames(50)
        Assert.assert_true(battle.manager.finished, "бой завершён")
        Assert.assert_eq(battle.manager.result, "victory", "victory")
        Assert.assert_true(fire_bolt_seen[0], "Lyra кастовала fire_bolt в бою")
        battle._ui.end_screen_closed.emit("load_autosave")
        await _frames(6)
        Assert.assert_false(world._battle_active, "мир восстановлен после победы")
        Assert.end_case()


# ---------- Шаг 6: save/load roundtrip ----------

func _save_load_step(world: Node) -> void:
        Assert.begin_case("playtest_p7: save/load — заклинания и инвентарь сохранены")
        var kael := Game.party[3]
        var herbs := kael.inventory.count_item("herb_bloodroot")
        var potions := kael.inventory.count_item("minor_heal_potion")
        var saved := SaveSystem.save_slot(3)
        Assert.assert_true(saved, "слот 3 сохранён")
        # Мутируем состояние после сейва: "выучим" fire_bolt напрямую в книгу —
        # загрузка слота обязана откатить это изменение.
        if not kael.spells_known.has("fire_bolt"):
                kael.spells_known.append("fire_bolt")
        Assert.assert_true(kael.spells_known.has("fire_bolt"), "мутировано до загрузки")
        Assert.assert_true(SaveSystem.load_slot(3), "слот 3 загружен (Game.deserialize внутри)")
        await _frames(1)
        var kael2 := Game.party[3]
        Assert.assert_true(kael2.spells_known.has("magic_missile"),
                        "выученное magic_missile пережило сейв")
        Assert.assert_false(kael2.spells_known.has("fire_bolt"),
                        "мутация после сейва откатилась (fire_bolt не в книге из сейва)")
        Assert.assert_eq(kael2.inventory.count_item("herb_bloodroot"), herbs, "травы из сейва")
        Assert.assert_eq(kael2.inventory.count_item("minor_heal_potion"), potions,
                        "зелья (купленное/скрафченное) из сейва")
        SaveSystem.delete_slot(3)
        Assert.end_case()


func _cleanup(world: Node) -> void:
        if SaveSystem.slot_exists(SaveSystem.AUTOSAVE_SLOT):
                SaveSystem.delete_slot(SaveSystem.AUTOSAVE_SLOT)
        world.queue_free()
        await _frames(2)


# ---------- Утилиты ----------

func _wait_player_turn(battle: Node) -> void:
        var wait := 0
        while not battle.manager.finished and wait < 600:
                var actor: Variant = battle.manager.current_actor
                if actor != null and actor.is_player_side and not battle._busy:
                        return
                wait += 1
                await _frames(1)


func _send_action(action_name: String) -> void:
        var ev := InputEventAction.new()
        ev.action = action_name
        ev.pressed = true
        Input.parse_input_event(ev)


func _frames(count: int) -> void:
        for i in range(count):
                await Engine.get_main_loop().process_frame
