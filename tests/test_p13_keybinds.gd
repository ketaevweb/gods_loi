# test_p13_keybinds.gd — P13 BLOCK 4: KEY REBINDING (ControlsWindow).
# set_keybind: замена клавиш, InputMap обновлён СРАЗУ (без перезапуска),
# ЛКМ-interact остаётся, ALT-действия сохраняют модификатор; reset к дефолтам;
# save/load переживает перезапуск (settings.json); не-ребиндируемые действия
# отклоняются; ControlsWindow: 16 строк, ловля клавиши, Esc = отмена режима
# (окно остаётся), «Сбросить по умолчанию».
extends RefCounted

const WIN_SCRIPT: String = "res://scripts/ui/ControlsWindow.gd"


func run_all() -> void:
        await _frames(2)
        _test_set_keybind_and_input_map()
        _test_guards_and_alt()
        _test_save_load()
        await _test_controls_window_ui()


func _frames(count: int) -> void:
        for i in range(count):
                await Engine.get_main_loop().process_frame


func _action_has_physical_key(action: String, keycode: Key) -> bool:
        for ev in InputMap.action_get_events(action):
                var key := ev as InputEventKey
                if key != null and key.physical_keycode == keycode:
                        return true
        return false


## 4а: set_keybind → InputMap сразу; reset → дефолты.
func _test_set_keybind_and_input_map() -> void:
        Assert.begin_case("p13_keybinds: set_keybind(interact, F) — InputMap сразу, ЛКМ остаётся")
        Settings.reset_keybinds()  # гигиена
        Assert.assert_true(_action_has_physical_key("interact", KEY_E), "дефолт: interact = E")
        Assert.assert_true(Settings.set_keybind("interact", [KEY_F]), "set_keybind вернул true")
        Assert.assert_true(_action_has_physical_key("interact", KEY_F), "interact = F (сразу)")
        Assert.assert_false(_action_has_physical_key("interact", KEY_E), "старая E удалена")
        # ЛКМ остаётся hardcoded (решение P13).
        var has_mouse := false
        for ev in InputMap.action_get_events("interact"):
                if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
                        has_mouse = true
        Assert.assert_true(has_mouse, "ЛКМ-interact остался")
        # Ребинд «во время игры» — без перезапуска (проверено выше: тот же прогон).
        # Дефолты для остальных не задеты.
        Assert.assert_true(_action_has_physical_key("move_up", KEY_W), "move_up не задет")
        # Reset — E вернулась.
        Settings.reset_keybinds()
        Assert.assert_true(_action_has_physical_key("interact", KEY_E), "reset: E вернулась")
        Assert.assert_false(_action_has_physical_key("interact", KEY_F), "reset: F удалена")
        Assert.assert_true(_action_has_physical_key("inventory", KEY_TAB), "reset: multi-key inventory = I+Tab")
        Assert.end_case()


## 4б: гейты (не-ребиндируемые/пустые/битые) и ALT-модификатор.
func _test_guards_and_alt() -> void:
        Assert.begin_case("p13_keybinds: гейты set_keybind + ALT сохраняется")
        Assert.assert_false(Settings.set_keybind("debug_levelup", [KEY_F2]), "debug_levelup НЕ ребиндится")
        Assert.assert_false(Settings.set_keybind("rotate_camera", [KEY_R]), "rotate_camera НЕ ребиндится")
        Assert.assert_false(Settings.set_keybind("interact", []), "пустой список -> false")
        Assert.assert_false(Settings.set_keybind("unknown_action", [KEY_Z]), "неизвестное действие -> false")
        # ALT-действие: клавиша меняется, alt_pressed сохраняется (мануал p.8).
        Assert.assert_true(Settings.set_keybind("stats", [KEY_X]), "stats -> X")
        var found_alt := false
        for ev in InputMap.action_get_events("stats"):
                var key := ev as InputEventKey
                if key != null and key.physical_keycode == KEY_X and key.alt_pressed:
                        found_alt = true
        Assert.assert_true(found_alt, "stats = ALT+X (alt сохранён)")
        Settings.reset_keybinds()
        Assert.end_case()


## 4в: keybinds переживают save/load settings.json.
func _test_save_load() -> void:
        Assert.begin_case("p13_keybinds: save/load — keybinds выживают, переживают «перезапуск»")
        Assert.assert_true(Settings.set_keybind("camp", [KEY_V]), "camp -> V")
        Assert.assert_true(Settings.save_settings(), "settings.json записан")
        Assert.assert_true(Settings.load_settings(), "settings.json прочитан (эмуляция перезапуска)")
        # В новом «запуске» InputMap строится из _ready — здесь вручную, как в _ready.
        Settings._register_input_map()
        Assert.assert_true(_action_has_physical_key("camp", KEY_V), "camp = V после перезапуска")
        Assert.assert_false(_action_has_physical_key("camp", KEY_C), "старая C удалена")
        Settings.reset_keybinds()
        Settings.save_settings()
        Assert.end_case()


## 4г: ControlsWindow — 16 строк, ловля клавиши, Esc-отмена, reset.
func _test_controls_window_ui() -> void:
        Assert.begin_case("p13_keybinds: ControlsWindow — 16 действий, ловля, Esc-отмена")
        Settings.reset_keybinds()
        var win: Node = (load(WIN_SCRIPT) as GDScript).new()
        Engine.get_main_loop().root.add_child(win)
        ModalStack.push(win)
        await _frames(2)
        Assert.assert_eq(win._rows.size(), 16, "16 действий в списке")
        Assert.assert_false(ModalStack.top() != win, "окно верхнее в ModalStack")
        # Ловля: «Изменить» на interact → подсказка; клавиша F через _unhandled_input.
        win._begin_waiting("interact")
        await _frames(1)
        Assert.assert_eq(String(win._waiting_action), "interact", "режим ловли включён")
        var catch_label: Label = win._rows["interact"].get("catch_label")
        Assert.assert_true(String(catch_label.text).length() > 0, "подсказка «Нажмите новую клавишу...» показана")
        var key_event := InputEventKey.new()
        key_event.physical_keycode = KEY_F
        key_event.pressed = true
        key_event.echo = false
        win._unhandled_input(key_event)
        await _frames(1)
        Assert.assert_true(_action_has_physical_key("interact", KEY_F), "ловля: F назначена")
        Assert.assert_eq(String(win._waiting_action), "", "режим ловли завершён")
        Assert.assert_true(is_instance_valid(win) and win.is_inside_tree(), "окно осталось открытым")
        # Esc в режиме ловли — ОТМЕНА, окно остаётся (промпт P13).
        win._begin_waiting("interact")
        await _frames(1)
        var esc_event := InputEventKey.new()
        esc_event.physical_keycode = KEY_ESCAPE
        esc_event.pressed = true
        win._unhandled_input(esc_event)
        await _frames(1)
        Assert.assert_eq(String(win._waiting_action), "", "Esc: режим ловли отменён")
        Assert.assert_true(is_instance_valid(win) and win.is_inside_tree(), "Esc в ловле НЕ закрыл окно")
        Assert.assert_true(_action_has_physical_key("interact", KEY_F), "отмена не откатила F (назначена ранее)")
        # «Сбросить по умолчанию».
        win._on_reset_pressed()
        await _frames(1)
        Assert.assert_true(_action_has_physical_key("interact", KEY_E), "reset в окне: E вернулась")
        # Back — закрытие.
        win.close()
        await _frames(2)
        Assert.assert_false(ModalStack.is_any_open(), "ModalStack пуст после закрытия")
        Assert.end_case()
