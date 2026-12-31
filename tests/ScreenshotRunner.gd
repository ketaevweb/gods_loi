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
        # P10: скриншоты снимаются в русской локали (язык по умолчанию).
        Settings.values["locale"] = "ru"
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
        # P6: бой — старт/таргет/удар/победа/поражение/формации/кастер.
        await _shot_battle_start()
        await _shot_battle_target()
        await _shot_battle_action()
        await _shot_battle_victory()
        await _shot_battle_defeat()
        await _shot_battle_formation()
        await _shot_battle_caster()  # 26_battle_caster — ПЕРЕСЪЁМКА на реальный каст (P7)
        # P7: новые окна магии/алхимии/торговли.
        await _shot_spellbook()               # 30
        await _shot_alchemy()                 # 31
        await _shot_trade_buy()               # 32
        await _shot_trade_sell()              # 33
        await _shot_craft_result()            # 34
        await _shot_learn_spell()             # 35
        await _shot_battle_fire_bolt()        # 36
        # P8: квесты/журнал/ветвления диалогов/метки (порядок важен: 44/43 до
        # старта квестов, 40-42 — по мере прогресса).
        await _shot_chest_labels()            # 47 (BLOCK 0.1: метки сундука разнесены)
        await _shot_quest_marker()            # 44 (! над Mira, квесты не начаты)
        await _shot_dialogue_branch()         # 43 (опции offer; стартует rats)
        await _shot_quest_window()            # 40 (In Progress, kill 3/5)
        await _shot_compass_quest()           # 46 (стрелка к крысам)
        await _shot_quest_complete()          # 45 (тост "Quest completed")
        await _shot_quest_completed()         # 41 (вкладка Completed)
        await _shot_journal()                 # 42 (журнал с записями)
        # P11: способности/цветной лог/превью/авто/оглушение/скорость/туториал.
        await _shot_abilities_menu()          # 60
        await _shot_battle_log_colored()      # 61
        await _shot_turn_preview()            # 62
        await _shot_auto_battle()             # 63
        await _shot_stun_status()             # 64
        await _shot_speed_option()            # 65
        await _shot_tutorial_battle()         # 66
        # P9: интро-лор, лагерь, формация в бою, справка.
        await _shot_intro()                   # 48
        await _shot_camp()                    # 50
        await _shot_formation_battle()        # 51
        await _shot_help()                    # 52
        # P12: прокачка/перки/карьера (в конце — смена режима не влияет на ранние кадры).
        await _shot_levelup_window()          # 70
        await _shot_choose_perk()             # 71
        await _shot_career_tree()             # 72
        # P13 BLOCK 0: карьера Kael (3 колонки — полная верстка) + пересъёмка 70/71
        # с широкими карточками (без обрезки текста).
        await _shot_career_kael()             # 73
        # P13: QoL 2.0 (в конце — меняют настройки/ui_scale; после них только _cleanup).
        await _shot_inventory_toolbar()       # 80
        await _shot_inventory_compare()       # 81
        await _shot_inventory_search()        # 82
        await _shot_fast_travel_confirm()     # 83
        await _shot_controls_window()         # 84
        await _shot_ui_scale_125()            # 85
        await _shot_auto_consume()            # 86


# ---------- P12: прокачка 2.0 ----------

## 70: окно level-up (manual mode) — unspent 3, 5 кнопок [+], 3 перка.
func _shot_levelup_window() -> void:
        Settings.values["level_up_mode"] = "manual"
        # Страховка: незакрытый экран конца боя держит battle_active — level-up
        # уйдёт в очередь, окно не откроется. Закрываем (фикс P12 в _end_battle
        # закрывает штатно; тут — защита от будущих регрессий съёмки).
        var stale := _battle()
        if stale != null and stale.manager != null and stale.manager.finished \
                        and stale._ui != null and stale._ui._end_root.visible:
                stale._ui.end_screen_closed.emit("load_autosave")
                await _frames(6)
        Game.set_active(1)
        for i in range(3):
                Game.debug_levelup()
        await _frames(4)
        var win: Node = _world._level_up_window
        if win == null:
                Settings.values["level_up_mode"] = "auto"
                return
        await shot("70_levelup_window")
        win.close()
        await _frames(2)


## 71: выбор перка — первая карточка нажата (золотая, остальные disabled).
func _shot_choose_perk() -> void:
        Game.set_active(1)
        Game.debug_levelup()  # ещё level-up -> окно снова
        await _frames(4)
        var win: Node = _world._level_up_window
        if win == null:
                Settings.values["level_up_mode"] = "auto"
                return
        var offered: Array = win._offered_perks
        if offered.size() > 0:
                (win._perk_buttons[String(offered[0])] as Button).emit_signal("pressed")
        await _frames(2)
        await shot("71_choose_perk")
        # Чистим состояние: закрыть окно, авто-распределить накопленное.
        win.close()
        await _frames(2)
        var ch := Game.get_active_character()
        if ch != null:
                ch.auto_allocate_all()
        Settings.values["level_up_mode"] = "auto"


