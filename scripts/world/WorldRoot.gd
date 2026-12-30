# WorldRoot — корень игрового мира (P5; преемник TestBoot, удалён).
# Держит: игрока+камеру и ввод движения, HUD-слои (HUD, PartyHUD, Compass),
# модальные окна (EscMenu/Stats/SaveLoad/Options/Inventory + новые
# LocalMap/WorldMap/Dialogue), тайм-скейл дня/ночи, interact (E).
#
# РЕШЕНИЯ P5 (по требованию промпта, «зафиксировать»):
# 1. Player живёт в WorldRoot; геометрия/интерактаблы — в LocationScene
#    (LocationManager.current_scene). ЕДИНАЯ точка _unhandled_input —
#    дисциплина Esc-иерархии P3/P4 не менялась.
# 2. Тайм-скейл: TIME_SCALE_SECONDS_PER_GAME_MINUTE = 1.0 — 1 игровая минута
#    за 1 реальную секунду -> 06:00->19:00 за 13 реальных минут. Время стоит
#    при открытом модальном окне (ModalStack.is_any_open()).
# 3. F10/F11 — слот 2 (промпт P5); после F11 мир перестраивается:
#    LocationManager.enter_location(Game.current_location, is_from_load=true).
# 4. F12 — отладка «+1 час» (не в мануале, только QA).
# 5. Интеракция E (приоритет): NPC -> DialogueWindow; выход -> переход;
#    GroundItem -> подбор (P4); животное -> подсказка (атмосфера, без UI).
extends Node3D

signal slot_loaded_relayed(slot: int)

const GRAVITY: float = 9.8
const PITCH_LIMIT: float = 1.4  # ~80° вверх/вниз, чтобы камера не переворачивалась
const FALLBACK_SPEED: float = 5.0  # если партия пуста (не должно случаться в мире)
const EDGE_BORDER_PX: float = 10.0    # ширина «горячей» полосы у края экрана
const EDGE_ROTATE_SPEED: float = 1.5  # рад/с для edge scroll
const FOOTSTEP_INTERVAL: float = 0.45  # сек между шагами при движении
const MIN_MOVE_SPEED: float = 0.5      # м/с, ниже — стоим на месте (шагов нет)
const FOOTSTEP_PATH: String = "res://assets/audio/footstep.wav"  # файла нет — Audio игнорирует (правило 5)
const TIME_SCALE_SECONDS_PER_GAME_MINUTE: float = 1.0  # решение 2 выше

var _player: CharacterBody3D
var _camera: Camera3D
var _yaw: float = 0.0    # вращение вокруг вертикали (мышь по X)
var _pitch: float = 0.0  # наклон камеры (мышь по Y)
var _speed: float = FALLBACK_SPEED
var _hud_label: Label
var _compass: Compass = null
var _esc_menu: Node = null       # CanvasLayer (EscMenu.gd), создаётся по Esc
var _stats_window: Node = null   # CanvasLayer (StatsWindow.gd), создаётся по Alt+I
var _save_load_window: Node = null
var _options_window: Node = null
var _inventory_window: Node = null  # CanvasLayer (InventoryWindow.gd), I/Tab (P4)
var _dialogue_window: Node = null   # CanvasLayer (DialogueWindow.gd), P5
var _quest_window: Node = null      # CanvasLayer (QuestWindow.gd), Alt+Q (P8)
var _journal_window: Node = null    # CanvasLayer (JournalWindow.gd), Alt+J (P8)
var _camp_window: Node = null       # CanvasLayer (CampWindow.gd), Alt+C (P9)
var _help_window: Node = null       # CanvasLayer (HelpWindow.gd), F1 (P9)
var _formation_window: Node = null  # CanvasLayer (FormationWindow.gd), Alt+F в мире (P9)
var _level_up_window: Node = null   # CanvasLayer (LevelUpWindow.gd), P12 manual mode
var _pending_levelups: Array[String] = []  # P12: level-up в бою — окна после боя
var _battle_scene: Node = null      # BattleScene (P6), живёт до конца боя
var _battle_active: bool = false    # гейт мира: ввод/время/физика стоят в бою
var _battle_enemy_node: EnemyPlaceholder = null  # враг, с которым начался бой
var _battle_hud_nodes: Array[Node] = []          # скрытые на время боя HUD-слои
var _footstep_accum: float = 0.0
var _time_accum: float = 0.0
var _toast_label: Label = null      # P8: «Quest completed: ...» (скрыт по умолчанию)


