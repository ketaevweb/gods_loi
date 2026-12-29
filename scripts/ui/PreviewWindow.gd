# Полноэкранный 3D-просмотр героя (мануал стр. 11 Preview: «вид реального
# персонажа»). Открывается кнопкой «Preview» из StatsWindow или InventoryWindow
# поверх родителя (push в ModalStack — Esc возвращает родителя, решение P4).
# CanvasLayer layer=44 — над InventoryWindow (42)/EquipmentWindow (43), под
# SaveLoadWindow (45); обоснование — docs/STATUS.md (решения P4).
# Орбитальная камера: LMB-drag — вращение, колесо — приближение/отдаление.
# Модель — плейсхолдер (CharacterPreviewModel): реальные GLB — P5+.
extends CanvasLayer

signal closed

const ZOOM_MIN: float = 1.6
const ZOOM_MAX: float = 6.0
const ROTATE_SPEED: float = 0.005

var _viewport_container: SubViewportContainer
var _orbit_yaw: Node3D      # вращение по горизонтали
var _orbit_pitch: Node3D    # наклон по вертикали
var _camera: Camera3D
var _model: Node3D
var _yaw: float = 0.5
var _pitch: float = 0.12
var _distance: float = 3.2
var _dragging: bool = false


func _ready() -> void:
	layer = 44
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_ui()
	_rebuild_model()
	Events.active_character_changed.connect(_rebuild_model)
	Events.inventory_changed.connect(_on_inventory_changed)
	Events.game_loaded.connect(_rebuild_model)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("pause"):
		return
	if ModalStack.top() != self:
		return
	close()
	get_viewport().set_input_as_handled()


func close() -> void:
	closed.emit()
	ModalStack.pop()
	if not ModalStack.is_any_open():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ---------- Построение UI ----------

func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _panel_style())
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)

	var title := Assets.make_label(Loc.t("Preview"), 24)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
	column.add_child(title)

	_viewport_container = SubViewportContainer.new()
	_viewport_container.stretch = true
	_viewport_container.custom_minimum_size = Vector2(680.0, 470.0)
	_viewport_container.gui_input.connect(_on_preview_input)
	column.add_child(_viewport_container)

	var hint := Assets.make_label(Loc.t("LMB drag — rotate, mouse wheel — zoom"), 13)
	hint.modulate = Color(1.0, 1.0, 1.0, 0.6)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(hint)

	var back := Button.new()
	back.text = Loc.t("Back")
	back.custom_minimum_size = Vector2(160.0, 38.0)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(close)
	column.add_child(back)

	_build_preview_scene()


## Мини-мир превью: own_world_3d, свет, орбитальная камера вокруг модели.
func _build_preview_scene() -> void:
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport_container.add_child(vp)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.08, 0.1)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.75, 0.8)
	env.ambient_light_energy = 0.65
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	vp.add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -35.0, 0.0)
	sun.shadow_enabled = true
	vp.add_child(sun)

	# Орбита: yaw-нод (горизонталь) -> pitch-нод (наклон) -> камера на дистанции.
	_orbit_yaw = Node3D.new()
	_orbit_yaw.position = Vector3(0.0, 1.0, 0.0)
	vp.add_child(_orbit_yaw)
	_orbit_pitch = Node3D.new()
	_orbit_yaw.add_child(_orbit_pitch)
	_camera = Camera3D.new()
	_camera.position = Vector3(0.0, 0.35, _distance)
	_orbit_pitch.add_child(_camera)

	_model = (load("res://scripts/ui/CharacterPreviewModel.gd") as GDScript).new()
	vp.add_child(_model)


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.09, 0.96)
	style.border_color = Color(0.62, 0.55, 0.35)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	return style


# ---------- Орбитальная камера ----------

func _process(_delta: float) -> void:
	if _orbit_yaw == null:
		return
	_orbit_yaw.rotation.y = _yaw
	_orbit_pitch.rotation.x = _pitch
	_camera.position = Vector3(0.0, 0.35, _distance)


func _on_preview_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		_dragging = mb.pressed
		return
	var wheel := event as InputEventMouseButton
	if wheel != null and wheel.pressed \
			and (wheel.button_index == MOUSE_BUTTON_WHEEL_UP or wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		var factor := 0.9 if wheel.button_index == MOUSE_BUTTON_WHEEL_UP else 1.1
		_distance = clampf(_distance * factor, ZOOM_MIN, ZOOM_MAX)
		return
	var motion := event as InputEventMouseMotion
	if motion != null and _dragging:
		_yaw -= motion.relative.x * ROTATE_SPEED
		_pitch = clampf(_pitch - motion.relative.y * ROTATE_SPEED, -1.2, 1.2)


# ---------- Модель активного героя ----------

func _rebuild_model() -> void:
	if _model != null:
		_model.rebuild(Game.get_active_character())


func _on_inventory_changed() -> void:
	# Экипировка могла измениться в InventoryWindow под окном.
	_rebuild_model()
