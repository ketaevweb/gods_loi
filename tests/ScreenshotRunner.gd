# ScreenshotRunner — визуальные доказательства этапа (P4.6 -> P5).
# Отдельная сцена (не TestRunner): не смешивает ассерты со скриншотами.
#
# РЕЖИМЫ ЗАПУСКА (поведение 4.7.2 проверено, см. docs/TESTING.md):
# 1) РЕАЛЬНЫЙ РЕНДЕР (рекомендуется, песочница):
#      Xvfb :99 -screen 0 1280x720x24 -nolisten tcp &
#      DISPLAY=:99 godot --rendering-method gl_compatibility \
#          --rendering-driver opengl3 res://tests/ScreenshotRunner.tscn
#    Mesa llvmpipe (software GL 4.5) даёт настоящие пиксели — не чёрный кадр.
# 2) HEADLESS: godot --headless res://tests/ScreenshotRunner.tscn
#    get_image() == null (задокументировано) — режим smoke-безопасности.
#
# СЦЕНАРИИ P5 (17): 01_menu / 02_world (замок днём) / 03_stats (Ervin lvl 14
# по мануалу) / 04_inventory (+preview SubViewport) / 05_equipment /
# 06_rmb_menu (меню ПРИВЯЗАНО к ячейке — фикс приёмки P4.6) / 07_esc_menu /
# 08_options / 10_castle_day (вид на замок) / 11_castle_night (фонари) /
# 12_forest / 13_compass (HUD) / 14_local_map (с заметкой) / 15_world_map
# (жёлтая руна) / 16_npc_dialogue / 17_animals.
# Самопроверка: _report_pixels считает уникальные квантованные цвета кадра.
extends Node

const SHOT_DIR: String = "user://screenshots"
const PIXEL_STEP: int = 16       # сетка сэмплирования self-check
const COLOR_QUANT: int = 32      # квантование канала (8 уровней)

var _saved: int = 0
var _world: Node = null


func _ready() -> void:
        await get_tree().process_frame
        DirAccess.make_dir_recursive_absolute(SHOT_DIR)
        Game.new_game(12345)
        # Мир как после New Game: настоящий WorldRoot, замок через LocationManager.
        _world = (load("res://scripts/world/WorldRoot.gd") as GDScript).new()
        add_child(_world)
        await _frames(6)
        await _run_all()
        _cleanup()
        print("[ScreenshotRunner] готово: %d скриншотов в %s" % [_saved, SHOT_DIR])
        await _frames(2)
        get_tree().quit(0)


func _run_all() -> void:
        await _shot_menu()
        await _shot_world()
        await _shot_castle_day()
        await _shot_stats()
        await _shot_inventory()
        await _shot_equipment()
        await _shot_rmb_menu()
        await _shot_compass()
        await _shot_npc_dialogue()
        await _shot_local_map()
        await _shot_world_map()
        await _shot_animals()
        await _shot_esc_menu()
        await _shot_options()
        await _shot_castle_night()
        await _shot_forest()


# ---------- Сценарии ----------

func _shot_menu() -> void:
        var menu: Node = (load("res://scripts/ui/MainMenu.gd") as GDScript).new()
        add_child(menu)
        await _frames(3)
        await shot("01_menu")
        menu.queue_free()
        await _frames(2)


## 02_world — общий вид замка после New Game (спавн, камера по умолчанию).
func _shot_world() -> void:
        await _frames(4)
        await shot("02_world")


## 10_castle_day — вид ОТ ВОРОТ в замок: игрок у северных ворот, смотрит на юг
## (донжон, фонари, деревья, знамёна). Требование промпта: «вид от ворот».
func _shot_castle_day() -> void:
        var scene := LocationManager.current_scene
        if scene == null:
                return
        _world._player.global_position = Vector3(0.0, 1.0, -24.0)
        _world._yaw = PI  # взгляд на юг: донжон, фонарный ряд, деревья
        _world._pitch = -0.05
        await _frames(6)
        await shot("10_castle_day")


func _shot_stats() -> void:
        # Ervin lvl 14 с цифрами мануала (стр. 9) — как F9×13, но напрямую.
        Game.set_active(1)
        Game.set_stats_for_test(14, 30, 10, 18, 45, 21)
        _world._open_stats_window()
        await _frames(3)
        await shot("03_stats")