func _ready() -> void:
        LocationManager.parent = self
        _build_player()
        _build_hud()
        _build_party_hud()
        _build_compass()
        _update_speed_from_active()
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
        # Применение опций к миру + реакция на смену настроек/локации/партии.
        _apply_environment_settings()
        Events.settings_changed.connect(_apply_environment_settings)
        Events.location_changed.connect(_on_location_changed)
        Events.active_character_changed.connect(_on_active_changed)
        Events.level_up.connect(_on_level_up)
        Events.inventory_changed.connect(_update_speed_from_active)
        # P8: тост «Quest completed» в мире + стрелка компаса к цели квеста.
        Events.quest_completed.connect(_on_quest_completed_toast)
        # Вход в стартовую/загруженную локацию: флаг загрузки ставит deserialize.
        # autosave: new_game -> false (сейв будет), load -> true (без сейва).
        LocationManager.enter_location(Game.current_location, Game._loading_from_save)
        _on_location_changed(Game.current_location)
        print("[WorldRoot] ready, location=", Game.current_location, " party=", Game.party.size())


func _unhandled_input(event: InputEvent) -> void:
        var motion := event as InputEventMouseMotion
        if motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
                # Чувствительность из опций (мануал, p.6: controls/mouse sensitivity).
                var sens: float = float(Settings.get_value("mouse_sens"))
                _yaw -= motion.relative.x * sens
                _pitch = clampf(_pitch - motion.relative.y * sens, -PITCH_LIMIT, PITCH_LIMIT)
                return
        # P6: в бою мир не реагирует — Esc/кнопки обрабатывает BattleScene
        # (бой — состояние, не модальное окно; EscMenu здесь не открывается).
        if _battle_active:
                return
        # ИЕРАРХИЯ (docs/STATUS.md): пока открыто модальное окно, мир не реагирует —
        # Esc/Alt+I обработает само окно и закроется через ModalStack.
        if ModalStack.is_any_open():
                return
        if event.is_action_pressed("pause"):
                _open_esc_menu()
                return
        # Alt+I — окно статистики (тоже модальное, поверх мира).
        if event.is_action_pressed("stats"):
                _open_stats_window()
                return
        # I/Tab — инвентарь (P4): открывается только при пустом ModalStack (гейт выше).
        if event.is_action_pressed("inventory"):
                _open_inventory_window()
                return
        # Alt+M — локальная карта (P5), Alt+W — карта мира (P5).
        if event.is_action_pressed("local_map"):
                _open_local_map_window()
                return
        if event.is_action_pressed("world_map"):
                _open_world_map_window()
                return
        # Alt+Q — квесты, Alt+J — журнал (P8, мануал p.8).
        if event.is_action_pressed("quests"):
                _open_quest_window()
                return
        if event.is_action_pressed("journal"):
                _open_journal_window()
                return
        # Alt+C — лагерь (P9, мануал p.35), F1 — справка (P9),
        # Alt+F — формация в мире (P9; переставляет Game.formation).
        if event.is_action_pressed("camp"):
                _open_camp_window()
                return
        if event.is_action_pressed("help"):
                _open_help_window()
                return
        if event.is_action_pressed("formation"):
                _open_formation_window()
                return
        # E — интеракция: NPC -> диалог, выход -> переход, предмет -> подбор,
        # животное -> подсказка (P5).
        if event.is_action_pressed("interact"):
                _try_interact()
                return
        # F9 — отладочный +1 уровень активному герою (калибровка мануала стр. 9).
        if event.is_action_pressed("debug_levelup"):
                Game.debug_levelup()
                return
        # F12 — отладочный +1 час (день/ночь без ожидания, решение 4).
        if event.is_action_pressed("debug_add_hour"):
                Game.advance_time(60)
                print("[WorldRoot] debug_add_hour: %02d:%02d, день %d" % [
                                Game.get_hour(), Game.get_minute(), Game.day])
                return
        # F10/F11 — отладочные сейв/лоад слота 2 (решение 3).
        if event.is_action_pressed("debug_save"):
                var saved := SaveSystem.save_slot(2)
                print("[WorldRoot] debug_save slot 2 -> %s" % saved)
                return
        if event.is_action_pressed("debug_load"):
                var loaded := SaveSystem.load_slot(2)
                print("[WorldRoot] debug_load slot 2 -> %s" % loaded)
                if loaded:
                        # Перестроить мир из загруженного состояния (без автосейва).
                        LocationManager.enter_location(Game.current_location, true)


