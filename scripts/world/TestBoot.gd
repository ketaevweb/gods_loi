# Тестовый мир: P1 (окружение/игрок/HUD), P2 (партия/статы/F9), P3
# (EscMenu вместо PAUSED-оверлея, модальные окна через ModalStack, применение
# опций к миру) и P4 (инвентарь I/Tab, подбор предметов E, GroundItem,
# спавн дропа из инвентаря перед игроком).
# Пауза мира = ModalStack.is_any_open() (вычисляемое состояние, не поле).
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

var _player: CharacterBody3D
var _camera: Camera3D
var _yaw: float = 0.0    # вращение вокруг вертикали (мышь по X)
var _pitch: float = 0.0  # наклон камеры (мышь по Y)
var _speed: float = FALLBACK_SPEED
var _hud_label: Label
var _env: Environment = null
var _esc_menu: Node = null       # CanvasLayer (EscMenu.gd), создаётся по Esc
var _stats_window: Node = null   # CanvasLayer (StatsWindow.gd), создаётся по Alt+I
var _save_load_window: Node = null
var _options_window: Node = null
var _inventory_window: Node = null  # CanvasLayer (InventoryWindow.gd), I/Tab (P4)
var _footstep_accum: float = 0.0


func _ready() -> void:
        _build_environment()
        _build_floor()
        _build_landmarks()
        _build_player()
        _build_hud()
        _build_party_hud()
        _spawn_test_items()
        _update_speed_from_active()
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
        # Применение опций к миру + реакция на смену настроек и состава партии.
        _apply_environment_settings()
        Events.settings_changed.connect(_apply_environment_settings)
        Events.active_character_changed.connect(_on_active_changed)
        Events.level_up.connect(_on_level_up)
        # Смена экипировки (P4) могла изменить walk_speed (декс-бонусы) — перечитываем.
        Events.inventory_changed.connect(_update_speed_from_active)
        print("[TestBoot] ready, location=", Game.current_location, " party=", Game.party.size())


func _unhandled_input(event: InputEvent) -> void:
        var motion := event as InputEventMouseMotion
        if motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
                # Чувствительность из опций (мануал, p.6: controls/mouse sensitivity).
                var sens: float = float(Settings.get_value("mouse_sens"))
                _yaw -= motion.relative.x * sens
                _pitch = clampf(_pitch - motion.relative.y * sens, -PITCH_LIMIT, PITCH_LIMIT)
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
        # E — подобрать ближайший GroundItem в радиусе pickup_radius (P4).
        if event.is_action_pressed("interact"):
                _try_pickup()
                return
        # F9 — отладочный +1 уровень активному герою (калибровка мануала стр. 9).
        if event.is_action_pressed("debug_levelup"):
                Game.debug_levelup()
                return
        # F10/F11 — отладочные сейв/лоад слота 1 (дубль UI из SaveLoadWindow).
        if event.is_action_pressed("debug_save"):
                var saved := SaveSystem.save_slot(1)
                print("[TestBoot] debug_save slot 1 -> %s" % saved)
                return
        if event.is_action_pressed("debug_load"):
                var loaded := SaveSystem.load_slot(1)
                print("[TestBoot] debug_load slot 1 -> %s" % loaded)


func _physics_process(delta: float) -> void:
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


func _process(_delta: float) -> void:
        _update_hud()


# ---------- Построение сцены ----------

func _build_environment() -> void:
        var sky_material := ProceduralSkyMaterial.new()
        var sky := Sky.new()
        sky.sky_material = sky_material
        var env := Environment.new()
        env.background_mode = Environment.BG_SKY
        env.sky = sky
        env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
        env.ambient_light_energy = 1.0
        env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
        var world_env := WorldEnvironment.new()
        world_env.environment = env
        add_child(world_env)

        # Солнце под углом (-50°, -30°) с тенями.
        var sun := DirectionalLight3D.new()
        sun.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
        sun.shadow_enabled = true
        add_child(sun)

        # Ссылка для применения опций (brightness/post_process).
        _env = env


func _build_floor() -> void:
        var body := StaticBody3D.new()
        body.name = "Floor"
        var shape := CollisionShape3D.new()
        var box := BoxShape3D.new()
        box.size = Vector3(50.0, 0.2, 50.0)
        shape.shape = box
        body.add_child(shape)
        var mesh := Assets.placeholder_mesh(Vector3(50.0, 0.2, 50.0), Color(0.36, 0.42, 0.33))
        body.add_child(mesh)
        # Центр на y=-0.1 -> верхняя грань пола ровно на y=0.
        body.position = Vector3(0.0, -0.1, 0.0)
        add_child(body)


