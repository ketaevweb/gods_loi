# ScreenshotRunner — визуальные доказательства этапа (P4.6, блок 2).
# Отдельная сцена (не TestRunner): не смешивает ассерты со скриншотами.
#
# РЕЖИМЫ ЗАПУСКА (поведение 4.7.2 проверено, см. docs/TESTING.md):
# 1) РЕАЛЬНЫЙ РЕНДЕР (рекомендуется, песочница):
#      Xvfb :99 -screen 0 1280x720x24 -nolisten tcp &
#      DISPLAY=:99 godot --rendering-method gl_compatibility \
#          --rendering-driver opengl3 res://tests/ScreenshotRunner.tscn
#    Mesa llvmpipe (software GL 4.5) даёт настоящие пиксели — не чёрный кадр.
# 2) HEADLESS: godot --headless res://tests/ScreenshotRunner.tscn
#    RenderingServer фиктивный: get_viewport().get_texture().get_image()
#    возвращает NULL (не чёрный PNG — проверено на 4.7.2); runner корректно
#    переживает и доходит до конца. Режим smoke-безопасности, не для приёмки.
#
# СЦЕНАРИИ (8 основных + 2 субвьюпорта):
#   01_menu / 02_world / 03_stats (Ervin lvl 14 по мануалу) / 04_inventory
#   (+04_inventory_preview SubViewport) / 05_equipment / 06_rmb_menu /
#   07_esc_menu / 08_options (+08_options из меню Esc).
# Самопроверка: _report_pixels считает уникальные квантованные цвета кадра —
# «ПОДОЗРИТЕЛЬНО одноцветный» помечает чёрные/пустые скрины (headless).
extends Node

const SHOT_DIR: String = "user://screenshots"
const PIXEL_STEP: int = 16       # сетка сэмплирования self-check
const COLOR_QUANT: int = 32      # квантование канала (8 уровней)

var _saved: int = 0
var _world: Variant = null


func _ready() -> void:
        await get_tree().process_frame
        DirAccess.make_dir_recursive_absolute(SHOT_DIR)
        Game.new_game(12345)
        await _run_all()
        print("[ScreenshotRunner] готово: %d скриншотов в %s" % [_saved, SHOT_DIR])
        await _frames(2)
        get_tree().quit(0)


func _run_all() -> void:
        await _shot_menu()
        await _shot_world()
        await _shot_stats()
        await _shot_inventory()
        await _shot_equipment()
        await _shot_rmb_menu()
        await _shot_esc_menu()
        await _shot_options()
        await _cleanup()


# ---------- Сценарии ----------

func _shot_menu() -> void:
        # Явный тип: GDScript.new() возвращает Variant (ловушка 4.7.2, как в P4.5).
        var menu: Node = (load("res://scripts/ui/MainMenu.gd") as GDScript).new()
        add_child(menu)
        await _frames(3)
        await shot("01_menu")
        menu.queue_free()
        await _frames(2)


func _shot_world() -> void:
        # Мир как после New Game: небо, пол, кубы-ориентиры, капсула игрока,
        # PartyHUD; тестовые GroundItem'ы iron_dagger/potion/bread.
        _world = (load("res://scripts/world/TestBoot.gd") as GDScript).new()
        add_child(_world)
        await _frames(6)
        await shot("02_world")


func _shot_stats() -> void:
        # Ervin lvl 14 с цифрами мануала (стр. 9) — как F9×13, но напрямую.
        Game.set_active(1)
        Game.set_stats_for_test(14, 30, 10, 18, 45, 21)
        _world._open_stats_window()
        await _frames(3)
        await shot("03_stats")


func _shot_inventory() -> void:
        _world_close_top()  # StatsWindow -> EscMenu... нет: pop() снимает верхнее окно
        await _frames(2)
        _world._open_inventory_window()
        await _frames(4)
        await shot("04_inventory")
        # SubViewport превью отдельным кадром (в headless он чёрный — Р1).
        var sv := _find_subviewport(ModalStack.top())
        if sv != null:
                await shot_subviewport("04_inventory_preview", sv)