func _physics_process(delta: float) -> void:
        if _battle_active:
                return
        if _player == null or ModalStack.is_any_open():
                return
        _edge_scroll(delta)
        # Вектор ввода: x — вправо(+)/влево(-), y — назад(+)/вперёд(-).
        var input_vec := Input.get_vector("move_left", "move_right", "move_up", "move_down")
        # Поворачиваем плоское направление на _yaw: при yaw=0 «вперёд» = -Z.
        var move_basis := Basis(Vector3.UP, _yaw)
        var direction := move_basis * Vector3(input_vec.x, 0.0, input_vec.y)
        # Shift — бег (x2).
        var current_speed := _speed * (2.0 if Input.is_action_pressed("run") else 1.0)
        _player.rotation.y = _yaw
        _camera.rotation.x = _pitch
        _player.velocity.x = direction.x * current_speed
        _player.velocity.z = direction.z * current_speed
        if not _player.is_on_floor():
                _player.velocity.y -= GRAVITY * delta
        else:
                _player.velocity.y = 0.0
        _player.move_and_slide()
        _footsteps(delta)


func _process(delta: float) -> void:
        if _battle_active:
                return  # время в бою стоит (решение P6: бой не реального времени)
        _update_hud()
        if _compass != null:
                _compass.player_yaw = _yaw
                # P8: жёлтая стрелка к цели активного квеста (угол по конвенции
                # cardinals: atan2(dx, -dz) от игрока к цели; null/NAN — скрыта).
                var target: Variant = QuestManager.compass_target_position()
                if target is Vector3 and _player != null:
                        var to_target: Vector3 = target - _player.global_position
                        _compass.quest_angle = atan2(to_target.x, -to_target.z)
                else:
                        _compass.quest_angle = NAN
        # Тайм-скейл (решение 2): 1 игровая минута = 1 реальная секунда; время
        # стоит при открытом модальном окне (пауза мира = ModalStack).
        if not ModalStack.is_any_open():
                _time_accum += delta
                while _time_accum >= TIME_SCALE_SECONDS_PER_GAME_MINUTE:
                        _time_accum -= TIME_SCALE_SECONDS_PER_GAME_MINUTE
                        Game.advance_time(1)


# ---------- Построение сцены ----------

func _build_player() -> void:
        var body := CharacterBody3D.new()
        body.name = "Player"

        var shape := CollisionShape3D.new()
        var capsule := CapsuleShape3D.new()
        capsule.radius = 0.4
        capsule.height = 1.8
        shape.shape = capsule
        # Origin тела — «в ногах»: капсула занимает y 0..1.8.
        shape.position = Vector3(0.0, 0.9, 0.0)
        body.add_child(shape)

        var visual := Assets.placeholder_mesh(Vector3(0.7, 1.7, 0.7), Color(0.35, 0.5, 0.75))
        visual.position = Vector3(0.0, 0.85, 0.0)
        body.add_child(visual)

        _camera = Camera3D.new()
        _camera.position = Vector3(0.0, 1.7, 0.0)
        _camera.current = true
        body.add_child(_camera)

        # Позицию ставит _on_location_changed по спавнпоинту локации.
        add_child(body)
        _player = body


func _build_hud() -> void:
        var hud := CanvasLayer.new()
        hud.name = "HUD"
        _hud_label = Assets.make_label("", 16)
        _hud_label.position = Vector2(16.0, 12.0)
        hud.add_child(_hud_label)
        # P8: тост завершения квеста (широкая строка по центру сверху, y≈88).
        _toast_label = Assets.make_label("", 20)
        _toast_label.add_theme_color_override("font_color", Color(0.95, 0.85, 0.3))
        _toast_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
        _toast_label.offset_top = 88.0
        _toast_label.offset_bottom = 120.0
        _toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        _toast_label.visible = false
        hud.add_child(_toast_label)
        add_child(hud)
        _battle_hud_nodes.append(hud)


## HUD партии внизу слева + золото внизу справа (мануал стр. 8).
## Слой layer=2 (HUD=1, StatsWindow=3, EscMenu=30, Options=40, SaveLoad=45).
func _build_party_hud() -> void:
        var party_hud: Node = (load("res://scripts/ui/PartyHUD.gd") as GDScript).new()
        add_child(party_hud)
        _battle_hud_nodes.append(party_hud)