## 72: карьерное дерево из StatsWindow (Ervin — Fighter Adept, способности).
func _shot_career_tree() -> void:
        Game.set_active(1)
        _world._open_stats_window()
        await _frames(4)
        var stats: Node = _world._stats_window
        if stats == null:
                return
        stats._on_jobs_pressed()
        await _frames(4)
        if stats._career_window == null:
                stats.close()
                await _frames(2)
                return
        await shot("72_career_tree")
        stats._career_window.close()
        await _frames(2)
        stats.close()
        await _frames(2)


## 73: карьерное дерево Kael (P13 BLOCK 0.2: 3 колонки mage/fighter/archer —
## доказательство полной верстки; per-job_defs решение, см. PROGRESSION.md §4).
func _shot_career_kael() -> void:
        Game.set_active(3)  # Kael
        _world._open_stats_window()
        await _frames(4)
        var stats: Node = _world._stats_window
        if stats == null:
                return
        stats._on_jobs_pressed()
        await _frames(4)
        if stats._career_window == null:
                stats.close()
                await _frames(2)
                return
        await shot("73_career_kael")
        stats._career_window.close()
        await _frames(2)
        stats.close()
        await _frames(2)
        Game.set_active(0)


# ---------- P13: QoL 2.0 ----------

func _clean_active_inventory() -> Character:
        var ch: Character = Game.get_active_character()
        for slot in ch.equipment.slots.keys():
                ch.equipment.slots[String(slot)] = ""
        ch.inventory.clear()
        ch.add_to_inventory("sword_rusty")
        ch.add_to_inventory("iron_sword")
        ch.add_to_inventory("bread", 2)
        ch.add_to_inventory("minor_heal_potion")
        ch.add_to_inventory("rat_tail", 2)
        return ch


## 80: тулбар инвентаря — sort «Имя (А→Я)» + фильтр «Оружие» (P13 BLOCK 1).
func _shot_inventory_toolbar() -> void:
        _clean_active_inventory()
        _world._open_inventory_window()
        await _frames(4)
        var inv: Node = ModalStack.top()
        inv.set_sort("name_asc")
        inv.set_filter("weapons")
        await _frames(2)
        await shot("80_inventory_sort_filter")
        inv.close()
        await _frames(2)


## 81: панель «Сравнение» — Rusty sword надет, выбран Iron sword: урон +5..+8
## зелёным, вес +0.5 красным; кнопка «Надеть» (P13 BLOCK 1.2).
func _shot_inventory_compare() -> void:
        var ch: Character = Game.get_active_character()
        ch.equip_from_inventory("sword_rusty", "weapon")
        _world._open_inventory_window()
        await _frames(4)
        var inv: Node = ModalStack.top()
        inv.set_sort("name_asc")
        inv.set_filter("all")
        for i in range(inv._current_stacks.size()):
                if String(inv._current_stacks[i].get("item_id", "")) == "iron_sword":
                        inv._on_cell_pressed(i)
                        break
        await _frames(2)
        await shot("81_inventory_compare")
        inv.close()
        await _frames(2)


## 82: живой поиск «меч» (локаль ru: Железный/Ржавый меч) + weight bar (P13).
func _shot_inventory_search() -> void:
        var ch: Character = Game.get_active_character()
        var rusty_id := String(ch.equipment.get_equipped("weapon"))
        if not rusty_id.is_empty():
                ch.equipment.slots["weapon"] = ""
                ch.inventory.add_item(rusty_id, 1, null)  # вернуть в сумку для поиска
        _world._open_inventory_window()
        await _frames(4)
        var inv: Node = ModalStack.top()
        inv.set_search("меч")
        await _frames(2)
        await shot("82_inventory_search")
        inv.set_search("")
        inv.close()
        await _frames(2)


## 83: fast travel — WorldMap, клик по руне ПОСЕЩЁННОГО леса -> панель
## «Путешествовать в Опушки Гринвуда? 4 часа в пути. [Да/Нет]» (P13 BLOCK 2).
func _shot_fast_travel_confirm() -> void:
        _world._open_world_map_window()
        await _frames(3)
        var win: Node = ModalStack.top()
        # Лес должен быть посещённым: enter forest -> castle (с автосейвом).
        ModalStack.pop()  # карта временно закрыта — переходы строят мир
        await _frames(2)
        LocationManager.parent = _world
        LocationManager.enter_location("forest", false)
        await _frames(3)
        LocationManager.enter_location("castle", false)
        await _frames(3)
        _world._open_world_map_window()
        await _frames(3)
        win = ModalStack.top()
        var raw: Dictionary = DB.get_location("forest")
        var mb := InputEventMouseButton.new()
        mb.button_index = MOUSE_BUTTON_LEFT
        mb.pressed = true
        mb.position = win._map_to_world(LocationData._vec2(raw.get("map_position", [0.5, 0.5])))
        win._on_map_gui_input(mb)
        await _frames(2)
        await shot("83_fast_travel_confirm")
        win._on_travel_no()
        win._close()
        await _frames(2)