func _shot_inventory() -> void:
        _close_top()  # StatsWindow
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


## 06_rmb_menu — меню ПРИВЯЗАНО к первой ячейке (фикс приёмки P4.6:
## раньше позиционировалось у «застывшего» курсора с clamp-смещением).
func _shot_rmb_menu() -> void:
        var inv: Variant = ModalStack.top()
        if inv == null:
                return
        var ch := Game.get_active_character()
        var stacks := ch.inventory.get_all_stacks()
        if stacks.is_empty():
                return
        var anchor := Vector2(-1, -1)
        if inv._grid.get_child_count() > 0:
                var cell := inv._grid.get_child(0) as Control
                if cell != null:
                        anchor = cell.get_global_rect().position + Vector2(30.0, 0.0)
        inv._open_cell_menu(ch, stacks[0], 0, anchor)
        await _frames(2)
        await shot("06_rmb_menu")
        inv._menu_panel.visible = false


## 13_compass — HUD с компасом (правый верхний угол, мануал p.8).
func _shot_compass() -> void:
        _close_top()  # инвентарь
        await _frames(2)
        _world._yaw = PI * 0.5  # взгляд на запад — N уходит вправо
        await _frames(4)
        await shot("13_compass")


## 16_npc_dialogue — диалог со стражником поверх замка.
func _shot_npc_dialogue() -> void:
        var scene := LocationManager.current_scene
        if scene == null or scene.npcs.is_empty():
                return
        _world._player.global_position = (scene.npcs[0] as NPC).global_position + Vector3(1.2, 0.0, 0.8)
        _world._yaw = PI * 1.5
        await _frames(3)
        _world._open_dialogue_window(scene.npcs[0])
        await _frames(3)
        await shot("16_npc_dialogue")
        ModalStack.pop()
        await _frames(2)


## 14_local_map — Alt+M с заметкой (добавлена программно, как ЛКМ-путь).
func _shot_local_map() -> void:
        _world._open_local_map_window()
        await _frames(3)
        var map: Variant = ModalStack.top()
        if map != null and map is LocalMapWindow:
                map._add_note(Vector2(6.0, -20.0), "Gate watch")
                await _frames(2)
        await shot("14_local_map")
        ModalStack.pop()
        await _frames(2)


## 15_world_map — Alt+W: обе локации, жёлтая руна на текущей.
func _shot_world_map() -> void:
        _world._open_world_map_window()
        await _frames(3)
        await shot("15_world_map")
        ModalStack.pop()
        await _frames(2)


## 17_animals — курицы/собака/мыши в замке (вид с южной части).
func _shot_animals() -> void:
        _world._player.global_position = Vector3(0.0, 1.0, 8.0)
        _world._yaw = PI  # взгляд на юг: курицы (6..8, 14..16), собака, мыши
        _world._pitch = -0.15
        await _frames(6)
        await shot("17_animals")


func _shot_esc_menu() -> void:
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


## 11_castle_night — 21:00: тёмный ambient, фонари включены (F12-путь = advance).
## Камера у фонарного ряда (грядка ламп (±4, -6..8)), взгляд на север —
## видны столбы с тёплым светом и ворота.
func _shot_castle_night() -> void:
        _world._player.global_position = Vector3(0.0, 1.0, -12.0)
        _world._yaw = 0.0
        _world._pitch = -0.05
        Game.advance_time(60 * 14 + 30)  # ~19:10 -> 21:40 гарантированно ночь
        await _frames(6)
        await shot("11_castle_night")


## 12_forest — переход в лес (is_from_load=true: без autosave/+10 мин).
func _shot_forest() -> void:
        LocationManager.enter_location("forest", true)
        await _frames(6)
        await shot("12_forest")


func _cleanup() -> void:
        # Автосейв от входа в замок — артефакт съёмки, не оставляем.
        if SaveSystem.slot_exists(SaveSystem.AUTOSAVE_SLOT):
                SaveSystem.delete_slot(SaveSystem.AUTOSAVE_SLOT)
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

func _close_top() -> void:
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