## Компас справа сверху (мануал p.8) — HUD-слой, не модальный.
func _build_compass() -> void:
        _compass = Compass.new()
        add_child(_compass)
        _battle_hud_nodes.append(_compass)


# ---------- Локации ----------

## При смене локации: игрок -> новая сцена + спавнпоинт; опции к среде.
func _on_location_changed(_location_id: String) -> void:
        var scene := LocationManager.current_scene
        if scene == null or _player == null:
                return
        scene.player = _player
        if not _player.is_inside_tree():
                return
        _player.global_position = scene.get_spawn_point()
        _player.velocity = Vector3.ZERO
        # ФИКС P7 (BLOCK 0.5): направление взгляда при спавне — из данных
        # локации (spawn_yaw/spawn_pitch). Претензия приёмки P5/P6: камера
        # смотрела в пустой двор; теперь castle — на ворота/фонари/знамёна
        # (yaw 0, pitch -0.06), лес — вглубь к деревьям/ручьу.
        if scene.location_data != null:
                _yaw = float(scene.location_data.spawn_yaw)
                _pitch = float(scene.location_data.spawn_pitch)
        _apply_environment_settings()


# ---------- Модальные окна (P3, +P5) ----------

## Esc — открытие EscMenu (мануал p.7). Вызывается только при пустом ModalStack.
func _open_esc_menu() -> void:
        if _esc_menu != null:
                return
        _esc_menu = (load("res://scripts/ui/EscMenu.gd") as GDScript).new()
        add_child(_esc_menu)
        ModalStack.push(_esc_menu)
        _esc_menu.connect("continue_pressed", _on_esc_continue)
        _esc_menu.connect("load_requested", _on_esc_load)
        _esc_menu.connect("save_requested", _on_esc_save)
        _esc_menu.connect("options_requested", _on_esc_options)
        _esc_menu.connect("exit_pressed", _on_esc_exit)
        _esc_menu.connect("closed", _on_esc_menu_closed)


func _on_esc_continue() -> void:
        # И кнопка Continue, и Esc в меню приходят сюда; EscMenu закрывается сам.
        if _esc_menu != null and is_instance_valid(_esc_menu):
                _esc_menu.close_menu()


func _on_esc_menu_closed() -> void:
        _esc_menu = null


func _on_esc_load() -> void:
        _open_save_load_window("load")


func _on_esc_save() -> void:
        _open_save_load_window("save")


func _on_esc_options() -> void:
        _open_options_window()


func _on_esc_exit() -> void:
        get_tree().quit()


## Alt+I — окно статистики (P2), теперь через ModalStack.
func _open_stats_window() -> void:
        if _stats_window != null:
                return
        _stats_window = (load("res://scripts/ui/StatsWindow.gd") as GDScript).new()
        add_child(_stats_window)
        ModalStack.push(_stats_window)
        _stats_window.connect("closed", _on_stats_closed)


func _on_stats_closed() -> void:
        _stats_window = null


## Окно Save/Load поверх EscMenu (режим по пункту меню).
func _open_save_load_window(mode: String) -> void:
        if _save_load_window != null:
                return
        _save_load_window = (load("res://scripts/ui/SaveLoadWindow.gd") as GDScript).new()
        add_child(_save_load_window)
        _save_load_window.show_with_mode(mode, "in_game")
        ModalStack.push(_save_load_window)
        _save_load_window.connect("slot_loaded", _on_slot_loaded)
        _save_load_window.connect("closed", _on_save_load_closed)


func _on_slot_loaded(slot: int) -> void:
        # Game.deserialize уже выполнен внутри SaveSystem.load_slot; мир пересоздаёт Main.
        slot_loaded_relayed.emit(slot)


func _on_save_load_closed() -> void:
        _save_load_window = null


## Окно Options поверх EscMenu; EscMenu остаётся открытым под ним (решение P3).
func _open_options_window() -> void:
        if _options_window != null:
                return
        _options_window = (load("res://scripts/ui/OptionsWindow.gd") as GDScript).new()
        add_child(_options_window)
        _options_window.show_with_context("in_game")
        ModalStack.push(_options_window)
        _options_window.connect("closed", _on_options_closed)


func _on_options_closed() -> void:
        _options_window = null


