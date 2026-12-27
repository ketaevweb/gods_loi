# Тестовый мир (этап P1, расширен в P2): окружение, пол, игрок от первого лица,
# HUD, пауза + PartyHUD и StatsWindow, F9-debug уровней.
# Собирается целиком кодом; персонажи — Character из Game.get_active_character().
extends Node3D

const GRAVITY: float = 9.8
const PITCH_LIMIT: float = 1.4  # ~80° вверх/вниз, чтобы камера не переворачивалась
const FALLBACK_SPEED: float = 5.0  # если партия пуста (не должно случаться в мире)

var _player: CharacterBody3D
var _camera: Camera3D
var _yaw: float = 0.0    # вращение вокруг вертикали (мышь по X)
var _pitch: float = 0.0  # наклон камеры (мышь по Y)
var _speed: float = FALLBACK_SPEED
var _paused: bool = false  # своё состояние паузы, НЕ get_tree().paused
var _hud_label: Label
var _pause_overlay: Control
var _stats_window: Node = null  # CanvasLayer (скрипт StatsWindow.gd), доступ по сигналам


func _ready() -> void:
	_build_environment()
	_build_floor()
	_build_landmarks()
	_build_player()
	_build_hud()
	_build_pause_overlay()
	_build_party_hud()
	_build_stats_window()
	_update_speed_from_active()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# Скорость активного героя (Character.walk_speed) + реакция на смену героя и уровни.
	Events.active_character_changed.connect(_on_active_changed)
	Events.level_up.connect(_on_level_up)
	print("[TestBoot] ready, location=", Game.current_location, " party=", Game.party.size())


func _unhandled_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# Чувствительность из опций (мануал, p.6: controls/mouse sensitivity).
		var sens: float = float(Settings.get_value("mouse_sens"))
		_yaw -= motion.relative.x * sens
		_pitch = clampf(_pitch - motion.relative.y * sens, -PITCH_LIMIT, PITCH_LIMIT)
		return
	if event.is_action_pressed("pause"):
		_set_paused(not _paused)
		return
	# F9 — отладочный +1 уровень активному герою (калибровка мануала стр. 9).
	if event.is_action_pressed("debug_levelup"):
		Game.debug_levelup()
		return
	# F10/F11 — отладочные сейв/лоад слота 1 (UI слотов сознательно в P3).
	if event.is_action_pressed("debug_save"):
		var saved := SaveSystem.save_slot(1)
		print("[TestBoot] debug_save slot 1 -> %s" % saved)
		return
	if event.is_action_pressed("debug_load"):
		var loaded := SaveSystem.load_slot(1)
		print("[TestBoot] debug_load slot 1 -> %s" % loaded)


func _physics_process(delta: float) -> void:
	if _paused or _player == null:
		return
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


func _build_pause_overlay() -> void:
	_pause_overlay = Control.new()
	_pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.visible = false

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.add_child(center)
	center.add_child(Assets.make_label("PAUSED", 48))

	add_child(_pause_overlay)


## HUD партии внизу слева + золото внизу справа (мануал стр. 8).
## Решение: отдельный CanvasLayer-ребёнок TestBoot, layer=2 (HUD=1, StatsWindow=3).
func _build_party_hud() -> void:
	var party_hud := (load("res://scripts/ui/PartyHUD.gd") as GDScript).new()
	add_child(party_hud)


## Окно статистики (Alt+I). Слой 3; закрытие через сигнал closed — TestBoot
## возвращает курсор в захват, только если мир не на паузе.
func _build_stats_window() -> void:
	_stats_window = (load("res://scripts/ui/StatsWindow.gd") as GDScript).new()
	add_child(_stats_window)
	_stats_window.connect("closed", _on_stats_closed)


# ---------- HUD ----------

func _update_hud() -> void:
	if _hud_label == null:
		return
	var ch := Game.get_active_character()
	var character_name := "—" if ch == null else ch.data.display_name
	var day_night := "ночь" if Game.is_night() else "день"
	# Время в левом верхнем углу (мануал, p.8). Золото теперь только в PartyHUD.
	_hud_label.text = "WASD/стрелки — движение, мышь — обзор, Shift — бег, Esc — пауза, Alt+I — статы, F9 — уровень, F10/F11 — сейв/лоад\n%s | %02d:%02d, день %d (%s)" % [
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


# ---------- Пауза ----------

func _set_paused(paused: bool) -> void:
	_paused = paused
	if _pause_overlay != null:
		_pause_overlay.visible = paused
	# Пауза освобождает курсор, снятие — захватывает обратно.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED


## Окно статов закрыто: захватываем курсор, если мир не на паузе.
func _on_stats_closed() -> void:
	if not _paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