## 84: ControlsWindow — 16 действий, кнопки биндов, «Изменить» (P13 BLOCK 4).
func _shot_controls_window() -> void:
        var win: Node = (load("res://scripts/ui/ControlsWindow.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(win)
        ModalStack.push(win)
        await _frames(3)
        await shot("84_controls_window")
        win.close()
        await _frames(2)


## 85: масштаб интерфейса 125% — StatsWindow крупнее (P13 BLOCK 5), затем 100%.
func _shot_ui_scale_125() -> void:
        Settings.set_value("ui_scale", 1.25)
        Settings.apply_all()
        _world._open_stats_window()
        await _frames(4)
        await shot("85_ui_scale_125")
        var stats: Node = _world._stats_window
        if stats != null:
                stats.close()
        await _frames(2)
        Settings.set_value("ui_scale", 1.0)
        Settings.apply_all()
        await _frames(2)


## 86: авто-подкрепление — food опущен ниже порога, хлеб съеден автоматически:
## StatsWindow — шкала Food восстановлена (+15), инвентарь — хлеб -1 (P13 BLOCK 3).
func _shot_auto_consume() -> void:
        var ch: Character = Game.get_active_character()
        ch.food = 20.0
        ch.water = 40.0
        Game.advance_time(10)  # дренаж -> ниже порога -> хлеб съеден автоматически
        await _frames(2)
        _world._open_stats_window()
        await _frames(4)
        await shot("86_auto_consume")
        var stats: Node = _world._stats_window
        if stats != null:
                stats.close()
        await _frames(2)


# ---------- P11: боевая система 2.0 ----------

func _start_quick_battle(enemy_id: String = "rat") -> Node:
        if LocationManager.current_scene == null:
                return null
        var fake := EnemyPlaceholder.new()
        LocationManager.current_scene.add_child(fake)
        fake.setup(enemy_id)
        _world.start_battle_for_enemy(fake)
        await _frames(6)
        return _battle()


func _end_battle(battle: Node) -> void:
        var guard := 0
        while not battle.manager.finished and guard < 400:
                guard += 1
                var actor = battle.manager.current_actor
                if actor == null:
                        break
                if actor.is_player_side:
                        battle._on_player_action_chosen({"type": "attack", "target_idx": 0})
                else:
                        battle.manager.execute_enemy_action()
                await _frames(5)
        await _frames(4)
        # ФИКС P12: закрывать экран конца боя. Раньше победные/беглые экраны
        # оставались открытыми — следующий _start_quick_battle ОТКЛОНЯЛСЯ
        # (battle_active), и кадры 61-64/66 снимались по устаревшей сцене боя.
        # Поймано диагностикой REJECTED при съёмке P12 (STATUS).
        if battle.manager != null and battle.manager.finished \
                        and battle._ui != null and battle._ui._end_root.visible:
                battle._ui.end_screen_closed.emit("load_autosave")
                await _frames(6)


func _shot_abilities_menu() -> void:
        var battle := await _start_quick_battle("rat")
        if battle == null:
                return
        battle._ui._on_skill_pressed()
        await _frames(3)
        await shot("60_abilities_menu")
        battle._ui._close_popup()
        await _end_battle(battle)


func _shot_battle_log_colored() -> void:
        var battle := await _start_quick_battle("rat")
        if battle == null:
                return
        var foes: Array = battle.manager._enemies_living()
        if foes.size() > 0:
                battle._ui.append_result_log({"type": "attack", "actor": "Эрвин",
                                "target": foes[0].display_name, "damage": 169,
                                "crit": false, "miss": false})
                battle._ui.append_result_log({"type": "attack", "actor": "Каэль",
                                "target": foes[0].display_name, "damage": 0,
                                "crit": false, "miss": true})
        await _frames(2)
        await shot("61_battle_log_colored")
        await _end_battle(battle)


func _shot_turn_preview() -> void:
        var battle := await _start_quick_battle("rat")
        if battle == null:
                return
        await _frames(2)
        await shot("62_turn_preview")
        await _end_battle(battle)


func _shot_auto_battle() -> void:
        var battle := await _start_quick_battle("rat")
        if battle == null:
                return
        battle._ui._auto_battle = true
        await _frames(2)
        await shot("63_auto_battle")
        await _end_battle(battle)


func _shot_stun_status() -> void:
        var battle := await _start_quick_battle("rat")
        if battle == null:
                return
        var foes: Array = battle.manager._enemies_living()
        if foes.size() > 0:
                foes[0].add_status("stunned", 2)
        await _frames(2)
        await shot("64_stun_status")
        await _end_battle(battle)


func _shot_speed_option() -> void:
        var opts: Node = (load("res://scripts/ui/OptionsWindow.gd") as GDScript).new()
        add_child(opts)
        opts.show_with_context("main_menu")
        await _frames(3)
        await shot("65_speed_option")
        opts.queue_free()
        await _frames(2)


func _shot_tutorial_battle() -> void:
        Game.world_flags.erase("tutorial_battle_seen")
        var battle := await _start_quick_battle("rat")
        if battle == null:
                return
        await _frames(3)
        await shot("66_tutorial_battle")
        await _end_battle(battle)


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


# ---------- P6: бой ----------

## Битва с волком леса: старт — обе стороны, очередь ходов, меню действий.
func _shot_battle_start() -> void:
        var scene := LocationManager.current_scene
        if scene == null or scene.enemies_spawned.is_empty():
                return
        var wolf: EnemyPlaceholder = scene.enemies_spawned[0]
        _world._player.global_position = wolf.global_position + Vector3(1.2, 0.0, 0.0)
        await _frames(2)
        _world._try_interact()
        await _frames(8)
        var battle := _battle()
        if battle == null:
                return
        await _frames(4)
        await shot("20_battle_start")


## Выбор цели — попап со списком живых врагов и их HP.
func _shot_battle_target() -> void:
        var battle := _battle()
        if battle == null:
                return
        battle._ui._on_attack_pressed()
        await _frames(3)
        await shot("21_battle_target")


## Удар — выпад модели + всплывающий урон над целью. Ловим момент: ждём
## action_resolved (попап спавнится в начале анимации) + 3 кадра.
func _shot_battle_action() -> void:
        var battle := _battle()
        if battle == null:
                return
        var resolved := [false]
        battle.manager.action_resolved.connect(func(_r: Dictionary) -> void: resolved[0] = true)
        battle._ui._on_target_chosen(0, "")  # тот же путь, что клик по цели
        var wait := 0
        while not resolved[0] and wait < 300:
                wait += 1
                await _frames(1)
        # РОВНО 1 кадр: попап создаётся в кадре N (до отрисовки), рендерится в
        # N+1; при llvmpipe-кадре ~0.1 c это ещё середина анимации (0.45 c) и
        # задолго до end-экрана. shot() ждёт frame_post_draw уже НОВОГО кадра.
        await _frames(1)
        await shot("22_battle_action")


## Экран победы: XP/gold/loot + Continue. Волк умирает за 1–2 атаки партии.
func _shot_battle_victory() -> void:
        var battle := _battle()
        if battle == null:
                return
        var guard := 0
        while not battle.manager.finished and guard < 10:
                guard += 1
                await _wait_player_turn(battle)
                if battle.manager.finished:
                        break
                battle._on_player_action_chosen({"type": "attack", "target_idx": 0})
                await _frames(45)
        await _frames(50)
        await shot("23_battle_victory")
        # Закрываем экран победы кнопкой Continue (путь WorldRoot).
        battle._ui.end_screen_closed.emit("load_autosave")
        await _frames(6)


## Экран поражения: сужаем партию до ослабленного героя vs клирик.
func _shot_battle_defeat() -> void:
        var weak := Game.party[1]
        weak.str = 1
        weak.vit = 1
        weak.unequip_to_inventory("weapon")  # рукопашная: без крит-ваншота
        weak.recalc_stats()
        weak.hp = weak.max_hp
        Game.party.clear()
        Game.party.append(weak)
        Game.set_active(0)
        var fake := EnemyPlaceholder.new()
        LocationManager.current_scene.add_child(fake)
        fake.setup("mortagorn_cleric")
        _world.start_battle_for_enemy(fake)
        await _frames(6)
        var battle := _battle()
        if battle == null:
                return
        var guard := 0
        while not battle.manager.finished and guard < 80:
                guard += 1
                await _wait_player_turn(battle)
                if battle.manager.finished:
                        break
                battle._on_player_action_chosen({"type": "attack", "target_idx": 0})
                await _frames(45)
        await _frames(50)
        await shot("24_battle_defeat")
        # Continue -> reload autosave: партия из сейва (4 героя), замок.
        battle._ui.end_screen_closed.emit("load_autosave")
        await _frames(8)


## Формация 2×2: front (vivien/ervin/kael) и back (lyra) против фейкового волка.
func _shot_battle_formation() -> void:
        if LocationManager.current_scene == null:
                return
        var fake := EnemyPlaceholder.new()
        LocationManager.current_scene.add_child(fake)
        fake.setup("wolf")
        _world.start_battle_for_enemy(fake)
        await _frames(8)
        var battle := _battle()
        if battle == null:
                return
        await _frames(4)
        await shot("25_battle_formation")
        # Выходим побегом (волк остаётся... фейковый узел уберём руками).
        var guard := 0
        while not battle.manager.finished and guard < 10:
                guard += 1
                await _wait_player_turn(battle)
                if battle.manager.finished:
                        break
                battle._on_player_action_chosen({"type": "flee"})
                await _frames(45)
        battle._ui.end_screen_closed.emit("load_autosave")
        await _frames(6)


## Кастер: клирик Мортаргорна кастует death_bolt (ход врага, попап урона).
## P7 (BLOCK 0.2): ПЕРЕСЪЕМКА на РЕАЛЬНЫЙ каст — партия с ПОЛНЫМ HP защищается
## (death_bolt 44 не убивает героя с 183 HP — defeat невозможен), снимок ровно
## на кадре каста (попап урона над целью). Претензия приёмки P6: 26 был defeat.
func _shot_battle_caster() -> void:
        if LocationManager.current_scene == null:
                return
        # ФИКС P8: после defeat-reload (24) партия свежая lvl 1 — death_bolt (44)
        # выкашивал её до момента снимка (defeat=true, кадр мог поймать end-экран).
        # Для кадра усиливаем партию (Ervin lvl 14 из мануала) — бой живёт
        # достаточно, defeat=false гарантирован.
        for hero_index in range(Game.party.size()):
                Game.set_active(hero_index)
                Game.set_stats_for_test(14, 30, 10, 18, 45, 21)
        Game.set_active(0)
        var fake := EnemyPlaceholder.new()
        LocationManager.current_scene.add_child(fake)
        fake.setup("mortagorn_cleric")
        _world.start_battle_for_enemy(fake)
        await _frames(6)
        var battle := _battle()
        if battle == null:
                return
        var cast_seen := [false]
        battle.manager.action_resolved.connect(func(r: Dictionary) -> void:
                if String(r.get("actor", "")).to_lower().contains("cleric") \
                                and String(r.get("spell", "")) == "death_bolt":
                        cast_seen[0] = true)
        var guard := 0
        while not cast_seen[0] and not battle.manager.finished and guard < 40:
                guard += 1
                var actor: Variant = battle.manager.current_actor
                if actor != null and actor.is_player_side and not battle._busy:
                        battle._on_player_action_chosen({"type": "defend"})
                await _frames(45)
        if not battle.manager.finished:
                await _frames(1)  # попап урона рендерится со следующего кадра
                await shot("26_battle_caster")
        print("[SHOT] 26_battle_caster: реальный каст death_bolt = %s (defeat = %s)" % [
                        str(cast_seen[0]), str(battle.manager.result == "defeat")])
        # Добор: добиваем клирика и закрываем экран.
        guard = 0
        while not battle.manager.finished and guard < 20:
                guard += 1
                await _wait_player_turn(battle)
                if battle.manager.finished:
                        break
                battle._on_player_action_chosen({"type": "attack", "target_idx": 0})
                await _frames(45)
        await _frames(45)
        battle._ui.end_screen_closed.emit("load_autosave")
        await _frames(6)


# ---------- P7: магия/алхимия/торговля ----------

## 30_spellbook — книга заклинаний Lyra (4 известных + серые learnable).
func _shot_spellbook() -> void:
        Game.set_active(2)
        Game.set_stats_for_test(14, 12, 10, 22, 14, 18)
        _world._open_stats_window()
        await _frames(2)
        var stats: Variant = ModalStack.top()
        if stats == null or not stats.has_method("_on_spellbook_pressed"):
                return
        stats._on_spellbook_pressed()  # кнопка Spellbook
        await _frames(3)
        await shot("30_spellbook")
        ModalStack.pop()  # Spellbook
        await _frames(1)
        ModalStack.pop()  # Stats
        await _frames(2)


## 31_alchemy — окно алхимии: рецепты, подсветка «есть/нужно» (травы Ervin).
func _shot_alchemy() -> void:
        Game.set_active(1)  # Ervin: стартовые herb_bloodroot x2
        var ervin := Game.get_active_character()
        ervin.inventory.add_item("herb_moonshade", 2, null)  # для второй строки
        ervin.inventory.add_item("crystal_shard", 1, null)
        _world._open_stats_window()
        await _frames(2)
        var stats: Variant = ModalStack.top()
        if stats == null or not stats.has_method("_on_alchemy_pressed"):
                return
        stats._on_alchemy_pressed()
        await _frames(3)
        await shot("31_alchemy")
        ModalStack.pop()
        await _frames(1)
        ModalStack.pop()
        await _frames(2)


## 32_trade_buy — TradeWindow Elena, вкладка Buy (ассортимент + цены).
func _shot_trade_buy() -> void:
        var scene := LocationManager.current_scene
        if scene == null:
                return
        var elena: NPC = null
        for npc in scene.npcs:
                if npc.npc_id == "trader":
                        elena = npc
        if elena == null:
                return
        _world._player.global_position = (elena as Node3D).global_position + Vector3(1.0, 0.0, 0.0)
        await _frames(2)
        _world._try_interact()
        await _frames(3)
        var dialogue: Variant = ModalStack.top()
        if dialogue == null or not (dialogue is DialogueWindow):
                return
        dialogue._on_trade_pressed()
        await _frames(3)
        await shot("32_trade_buy")
        ModalStack.pop()  # Trade
        await _frames(1)
        if ModalStack.top() is DialogueWindow:
                (ModalStack.top() as DialogueWindow)._close()
        await _frames(2)


## 33_trade_sell — вкладка Sell (сумка героя + цены продажи).
func _shot_trade_sell() -> void:
        var scene := LocationManager.current_scene
        if scene == null:
                return
        var elena: NPC = null
        for npc in scene.npcs:
                if npc.npc_id == "trader":
                        elena = npc
        if elena == null:
                return
        _world._player.global_position = (elena as Node3D).global_position + Vector3(1.0, 0.0, 0.0)
        await _frames(2)
        _world._try_interact()
        await _frames(3)
        var dialogue: Variant = ModalStack.top()
        if dialogue == null or not (dialogue is DialogueWindow):
                return
        dialogue._on_trade_pressed()
        await _frames(2)
        var trade: Variant = ModalStack.top()
        if trade != null and trade is TradeWindow:
                trade._set_mode("sell")
                await _frames(2)
        await shot("33_trade_sell")
        ModalStack.pop()
        await _frames(1)
        if ModalStack.top() is DialogueWindow:
                (ModalStack.top() as DialogueWindow)._close()
        await _frames(2)


## 34_craft_result — результат Craft у Mira: попап Success! в окне алхимии.
func _shot_craft_result() -> void:
        var scene := LocationManager.current_scene
        if scene == null:
                return
        var mira: NPC = null
        for npc in scene.npcs:
                if npc.npc_id == "mira":
                        mira = npc
        if mira == null:
                return
        Game.set_active(1)  # Ervin с травами (дал _shot_alchemy)
        _world._player.global_position = (mira as Node3D).global_position + Vector3(1.0, 0.0, 0.0)
        await _frames(2)
        _world._try_interact()
        await _frames(3)
        var dialogue: Variant = ModalStack.top()
        if dialogue == null or not (dialogue is DialogueWindow):
                return
        dialogue._on_alchemy_pressed()
        await _frames(2)
        var alchemy: Variant = ModalStack.top()
        if alchemy != null and alchemy is AlchemyWindow:
                alchemy._on_craft_pressed("r_minor_heal_potion")
                await _frames(2)
        await shot("34_craft_result")
        ModalStack.pop()
        await _frames(1)
        if ModalStack.top() is DialogueWindow:
                (ModalStack.top() as DialogueWindow)._close()
        await _frames(2)


## 35_learn_spell — LearnSpellWindow магистра (цены/требования, disabled).
func _shot_learn_spell() -> void:
        var scene := LocationManager.current_scene
        if scene == null:
                return
        var orlof: NPC = null
        for npc in scene.npcs:
                if npc.npc_id == "orlof":
                        orlof = npc
        if orlof == null:
                return
        Game.set_active(3)  # kael — Apprentice (Adept-заклинания disabled)
        _world._player.global_position = (orlof as Node3D).global_position + Vector3(1.0, 0.0, 0.0)
        await _frames(2)
        _world._try_interact()
        await _frames(3)
        var dialogue: Variant = ModalStack.top()
        if dialogue == null or not (dialogue is DialogueWindow):
                return
        dialogue._on_learn_pressed()
        await _frames(3)
        await shot("35_learn_spell")
        ModalStack.pop()
        await _frames(1)
        if ModalStack.top() is DialogueWindow:
                (ModalStack.top() as DialogueWindow)._close()
        await _frames(2)


## 36_battle_fire_bolt — Lyra кастует fire_bolt (попап урона над врагом).
## Ловим action_resolved каста + 1 кадр (как 22_battle_action).
func _shot_battle_fire_bolt() -> void:
        var scene := LocationManager.current_scene
        if scene == null or scene.enemies_spawned.is_empty():
                return
        Game.set_active(2)
        Game.party[2].dex = 99  # первый ход Lyra (см. playtest_p7)
        Game.party[2].recalc_stats()
        var rat: EnemyPlaceholder = scene.enemies_spawned[0]
        _world._player.global_position = rat.global_position + Vector3(1.0, 0.0, 0.0)
        await _frames(2)
        _world._try_interact()
        await _frames(6)
        var battle := _battle()
        if battle == null:
                return
        var cast_resolved := [false]
        battle.manager.action_resolved.connect(func(r: Dictionary) -> void:
                if String(r.get("spell", "")) == "fire_bolt":
                        cast_resolved[0] = true)
        var guard := 0
        var shot_taken := false
        while not battle.manager.finished and guard < 20:
                guard += 1
                await _wait_player_turn(battle)
                if battle.manager.finished:
                        break
                var actor: Variant = battle.manager.current_actor
                if actor != null and actor.character != null and actor.character.data.id == "lyra":
                        battle._ui._on_target_chosen(0, "fire_bolt")
                        # fire_bolt убивает крысу мгновенно (71 > 20 HP) — снимок
                        # сразу после action_resolved каста (как 22_battle_action):
                        # попап урона в кадре ДО end-экрана.
                        var wait := 0
                        while not cast_resolved[0] and wait < 120:
                                wait += 1
                                await _frames(1)
                        await _frames(1)
                        await shot("36_battle_fire_bolt")
                        shot_taken = true
                        break
                battle._on_player_action_chosen({"type": "attack", "target_idx": 0})
                await _frames(45)
        if not shot_taken and not battle.manager.finished:
                await _frames(1)
                await shot("36_battle_fire_bolt")
                shot_taken = true
        if not shot_taken:
                print("[SHOT] 36_battle_fire_bolt ПРОПУЩЕН (бой кончился до каста)")
        # Добор боя и закрытие экрана победы.
        guard = 0
        while not battle.manager.finished and guard < 10:
                guard += 1
                await _wait_player_turn(battle)
                if battle.manager.finished:
                        break
                battle._on_player_action_chosen({"type": "attack", "target_idx": 0})
                await _frames(45)
        await _frames(50)
        battle._ui.end_screen_closed.emit("load_autosave")
        await _frames(6)


func _battle() -> BattleScene:
        if _world == null or _world._battle_scene == null:
                return null
        return _world._battle_scene as BattleScene


# ---------- P8: квесты, журнал, ветвления, метки ----------

## 47_chest_labels — сундук castle_storage крупно: «Storage chest» и «E — open»
## на РАЗНЫХ высотах (BLOCK 0.1 — претензия приёмки P7 о наложении меток).
func _shot_chest_labels() -> void:
        LocationManager.enter_location("castle", true)
        await _frames(5)
        _world._player.global_position = Vector3(-2.0, 1.0, 8.5)
        # Сундук (-5, 12) юго-западнее: forward = (-sin yaw, -cos yaw) ∝ (-3, +3.5).
        _world._yaw = atan2(3.0, -3.5)
        _world._pitch = 0.06
        await _frames(6)
        await shot("47_chest_labels")


## 44_quest_marker — «!» над Alchemist Mira (квест доступен, квесты не начаты).
func _shot_quest_marker() -> void:
        # P7-кадры 34/35 разговаривают с Mira/Orlof — через DialogueManager (P8)
        # их start-узлы СТАРТЯТ квесты. Для кадра «!» нужен чистый мир:
        # сбрасываем квестовое состояние (метки пересчитаются по quest_updated).
        QuestManager.reset()
        LocationManager.enter_location("castle", true)
        await _frames(6)
        var scene := LocationManager.current_scene
        var mira: NPC = null
        for npc in scene.npcs:
                if npc.npc_id == "mira":
                        mira = npc
        if mira == null:
                return
        # Съемка с СЕВЕРО-ВОСТОКА (5, -3): с юга кадр перекрывала крона дерева
        # (-14, 22) — «!» уходит за листву (поймано визуальной проверкой кадра).
        _world._player.global_position = (mira as Node3D).global_position + Vector3(5.0, 0.0, -3.0)
        _world._yaw = atan2(5.0, -3.0)  # взгляд на Mira: forward = (-sin yaw, -cos yaw)
        _world._pitch = 0.08
        await _frames(6)
        await shot("44_quest_marker")


## 43_dialogue_branch — окно диалога Mira с 3 опциями ветвления (offer rats).
## Вход в диалог СТАРТУЕТ квест (actions start-узла) — последующие кадры идут
## уже с активным quest_rats_in_cellar.
func _shot_dialogue_branch() -> void:
        var scene := LocationManager.current_scene
        var mira: NPC = null
        for npc in scene.npcs:
                if npc.npc_id == "mira":
                        mira = npc
        if mira == null:
                return
        _world._player.global_position = (mira as Node3D).global_position + Vector3(1.0, 0.0, 0.0)
        await _frames(2)
        _world._try_interact()
        await _frames(3)
        var dialogue: Variant = ModalStack.top()
        if dialogue == null or not (dialogue is DialogueWindow):
                return
        await shot("43_dialogue_branch")
        if ModalStack.top() is DialogueWindow:
                (ModalStack.top() as DialogueWindow)._close()
        await _frames(2)


## 40_quest_window — QuestWindow In Progress: rats, стадия 1, kill 3/5.
func _shot_quest_window() -> void:
        QuestManager.on_enemy_killed("rat")
        QuestManager.on_enemy_killed("rat")
        QuestManager.on_enemy_killed("rat")
        _world._open_quest_window()
        await _frames(3)
        await shot("40_quest_window")
        ModalStack.pop()
        await _frames(2)


## 46_compass_quest — компас с жёлтой стрелкой к ближайшей крысе (kill 3/5).
func _shot_compass_quest() -> void:
        var scene := LocationManager.current_scene
        if scene == null:
                return
        _world._player.global_position = Vector3(0.0, 1.0, 10.0)
        _world._yaw = 0.0
        _world._pitch = -0.06
        await _frames(6)
        await shot("46_compass_quest")


## 45_quest_complete — тост «Quest completed: ...» в HUD (завершаем rats+guard).
func _shot_quest_complete() -> void:
        for i in range(2):
                QuestManager.on_enemy_killed("rat")
        QuestManager.on_npc_talked("mira")   # rats -> completed (тост)
        QuestManager.start_quest("quest_guard_request")
        Game.get_active_character().add_to_inventory("wolf_pelt", 1)
        QuestManager.on_npc_talked("guard")  # guard -> completed (второй тост)
        await _frames(3)
        await shot("45_quest_complete")


## 41_quest_window_completed — вкладка Completed (rats + guard с датами).
func _shot_quest_completed() -> void:
        _world._open_quest_window()
        await _frames(2)
        var window: Variant = ModalStack.top()
        if window != null and window is QuestWindow:
                (window as QuestWindow)._on_tab_pressed(true)
                await _frames(2)
        await shot("41_quest_window_completed")
        ModalStack.pop()
        await _frames(2)


## 42_journal — JournalWindow с записями (квесты/диалог/события, фильтр All).
func _shot_journal() -> void:
        QuestManager.journal_add("Vivien noted the pale crystal hums at night.", "note")
        _world._open_journal_window()
        await _frames(3)
        await shot("42_journal")
        ModalStack.pop()
        await _frames(2)


func _wait_player_turn(battle: BattleScene) -> void:
        var wait := 0
        while not battle.manager.finished and wait < 600:
                var actor: Variant = battle.manager.current_actor
                if actor != null and actor.is_player_side and not battle._busy:
                        return
                wait += 1
                await _frames(1)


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


# ---------- P9: интро / лагерь / формация в бою / справка ----------

func _shot_intro() -> void:
        var intro: Node = (load("res://scripts/ui/IntroOverlay.gd") as GDScript).new()
        add_child(intro)
        intro._show_screen(0)
        await _frames(6)
        await shot("48_intro")
        intro.queue_free()
        await _frames(2)


func _shot_camp() -> void:
        _world._open_camp_window()
        await _frames(4)
        await shot("50_camp")
        if _world._camp_window != null:
                _world._camp_window.close()
                await _frames(2)


func _shot_formation_battle() -> void:
        if LocationManager.current_scene == null:
                return
        var fake := EnemyPlaceholder.new()
        LocationManager.current_scene.add_child(fake)
        fake.setup("wolf")
        _world.start_battle_for_enemy(fake)
        await _frames(8)
        var battle := _battle()
        if battle == null:
                return
        battle._ui._on_formation_pressed()
        await _frames(3)
        await shot("51_formation_battle")
        battle._ui._close_formation_panel()
        # Завершаем бой победой, чтобы мир вернулся в обычное состояние.
        var guard := 0
        while not battle.manager.finished and guard < 300:
                guard += 1
                var actor = battle.manager.current_actor
                if actor == null:
                        break
                if actor.is_player_side:
                        battle._on_player_action_chosen({"type": "attack", "target_idx": 0})
                else:
                        battle.manager.execute_enemy_action()
                await _frames(6)
        await _frames(6)
        # ФИКС P12: закрыть экран конца боя (как в _end_battle).
        if battle.manager != null and battle.manager.finished \
                        and battle._ui != null and battle._ui._end_root.visible:
                battle._ui.end_screen_closed.emit("load_autosave")
                await _frames(6)


func _shot_help() -> void:
        _world._open_help_window()
        await _frames(4)
        await shot("52_help")
        if _world._help_window != null:
                _world._help_window.close()
                await _frames(2)