## I/Tab — окно инвентаря поверх мира; иерархия Esc та же (ModalStack.push).
func _open_inventory_window() -> void:
        if _inventory_window != null:
                return
        _inventory_window = (load("res://scripts/ui/InventoryWindow.gd") as GDScript).new()
        add_child(_inventory_window)
        ModalStack.push(_inventory_window)
        _inventory_window.connect("closed", _on_inventory_closed)
        _inventory_window.connect("drop_requested", _on_inventory_drop)


func _on_inventory_closed() -> void:
        _inventory_window = null


## Alt+M — локальная карта (P5): схема, заметки, Traders/Persons.
func _open_local_map_window() -> void:
        var window := LocalMapWindow.new()
        add_child(window)
        ModalStack.push(window)
        window.connect("closed", _on_local_map_closed)


func _on_local_map_closed() -> void:
        pass  # Владелец времени жизни — ModalStack; ссылка не хранится.


## Alt+W — карта мира (P5): локации, жёлтая руна, tooltip.
func _open_world_map_window() -> void:
        var window := WorldMapWindow.new()
        add_child(window)
        ModalStack.push(window)
        window.connect("closed", _on_world_map_closed)


func _on_world_map_closed() -> void:
        pass  # Владелец времени жизни — ModalStack; ссылка не хранится.


## Диалог NPC (P5); P8: ветвления через DialogueManager.
func _open_dialogue_window(npc: NPC) -> void:
        if _dialogue_window != null:
                return
        # P8: выбор entry по условиям квестов/флагов. on_npc_talked выполняется
        # ВНУТРИ start_dialogue (до выбора entry — тексты «сдай квест» верные).
        var dialogue_id := DialogueManager.start_dialogue(npc.npc_id)
        _dialogue_window = DialogueWindow.new()
        _dialogue_window.npc_display_name = npc.display_name
        _dialogue_window.dialogue_id = dialogue_id
        _dialogue_window.use_manager = not dialogue_id.is_empty()
        # P7: торговец/мастер за NPC — DialogueWindow построит кнопки
        # Trade / Alchemy / Learn (traders.json).
        _dialogue_window.trader_id = npc.trader_id
        add_child(_dialogue_window)
        ModalStack.push(_dialogue_window)
        _dialogue_window.connect("closed", _on_dialogue_closed)


func _on_dialogue_closed() -> void:
        _dialogue_window = null


## Alt+Q — окно квестов (P8, мануал p.8).
func _open_quest_window() -> void:
        if _quest_window != null:
                return
        _quest_window = QuestWindow.new()
        add_child(_quest_window)
        ModalStack.push(_quest_window)
        _quest_window.connect("closed", _on_quest_window_closed)


func _on_quest_window_closed() -> void:
        _quest_window = null


## Alt+J — журнал Вивьен (P8, мануал p.8).
func _open_journal_window() -> void:
        if _journal_window != null:
                return
        _journal_window = JournalWindow.new()
        add_child(_journal_window)
        ModalStack.push(_journal_window)
        _journal_window.connect("closed", _on_journal_window_closed)


func _on_journal_window_closed() -> void:
        _journal_window = null


## Alt+C — лагерь (P9, мануал p.35): сон до 06:00, полное hp/mp,
## расход 1 еда + 1 вода на живого героя. Логика в CampWindow (headless-тестируется).
func _open_camp_window() -> void:
        if _camp_window != null:
                return
        _camp_window = (load("res://scripts/ui/CampWindow.gd") as GDScript).new()
        add_child(_camp_window)
        ModalStack.push(_camp_window)
        _camp_window.connect("closed", _on_camp_window_closed)


func _on_camp_window_closed() -> void:
        _camp_window = null


## F1 — справка (P9, BLOCK 4). В бою не открывается (battle UI layer 50 выше).
func _open_help_window() -> void:
        if _help_window != null:
                return
        _help_window = (load("res://scripts/ui/HelpWindow.gd") as GDScript).new()
        add_child(_help_window)
        ModalStack.push(_help_window)
        _help_window.connect("closed", _on_help_window_closed)


func _on_help_window_closed() -> void:
        _help_window = null


## Alt+F — формация В МИРЕ (P9): перестановка рядов по умолчанию
## (Game.formation оверрайды; будущие бои стартуют с этих рядов).
func _open_formation_window() -> void:
        if _formation_window != null:
                return
        _formation_window = (load("res://scripts/ui/FormationWindow.gd") as GDScript).new()
        add_child(_formation_window)
        ModalStack.push(_formation_window)
        _formation_window.connect("closed", _on_formation_window_closed)


