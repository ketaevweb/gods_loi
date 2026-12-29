# class_name Animal — животное Special Edition (мануал p.4: крысы, курицы,
# собаки, мыши, змеи, бабочки). Атмосфера: случайное блуждание вокруг точки
# дома; взаимодействие (E) не открывает ничего — подсказка/журнал (решение P5).
#
# ДЕТЕРМИНИЗМ (правило P4.6): выбор направления/длительности — ТОЛЬКО через
# Game.rng (никаких randf()). Одинаковый seed -> одинаковое блуждание.
# Таймер решений движется по delta — последовательность вызовов _process
# одинакова при одинаковой симуляции (тест: 100 шагов dt=0.1 → позиция
# изменилась; два прогона с одним seed → совпадают).
class_name Animal
extends Node3D

const DECISION_MIN_SEC: float = 1.0   # интервалы смены направления, сек
const DECISION_MAX_SEC: float = 3.0
const TURN_SPEED: float = 3.0         # плавность поворота скорости (lerp/сек)
const BUTTERFLY_ANGULAR: float = 1.6  # рад/с полёта по кругу
const BUTTERFLY_BOB: float = 0.25     # амплитуда вертикального покачивания

var animal_type: String = "chicken"   # chicken|dog|rat|mouse|snake|butterfly
var wander_radius: float = 4.0
var base_speed: float = 1.2
var home: Vector3 = Vector3.ZERO
var current_direction: Vector3 = Vector3.FORWARD

var _decision_timer: float = 0.0
var _velocity: Vector3 = Vector3.ZERO
var _angle: float = 0.0               # фаза круга бабочки
var _built: bool = false


func _ready() -> void:
	add_to_group("animals")
	if not _built:
		_build_visuals()


## Конфигурация до/после add_child: тип, точка дома, радиус блуждания.
func configure(type: String, spawn_position: Vector3, radius: float = 4.0) -> void:
	animal_type = type
	home = spawn_position
	wander_radius = radius
	position = spawn_position
	_angle = Game.rng.randf() * TAU
	_decision_timer = Game.rng.randf_range(DECISION_MIN_SEC, DECISION_MAX_SEC)
	if is_inside_tree() and not _built:
		_build_visuals()


func _process(delta: float) -> void:
	if animal_type == "butterfly":
		_process_butterfly(delta)
		return
	_decision_timer -= delta
	if _decision_timer <= 0.0:
		_pick_new_direction()
	# Плавный разгон к выбранному направлению.
	_velocity = _velocity.lerp(current_direction * base_speed, clampf(TURN_SPEED * delta, 0.0, 1.0))
	var next := global_position + _velocity * delta
	# Не выходить из радиуса блуждания: разворачиваемся к дому.
	if next.distance_to(home) > wander_radius:
		current_direction = (home - global_position).normalized()
		_velocity = _velocity.lerp(current_direction * base_speed, 0.5)
		next = global_position + _velocity * delta
	next.y = home.y
	global_position = next
	# Морда по ходу движения.
	if _velocity.length() > 0.05:
		var target_yaw := atan2(-_velocity.x, -_velocity.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, clampf(TURN_SPEED * delta, 0.0, 1.0))


func _pick_new_direction() -> void:
	var angle := Game.rng.randf() * TAU
	current_direction = Vector3(sin(angle), 0.0, cos(angle))
	_decision_timer = Game.rng.randf_range(DECISION_MIN_SEC, DECISION_MAX_SEC)


## Бабочка: полёт по кругу вокруг дома + покачивание высоты (без Game.rng
## в _process — траектория полностью детерминирована фазой _angle).
func _process_butterfly(delta: float) -> void:
	_angle += BUTTERFLY_ANGULAR * delta
	var radius := wander_radius * 0.6
	var offset := Vector3(sin(_angle) * radius, sin(_angle * 2.3) * BUTTERFLY_BOB, cos(_angle) * radius)
	global_position = home + offset
	rotation.y = _angle


# ---------- Визуал (плейсхолдеры по типу, правило 5) ----------

func _build_visuals() -> void:
	_built = true
	var body := MeshInstance3D.new()
	var label_text := ""
	match animal_type:
		"chicken":
			body.mesh = _box(Vector3(0.35, 0.35, 0.45), Color(0.85, 0.72, 0.5))
			label_text = Loc.t("Chicken")
			_add_comb()
		"dog":
			body.mesh = _box(Vector3(0.5, 0.55, 0.9), Color(0.55, 0.48, 0.4))
			label_text = Loc.t("Dog")
		"rat":
			body.mesh = _box(Vector3(0.28, 0.22, 0.5), Color(0.35, 0.33, 0.3))
			label_text = Loc.t("Rat")
		"mouse":
			body.mesh = _box(Vector3(0.16, 0.13, 0.28), Color(0.45, 0.42, 0.38))
			label_text = Loc.t("Mouse")
		"snake":
			body.mesh = _box(Vector3(0.16, 0.14, 0.8), Color(0.3, 0.5, 0.32))
			label_text = Loc.t("Snake")
		"butterfly":
			body.mesh = _sphere(0.14, Color(0.85, 0.55, 0.2))
			label_text = ""
		_:
			body.mesh = _box(Vector3(0.3, 0.3, 0.3), Color(0.6, 0.6, 0.6))
			label_text = Loc.t(animal_type)
	body.position = Vector3(0.0, 0.2, 0.0)
	add_child(body)
	if not label_text.is_empty():
		var label := Label3D.new()
		label.text = label_text
		label.position = Vector3(0.0, 0.7, 0.0)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.pixel_size = 0.01
		label.font_size = 16
		label.outline_size = 6
		add_child(label)


func _add_comb() -> void:
	var comb := Assets.placeholder_mesh(Vector3(0.08, 0.12, 0.2), Color(0.8, 0.2, 0.2))
	comb.position = Vector3(0.0, 0.45, 0.1)
	add_child(comb)


func _box(size: Vector3, color: Color) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = Assets.color_material(color)
	return mesh


func _sphere(radius: float, color: Color) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.material = Assets.color_material(color)
	return mesh
