# test_p9_formation.gd — формация (P9 BLOCK 3): оверрайды Game.formation,
# ряд = оверрайд -> default_row, BattleScene._row_for, панель BattleUI.
extends RefCounted


func run_all() -> void:
        _test_game_helpers()
        _test_battle_row_override()
        _test_battle_ui_panel()


func _test_game_helpers() -> void:
        Assert.begin_case("p9_formation: Game.formation_row_for/set_formation_row")
        Game.new_game(9100)
        Assert.assert_eq(Game.formation_row_for("ervin"), -1, "без оверрайда — −1")
        Game.set_formation_row("ervin", 1)
        Assert.assert_eq(Game.formation_row_for("ervin"), 1, "оверрайд записан")
        Game.set_formation_row("ervin", 0)
        Assert.assert_eq(Game.formation_row_for("ervin"), 0, "оверрайд обновлён")
        Game.set_formation_row("kael", 1)
        Assert.assert_eq(Game.formation.size(), 2, "два оверрайда в поле")
        # Сериализация: оверрайды едут с сейвом.
        var snapshot := Game.serialize()
        Game.new_game(9101)
        Assert.assert_true(Game.formation.is_empty(), "new_game сбрасывает formation")
        Game.deserialize(snapshot)
        Assert.assert_eq(Game.formation_row_for("ervin"), 0, "оверрайды восстановлены")
        Assert.end_case()


func _test_battle_row_override() -> void:
        Assert.begin_case("p9_formation: BattleScene._row_for — оверрайд > default_row")
        Game.new_game(9102)
        var scene: Node = (load("res://scripts/battle/BattleScene.gd") as GDScript).new()
        var ch := Game.get_active_character()
        var base_row: int = ch.data.default_row
        Assert.assert_eq(scene._row_for(ch), base_row, "без оверрайда — default_row")
        Game.set_formation_row(ch.data.id, 1 - base_row)
        Assert.assert_eq(scene._row_for(ch), 1 - base_row, "оверрайд применён")
        scene.free()
        Assert.end_case()


func _test_battle_ui_panel() -> void:
        Assert.begin_case("p9_formation: BattleUI — кнопка Formation, панель открывается")
        Game.new_game(9103)
        var ui: Node = (load("res://scripts/ui/BattleUI.gd") as GDScript).new()
        add_child_to_root(ui)
        var btn: Button = ui.get("_formation_btn")
        Assert.assert_not_null(btn, "кнопка Formation в меню боя")
        Assert.assert_eq(btn.text, "Formation", "подпись Formation (locale=en)")
        ui._on_formation_pressed()
        Assert.assert_true(ui.formation_panel_visible(), "панель формации открывается")
        ui._close_formation_panel()
        Assert.assert_false(ui.formation_panel_visible(), "панель закрывается")
        ui.free()
        Assert.end_case()


func add_child_to_root(node: Node) -> void:
        Engine.get_main_loop().root.add_child(node)