func _on_formation_window_closed() -> void:
        _formation_window = null


## P8: тост «Quest completed: <name>» в мире (3.5 с). Скрыт по умолчанию.
func _on_quest_completed_toast(_quest_id: String, display_name: String) -> void:
        if _toast_label == null:
                return
        _toast_label.text = Loc.t("Quest completed: %s") % display_name
        _toast_label.visible = true
        var timer := get_tree().create_timer(3.5)
        timer.timeout.connect(func() -> void:
                if _toast_label != null and is_instance_valid(_toast_label):
                        _toast_label.visible = false)
        BlackBox.log("quest.toast", {"name": display_name})


# ---------- Интеракция (E): NPC -> выход -> предмет -> животное ----------

func _try_interact() -> void:
        var scene := LocationManager.current_scene
        if scene == null or _player == null:
                return
        var from_pos := _player.global_position
        # 1) NPC: диалог (P5).
        var npc := scene.nearest_npc(from_pos)
        if npc != null:
                BlackBox.log("npc.interact", {"id": npc.npc_id, "dialogue": npc.dialogue_id})
                scene.npc_interacted.emit(npc.npc_id)
                _open_dialogue_window(npc)
                return
        # 2) Выход локации: переход (решение P5 — только через выход в мире).
        var exit_def := scene.nearest_exit(from_pos)
        if not exit_def.is_empty():
                var to_id := String(exit_def.get("to_location", ""))
                BlackBox.log("location.exit", {"from": Game.current_location, "to": to_id})
                scene.exit_triggered.emit(to_id)
                return
        # 2.5) P6: враг — запуск боя (единственный способ боя: interact, не auto-proximity).
        var enemy := scene.nearest_enemy(from_pos)
        if enemy != null:
                BlackBox.log("enemy.interact", {"id": enemy.enemy_id, "name": enemy.display_name})
                scene.enemy_interacted.emit(enemy)
                start_battle_for_enemy(enemy)
                return
        # 2.7) P7 (BLOCK 0.4): сундук — лут в инвентарь активного героя.
        var chest := scene.nearest_chest(from_pos)
        if chest != null:
                BlackBox.log("chest.interact", {"chest": chest.chest_id, "opened": chest.opened})
                chest.open_for(Game.get_active_character())
                return
        # 3) Предметы на земле (P4).
        if _try_pickup():
                return
        # 4) Животное: подсказка без UI (решение P5 — атмосфера).
        var animal := scene.nearest_animal(from_pos)
        if animal != null:
                scene.animal_interacted.emit(animal)
                BlackBox.log("animal.interact", {"type": animal.animal_type})
                print("[WorldRoot] interact: %s (%s) — животное, взаимодействия нет (атмосфера SE, мануал p.4)" % [
                                animal.animal_type, animal.name])


## interact (E): ближайший GroundItem в радиусе pickup_radius -> инвентарь
## активного героя; при переполнении предмет остаётся на земле (мануал p.10).
## Возвращает true, если предмет подобран (приоритет интеракции).
func _try_pickup() -> bool:
        var nearest: GroundItem = null
        var best := INF
        for node in get_tree().get_nodes_in_group("ground_items"):
                var ground := node as GroundItem
                if ground == null:
                        continue
                var dist := ground.global_position.distance_to(_player.global_position)
                if dist <= ground.pickup_radius and dist < best:
                        best = dist
                        nearest = ground
        if nearest == null:
                print("[WorldRoot] interact: рядом нет предметов/NPC/выходов")
                return false
        var ch := Game.get_active_character()
        if ch == null:
                return false
        if ch.add_to_inventory(nearest.item_id, nearest.count):
                BlackBox.log("ground.pickup", {"item": nearest.item_id, "count": nearest.count, "ok": true})
                print("[WorldRoot] pickup: %s x%d -> %s (Load %.1f kg)" % [
                                nearest.item_id, nearest.count, ch.data.display_name, ch.get_total_load()])
                nearest.queue_free()
                return true
        BlackBox.log("ground.pickup", {"item": nearest.item_id, "ok": false})
        push_warning("Inventory full: %s не помещается — предмет остался на земле" % nearest.item_id)
        return false


