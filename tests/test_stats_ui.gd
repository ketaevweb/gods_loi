# test_stats_ui.gd — BLOCK 0 (P5): пропорциональность HP/Mana баров.
#
# ИСТОРИЯ (приёмка P4.6): «Health 183/183 — бар ~70%». Пиксельный замер
# 03_stats.png показал: ЗАЛИВКИ пропорциональны (ratio = hp/max_hp = 1.0,
# заливка 180px = вся ширина бара), но бары имели РАЗНУЮ ширину из-за
# подписей-значений («183/183» шире «65%») — полный HP выглядел «~70%»
# при сравнении с XP-баром. Решение: ratio-бары сохранены (max_value == 1.0),
# геометрия выровнена (фиксированная ширина значений 64px).
extends RefCounted


func run_all() -> void:
        await _test_full_hp_is_full_bar()
        await _test_damage_ratio()
        await _test_switch_character_updates()
        await _test_equip_vit_updates()
        await _test_uniform_geometry()


func _frames(count: int) -> void:
        for i in range(count):
                await Engine.get_main_loop().process_frame


func _make_window() -> Node:
        var window: Node = (load("res://scripts/ui/StatsWindow.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(window)
        await _frames(2)
        return window


func _drop_window(window: Node) -> void:
        # Тест не пушит окно в ModalStack — снимаем напрямую (pop() освободил бы
        # чужое верхнее окно, если стек не пуст).
        ModalStack.remove(window)
        window.queue_free()
        await _frames(1)


## Ervin lvl 14 (183/183, 72/72): value == max_value == 1.0 (полный бар).
func _test_full_hp_is_full_bar() -> void:
        Assert.begin_case("stats_ui: полный HP/Mana = полный бар (183/183, 72/72)")
        Game.new_game(12345)
        Game.set_active(1)
        Game.set_stats_for_test(14, 30, 10, 18, 45, 21)
        var ch := Game.get_active_character()
        Assert.assert_eq(ch.max_hp, 183, "калибровка: max_hp 183 (мануал стр. 9)")
        Assert.assert_eq(ch.max_mp, 72, "калибровка: max_mp 72")
        var window := await _make_window()
        Assert.assert_eq(window._hp_bar.max_value, 1.0, "max_value == 1.0 (ratio-семантика)")
        Assert.assert_approx(window._hp_bar.value, 1.0, 0.0001, "183/183 -> бар заполнен на 100%")
        Assert.assert_approx(window._mp_bar.value, 1.0, 0.0001, "72/72 -> бар заполнен на 100%")
        await _drop_window(window)
        Assert.end_case()


## Урон 100/183: ratio ≈ 0.546 (бар пропорционален значению).
func _test_damage_ratio() -> void:
        Assert.begin_case("stats_ui: после урона бар пропорционален (100/183 ≈ 0.546)")
        Game.new_game(12345)
        Game.set_active(1)
        Game.set_stats_for_test(14, 30, 10, 18, 45, 21)
        var ch := Game.get_active_character()
        ch.hp = 100
        var window := await _make_window()
        print("[probe-damage] ch.hp=", ch.hp, " ch.max_hp=", ch.max_hp,
                        " bar.value=", window._hp_bar.value, " bar.max=", window._hp_bar.max_value,
                        " text=", window._hp_value.text)
        Assert.assert_approx(window._hp_bar.value, 100.0 / 183.0, 0.001,
                        "ratio == hp/max_hp (100/183)")
        Assert.assert_eq(window._hp_value.text, "100/183", "текст значения синхронен")
        await _drop_window(window)
        Assert.end_case()


## Смена активного героя: Vivien (120/120) -> бар полный; обратно Ervin.
func _test_switch_character_updates() -> void:
        Assert.begin_case("stats_ui: смена героя обновляет бары")
        Game.new_game(12345)
        Game.set_active(1)
        Game.set_stats_for_test(14, 30, 10, 18, 45, 21)
        var window := await _make_window()
        var vivien := Game.party[0]
        Assert.assert_true(vivien.max_hp > 0, "Vivien жива (max_hp > 0)")
        vivien.hp = floori(vivien.max_hp / 2.0)
        # Настоящий путь UI: Game.set_active эмитит active_character_changed,
        # StatsWindow перечитывает активного героя.
        Game.set_active(0)
        await _frames(1)
        Assert.assert_approx(window._hp_bar.value, 0.5, 0.001, "Vivien с половинным HP -> 0.5")
        Game.set_active(1)
        await _frames(1)
        Assert.assert_approx(window._hp_bar.value, 1.0, 0.0001, "возврат к Ervin (полный) -> 1.0")
        await _drop_window(window)
        Assert.end_case()


## Equip +vit (plate_armor): max_hp растёт, при полном HP бар снова 1.0
## (ratio-семантика не требует трогать max_value — проверяем оба факта).
func _test_equip_vit_updates() -> void:
        Assert.begin_case("stats_ui: equip +vit растит max_hp, бар остаётся корректным")
        Game.new_game(12345)
        Game.set_active(1)
        Game.set_stats_for_test(14, 30, 10, 18, 45, 21)
        var ch := Game.get_active_character()
        var max_before := ch.max_hp
        var window := await _make_window()
        Assert.assert_true(ch.add_to_inventory("plate_armor", 1), "plate_armor в сумке")
        Assert.assert_true(ch.equip_from_inventory("plate_armor"), "plate_armor надет")
        Assert.assert_true(ch.max_hp > max_before,
                        "max_hp вырос (+2 vit): %d -> %d" % [max_before, ch.max_hp])
        window._refresh()
        Assert.assert_eq(window._hp_bar.max_value, 1.0, "max_value не трогаем (всегда 1.0)")
        ch.hp = ch.max_hp
        window._refresh()
        Assert.assert_approx(window._hp_bar.value, 1.0, 0.0001,
                        "полный HP при новом max_hp -> бар 100%")
        await _drop_window(window)
        Assert.end_case()


## Геометрия (суть жалобы приёмки): у всех значений фиксированная ширина 64px —
## все бары окна имеют одинаковую ширину и правую границу.
func _test_uniform_geometry() -> void:
        Assert.begin_case("stats_ui: единая ширина значений (фикс геометрии баров)")
        Game.new_game(12345)
        var window := await _make_window()
        Assert.assert_eq(window._hp_value.custom_minimum_size.x, 64.0, "значение HP — 64px")
        Assert.assert_eq(window._mp_value.custom_minimum_size.x, 64.0, "значение Mana — 64px")
        Assert.assert_eq(window._food_value.custom_minimum_size.x, 64.0, "значение Food — 64px")
        Assert.assert_eq(window._water_value.custom_minimum_size.x, 64.0, "значение Water — 64px")
        Assert.assert_eq(window._xp_value.custom_minimum_size.x, 64.0, "значение XP — 64px")
        # Все бары 0..1 — единая ratio-семантика.
        Assert.assert_eq(window._hp_bar.max_value, 1.0, "hp бар 0..1")
        Assert.assert_eq(window._food_bar.max_value, 1.0, "food бар 0..1")
        Assert.assert_eq(window._water_bar.max_value, 1.0, "water бар 0..1")
        await _drop_window(window)
        Assert.end_case()