# Три куба-ориентира, чтобы движение было заметно на пустом полу.
func _build_landmarks() -> void:
        _add_landmark(Vector3(6.0, 1.0, -8.0), Color(0.55, 0.36, 0.2))
        _add_landmark(Vector3(-9.0, 1.5, 4.0), Color(0.3, 0.45, 0.6))
        _add_landmark(Vector3(2.0, 0.75, 9.0), Color(0.5, 0.5, 0.25))


func _add_landmark(pos: Vector3, color: Color) -> void:
        var mesh := Assets.placeholder_mesh(Vector3(1.0, 2.0, 1.0), color)
        mesh.position = pos
        add_child(mesh)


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

        # Спавн чуть выше пола, чтобы было видно падение и приземление.
        body.position = Vector3(0.0, 1.0, 0.0)
        add_child(body)
        _player = body


func _build_hud() -> void:
        var hud := CanvasLayer.new()
        hud.name = "HUD"
        _hud_label = Assets.make_label("", 16)
        _hud_label.position = Vector2(16.0, 12.0)
        hud.add_child(_hud_label)
        add_child(hud)


## HUD партии внизу слева + золото внизу справа (мануал стр. 8).
## Слой layer=2 (HUD=1, StatsWindow=3, EscMenu=30, Options=40, SaveLoad=45).
func _build_party_hud() -> void:
        var party_hud := (load("res://scripts/ui/PartyHUD.gd") as GDScript).new()
        add_child(party_hud)


# ---------- Модальные окна (P3) ----------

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


# ---------- Инвентарь и предметы на земле (P4) ----------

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


## Стартовые предметы для проверки pickup (промпт P4) — спавнятся каждый вход
## в мир; персистентность земли появится на P5+ вместе с локациями.
func _spawn_test_items() -> void:
        _spawn_ground_item(Vector3(5.0, 0.0, -5.0), "iron_dagger", 1)
        _spawn_ground_item(Vector3(-3.0, 0.0, 4.0), "minor_heal_potion", 1)
        _spawn_ground_item(Vector3(2.0, 0.0, 7.0), "bread", 3)


func _spawn_ground_item(pos: Vector3, item_id: String, count: int) -> void:
        var ground_item := (load("res://scripts/world/GroundItem.gd") as GDScript).new()
        add_child(ground_item)
        ground_item.spawn_at(pos, item_id, count)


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
        _spawn_ground_item(pos, item_id, count)
        print("[TestBoot] drop: %s x%d на землю перед игроком" % [item_id, count])


## interact (E): ближайший GroundItem в радиусе pickup_radius -> инвентарь
## активного героя; при переполнении предмет остаётся на земле (мануал p.10).
func _try_pickup() -> void:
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
                print("[TestBoot] interact: рядом нет предметов (радиус 2 м)")
                return
        var ch := Game.get_active_character()
        if ch == null:
                return
        if ch.add_to_inventory(nearest.item_id, nearest.count):
                print("[TestBoot] pickup: %s x%d -> %s (Load %.1f kg)" % [
                        nearest.item_id, nearest.count, ch.data.display_name, ch.get_total_load()])
                nearest.queue_free()
        else:
                push_warning("Inventory full: %s не помещается — предмет остался на земле" % nearest.item_id)


# ---------- Применение опций к миру ----------

## Brightness (adjustment) и post_process (glow) — немедленно, в т.ч. по
## Events.settings_changed при живом окне Options.
func _apply_environment_settings() -> void:
        if _env == null:
                return
        _env.adjustment_enabled = true
        _env.adjustment_brightness = clampf(float(Settings.get_value("brightness")), 0.5, 2.0)
        _env.glow_enabled = bool(Settings.get_value("post_process"))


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
        var ch := Game.get_active_character()
        var character_name := "—" if ch == null else ch.data.display_name
        var day_night := "ночь" if Game.is_night() else "день"
        # Время в левом верхнем углу (мануал, p.8). Золото только в PartyHUD.
        _hud_label.text = "WASD/стрелки — движение, мышь — обзор, Shift — бег, Esc — меню, Alt+I — статы, I/Tab — инвентарь, E — подобрать, F9 — уровень, F10/F11 — сейв/лоад\n%s | %02d:%02d, день %d (%s)" % [
                character_name,
                Game.get_hour(),
                Game.get_minute(),
                Game.day,
                day_night,
        ]


# ---------- Скорость и события партии ----------

func _update_speed_from_active() -> void:
        var ch := Game.get_active_character()
        # Character.walk_speed (м/с), пересчитан в recalc_stats() по dex и снаряжению.
        _speed = FALLBACK_SPEED if ch == null else ch.walk_speed


func _on_active_changed(_index: int) -> void:
        _update_speed_from_active()


func _on_level_up(_character_id: String, _new_level: int) -> void:
        # Уровень мог изменить dex -> walk_speed; перечитываем.
        _update_speed_from_active()