## Drop из инвентаря: GroundItem перед игроком (1 м по взгляду, не в голове —
## y=0, бокс поднимается над землёй сам).
func _on_inventory_drop(item_id: String, count: int) -> void:
        if _player == null:
                return
        var forward := -_player.global_transform.basis.z
        forward.y = 0.0
        if forward.length() < 0.01:
                forward = Vector3(0.0, 0.0, -1.0)
        forward = forward.normalized()
        var pos := _player.global_position + forward * 1.0
        pos.y = 0.0
        var ground := GroundItem.new()
        add_child(ground)
        ground.spawn_at(pos, item_id, count)
        BlackBox.log("ground.drop", {"item": item_id, "count": count, "pos": pos})
        print("[WorldRoot] drop: %s x%d на землю перед игроком" % [item_id, count])


# ---------- Бой (P6) ----------

## Запуск боя: мир прячется (visible=false + process off — дешевле пересоздания,
## решение промпта 4.3), HUD скрыт, мышь видима, BattleScene вместо мира.
func start_battle_for_enemy(enemy: EnemyPlaceholder) -> void:
        if _battle_active or _battle_scene != null:
                return
        var scene := LocationManager.current_scene
        if scene == null:
                return
        _battle_enemy_node = enemy
        _battle_active = true
        Game.start_battle([enemy.enemy_id])  # Events.battle_started (шина P1)
        for node in _battle_hud_nodes:
                if is_instance_valid(node):
                        node.visible = false
        if _player != null:
                _player.visible = false
        scene.visible = false
        scene.set_process(false)
        scene.set_physics_process(false)
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE  # кнопки боя требуют курсора
        _battle_scene = (load("res://scripts/battle/BattleScene.gd") as GDScript).new()
        (_battle_scene as BattleScene).setup([enemy.enemy_id])
        add_child(_battle_scene)
        (_battle_scene as BattleScene).connect("battle_finished", _on_battle_finished)


## Конец боя: victory — враг удалён с карты; flee — враг остаётся;
## defeat — экран уже показан, choice от кнопки: reload autosave / new game.
func _on_battle_finished(result: String, rewards: Dictionary) -> void:
        _battle_active = false
        if _battle_scene != null and is_instance_valid(_battle_scene):
                _battle_scene.queue_free()
                _battle_scene = null
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
        var scene := LocationManager.current_scene
        if result == "victory" and _battle_enemy_node != null and scene != null:
                scene.remove_enemy(_battle_enemy_node)
        _battle_enemy_node = null
        for node in _battle_hud_nodes:
                if is_instance_valid(node):
                        node.visible = true
        if _player != null:
                _player.visible = true
                _player.velocity = Vector3.ZERO
        if scene != null:
                scene.visible = true
                scene.set_process(true)
                scene.set_physics_process(true)
                # Позицию игрока не трогаем (бой был «на месте»); камера игрока снова current.
                var cam := _player.get_node_or_null("Camera3D") as Camera3D
                if cam != null:
                        cam.current = true
        if result == "defeat":
                # Решение промпта 6.4: default — reload последнего autosave; нет autosave — new game.
                var choice := String(rewards.get("defeat_choice", "load_autosave"))
                if choice == "new_game" or not SaveSystem.slot_exists(SaveSystem.AUTOSAVE_SLOT):
                        if choice != "new_game":
                                push_warning("WorldRoot: autosave не найден — New Game после поражения")
                        Game.new_game()
                        LocationManager.enter_location(Game.current_location, false)
                else:
                        SaveSystem.load_slot(SaveSystem.AUTOSAVE_SLOT)
                        LocationManager.enter_location(Game.current_location, true)
        # P12: level-up, отложенные из боя (manual mode) — окно распределения
        # очков ПОСЛЕ боя. Поражение пересоздало партию — цель не найдётся,
        # окно не откроется (open-гейт target == null).
        for char_id in _pending_levelups:
                _open_level_up_window(char_id)
        _pending_levelups.clear()


# ---------- Применение опций к миру ----------

## Brightness (adjustment) и post_process (glow) — к среде АКТИВНОЙ локации,
## немедленно, в т.ч. по Events.settings_changed при живом окне Options.
func _apply_environment_settings() -> void:
        var scene := LocationManager.current_scene
        if scene == null or scene.env == null:
                return
        scene.env.adjustment_enabled = true
        scene.env.adjustment_brightness = clampf(float(Settings.get_value("brightness")), 0.5, 2.0)
        scene.env.glow_enabled = bool(Settings.get_value("post_process"))