func _shot_equipment() -> void:
        var inv := ModalStack.top()
        if inv == null:
                return
        inv._on_equipment_pressed()  # тот же путь, что кнопка Equipment в окне
        await _frames(3)
        await shot("05_equipment")
        ModalStack.pop()  # обратно к инвентарю
        await _frames(2)


func _shot_rmb_menu() -> void:
        var inv: Variant = ModalStack.top()
        if inv == null:
                return
        var ch := Game.get_active_character()
        var stacks := ch.inventory.get_all_stacks()
        if stacks.is_empty():
                return
        inv._open_cell_menu(ch, stacks[0], 0)  # тот же путь, что ПКМ по ячейке
        await _frames(2)
        await shot("06_rmb_menu")
        inv._menu_panel.visible = false


func _shot_esc_menu() -> void:
        _world_close_top()  # закрыть инвентарь
        await _frames(2)
        _world._open_esc_menu()
        await _frames(3)
        await shot("07_esc_menu")


func _shot_options() -> void:
        # Options ИЗ EscMenu (тот же путь, что кнопка Options).
        _world._on_esc_options()
        await _frames(3)
        await shot("08_options")
        ModalStack.pop()  # OptionsWindow
        await _frames(1)
        ModalStack.pop()  # EscMenu
        await _frames(1)


func _cleanup() -> void:
        if _world != null and is_instance_valid(_world):
                _world.queue_free()
        await _frames(3)


# ---------- Съёмка ----------

## Кадр основного viewport. В headless frame_post_draw не приходит — ждём
## только при живом рендере (иначе прогон зависает).
func shot(name: String) -> void:
        if DisplayServer.get_name() != "headless":
                await RenderingServer.frame_post_draw
        var img: Image = get_viewport().get_texture().get_image()
        if img == null:
                print("[SHOT] %s -> ОШИБКА: get_image() == null" % name)
                return
        _save_and_report(name, img)


func shot_subviewport(name: String, sv: SubViewport) -> void:
        if DisplayServer.get_name() != "headless":
                await RenderingServer.frame_post_draw
        var img: Image = sv.get_texture().get_image()
        if img == null:
                print("[SHOT] %s -> ОШИБКА: get_image() == null" % name)
                return
        _save_and_report(name, img)


func _save_and_report(name: String, img: Image) -> void:
        var path := "%s/%s.png" % [SHOT_DIR, name]
        var err := img.save_png(path)
        if err == OK:
                _saved += 1
                print("[SHOT] %s -> %s" % [name, path])
        else:
                print("[SHOT] %s -> ОШИБКА сохранения (код %d)" % [name, err])
        _report_pixels(name, img)


## Self-check кадра: сколько уникальных квантованных цветов на сетке сэмплов.
## 0–2 — «ПОДОЗРИТЕЛЬНО одноцветный» (headless-чёрный или пустой кадр);
## 4+ — кадр осмысленный (текст/панели/3D дают много переходов).
func _report_pixels(name: String, img: Image) -> void:
        var w := img.get_width()
        var h := img.get_height()
        var colors := {}
        var samples := 0
        for y in range(0, h, PIXEL_STEP):
                for x in range(0, w, PIXEL_STEP):
                        var c := img.get_pixel(x, y)
                        var key := "%d/%d/%d" % [int(c.r8 / COLOR_QUANT), int(c.g8 / COLOR_QUANT), int(c.b8 / COLOR_QUANT)]
                        colors[key] = true
                        samples += 1
        var verdict := "осмысленный" if colors.size() >= 4 else "ПОДОЗРИТЕЛЬНО одноцветный"
        print("[SHOT-CHK] %s: %d уникальных цветов из %d сэмплов — %s" % [
                name, colors.size(), samples, verdict,
        ])


# ---------- Утилиты ----------

func _world_close_top() -> void:
        if ModalStack.is_any_open():
                ModalStack.pop()


func _find_subviewport(window: Variant) -> SubViewport:
        if window == null:
                return null
        var container: Node = window._preview_container
        if container == null:
                return null
        for child in container.get_children():
                if child is SubViewport:
                        return child
        return null


func _frames(count: int) -> void:
        for i in range(count):
                await get_tree().process_frame