## Edge scroll: вращение камеры у краёв экрана (мануал p.6).
## При MOUSE_MODE_CAPTURED позиция мыши «застывает» в центре — поведение
## проверяется в приёмке; код оставлен для видимого курсора (см. UNVERIFIED_API).
func _edge_scroll(delta: float) -> void:
        if not bool(Settings.get_value("edge_scroll")):
                return
        if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
                return
        var vp := get_viewport()
        var size := vp.get_visible_rect().size
        var pos := vp.get_mouse_position()
        if pos.x <= EDGE_BORDER_PX:
                _yaw += EDGE_ROTATE_SPEED * delta
        elif pos.x >= size.x - EDGE_BORDER_PX:
                _yaw -= EDGE_ROTATE_SPEED * delta
        if pos.y <= EDGE_BORDER_PX:
                _pitch = clampf(_pitch + EDGE_ROTATE_SPEED * 0.5 * delta, -PITCH_LIMIT, PITCH_LIMIT)
        elif pos.y >= size.y - EDGE_BORDER_PX:
                _pitch = clampf(_pitch - EDGE_ROTATE_SPEED * 0.5 * delta, -PITCH_LIMIT, PITCH_LIMIT)


## Footsteps: опция + движение по полу -> Audio.play_sfx раз в FOOTSTEP_INTERVAL.
func _footsteps(delta: float) -> void:
        if not bool(Settings.get_value("footsteps")):
                return
        if not _player.is_on_floor() or _player.velocity.length() <= MIN_MOVE_SPEED:
                _footstep_accum = 0.0
                return
        _footstep_accum += delta
        if _footstep_accum < FOOTSTEP_INTERVAL:
                return
        _footstep_accum = 0.0
        # Файла нет — Audio тихо игнорирует отсутствующий ассет (правило 5).
        Audio.play_sfx(FOOTSTEP_PATH)


# ---------- HUD ----------

func _update_hud() -> void:
        if _hud_label == null:
                return
        # ФИКС P7 (BLOCK 0.3): HUD показывает РОВНО 2 короткие строки подсказок
        # (без name|location|time — то переехало в PartyHUD «золото»-строку).
        # Претензия приёмки P5/P6: длинная строка подсказок уходила под панель
        # компаса (правый верхний угол). Каждая строка теперь <= ~70 символов и
        # заканчивается задолго до x компаса (см. тест test_p7_microfixes).
        _hud_label.text = "WASD — движение | мышь — обзор | Shift — бег | E — интеракция\nEsc — меню | Alt+I — статы | I — инвентарь | Alt+M/W — карты"


# ---------- Скорость и события партии ----------

func _update_speed_from_active() -> void:
        var ch := Game.get_active_character()
        # Character.walk_speed (м/с), пересчитан в recalc_stats() по dex и снаряжению.
        _speed = FALLBACK_SPEED if ch == null else ch.walk_speed


func _on_active_changed(_index: int) -> void:
        _update_speed_from_active()


func _on_level_up(character_id: String, _new_level: int) -> void:
        # Уровень мог изменить dex -> walk_speed; перечитываем.
        _update_speed_from_active()
        # P12 (BLOCK 1): LevelUpWindow — только manual mode и вне боя. В бою
        # откладываем до battle_finished (бой — состояние, окна поверх боя нет).
        if not Character._manual_level_up():
                return
        if _battle_active:
                if not _pending_levelups.has(character_id):
                        _pending_levelups.append(character_id)
                return
        _open_level_up_window(character_id)


## P12: окно распределения очков (manual mode). Одно окно одновременно;
## повторный level-up того же героя подхватится refresh'ем окна.
func _open_level_up_window(character_id: String) -> void:
        if _level_up_window != null:
                return
        if not Character._manual_level_up():
                return
        var target: Character = null
        for member in Game.party:
                if member != null and member.data.id == character_id:
                        target = member
                        break
        if target == null:
                return
        _level_up_window = (load("res://scripts/ui/LevelUpWindow.gd") as GDScript).new()
        _level_up_window.setup(target)
        add_child(_level_up_window)
        ModalStack.push(_level_up_window)
        _level_up_window.connect("closed", _on_level_up_window_closed)


func _on_level_up_window_closed() -> void:
        _level_up_window = null
