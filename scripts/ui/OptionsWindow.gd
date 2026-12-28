# Окно настроек (мануал p.6 CONTROLS AND OPTIONS) — переиспользуется из
# главного меню (context "main_menu") и из EscMenu (context "in_game").
# CanvasLayer layer=40: в игре лежит НАД EscMenu (30) — Esc закрывает Options,
# возврат в открытое EscMenu под ним (задокументированное решение).
# Каждый контрол применяет значение немедленно через Settings.set_value
# (эмитится Events.settings_changed, файл user://settings.json перезаписывается).
# Время жизни: in_game — ModalStack (pop() -> queue_free), main_menu — сам
# queue_free по закрытию (владелец — Main).
extends CanvasLayer

signal closed

const MOUSE_SENS_MIN: float = 0.01
const MOUSE_SENS_MAX: float = 0.2
const MOUSE_SENS_STEP: float = 0.005
const BRIGHTNESS_MIN: float = 0.5
const BRIGHTNESS_MAX: float = 2.0
const BRIGHTNESS_STEP: float = 0.01
const VOLUME_STEP: float = 0.01

var _context: String = "main_menu"
var _built: bool = false
var _difficulty_option: OptionButton


func _ready() -> void:
	layer = 40


## Контекст задаётся ДО добавления в дерево владельцем (Main или TestBoot).
func show_with_context(context: String) -> void:
	_context = context
	if _built:
		return
	_built = true
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("pause"):
		return
	# В in_game закрываем только если окно верхнее; в main_menu окна в стеке нет.
	if _context == "in_game" and ModalStack.top() != self:
		return
	close()
	get_viewport().set_input_as_handled()


## Закрытие: in_game — через ModalStack.pop(); main_menu — прямой free.
func close() -> void:
	closed.emit()
	if _context == "in_game":
		ModalStack.pop()
		if not ModalStack.is_any_open():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		queue_free()


## Блокировка смены сложности (будущее: во время боя; сейчас не используется).
func set_difficulty_locked(locked: bool) -> void:
	if _difficulty_option != null:
		_difficulty_option.disabled = locked


# ---------- Построение UI ----------

func _build_ui() -> void:
	# Затемнение-перехватчик: меню/мир не получают клики мимо панели.
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.6)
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

	var title := Assets.make_label("Options", 28)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
	column.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(620.0, 380.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)

	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)

	# Gameplay (мануал p.6).
	_add_section(list, "Gameplay")
	_add_check(list, "Autosave", "autosave")
	_add_check(list, "Post process effect", "post_process")
	_add_check(list, "Battle camera animation", "battle_cam_anim")
	_add_check(list, "Scroll on screen border", "edge_scroll")
	_add_check(list, "Footsteps sound", "footsteps")

	# Audio.
	_add_section(list, "Audio")
	_add_slider(list, "Music volume", "vol_music", 0.0, 1.0, VOLUME_STEP)
	_add_slider(list, "SFX volume", "vol_sfx", 0.0, 1.0, VOLUME_STEP)
	_add_slider(list, "Voice volume", "vol_voice", 0.0, 1.0, VOLUME_STEP)

	# Video.
	_add_section(list, "Video")
	_add_slider(list, "Brightness", "brightness", BRIGHTNESS_MIN, BRIGHTNESS_MAX, BRIGHTNESS_STEP)

	# Difficulty (мануал p.8: менять можно вне боя).
	_add_section(list, "Difficulty")
	_add_difficulty(list)

	# Controls (мануал p.6: mouse sensitivity; ремап — позже).
	_add_section(list, "Controls")
	_add_slider(list, "Mouse sensitivity", "mouse_sens", MOUSE_SENS_MIN, MOUSE_SENS_MAX, MOUSE_SENS_STEP)
	var controls_row := HBoxContainer.new()
	controls_row.add_theme_constant_override("separation", 8)
	list.add_child(controls_row)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(220.0, 0.0)
	controls_row.add_child(spacer)
	var remap := Button.new()
	remap.text = "Controls..."
	remap.custom_minimum_size = Vector2(140.0, 30.0)
	remap.pressed.connect(_on_remap_pressed)
	controls_row.add_child(remap)

	var back := Button.new()
	back.text = "Back"
	back.custom_minimum_size = Vector2(160.0, 38.0)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(close)
	column.add_child(back)


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.09, 0.96)
	style.border_color = Color(0.62, 0.55, 0.35)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style


func _add_section(parent: Control, text: String) -> void:
	var header := Assets.make_label(text, 18)
	header.add_theme_color_override("font_color", Color(0.85, 0.8, 0.65))
	parent.add_child(header)


## Чекбокс опции: изменение -> Settings.set_value немедленно.
func _add_check(parent: Control, caption: String, key: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var label := Assets.make_label(caption, 15)
	label.custom_minimum_size = Vector2(220.0, 0.0)
	row.add_child(label)
	var check := CheckButton.new()
	check.button_pressed = bool(Settings.get_value(key))
	check.toggled.connect(_on_check_toggled.bind(key))
	row.add_child(check)


func _on_check_toggled(pressed: bool, key: String) -> void:
	Settings.set_value(key, pressed)


## Слайдер опции: 0..1/яркость/чувствительность; подпись текущего значения.
func _add_slider(parent: Control, caption: String, key: String, min_value: float, max_value: float, step: float) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var label := Assets.make_label(caption, 15)
	label.custom_minimum_size = Vector2(220.0, 0.0)
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.value = float(Settings.get_value(key))
	slider.custom_minimum_size = Vector2(260.0, 20.0)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(slider)
	var value_label := Assets.make_label("%.2f" % slider.value, 15)
	value_label.custom_minimum_size = Vector2(52.0, 0.0)
	row.add_child(value_label)
	slider.value_changed.connect(_on_slider_changed.bind(key, value_label))


func _on_slider_changed(value: float, key: String, value_label: Label) -> void:
	value_label.text = "%.2f" % value
	Settings.set_value(key, value)


func _add_difficulty(parent: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var label := Assets.make_label("Difficulty", 15)
	label.custom_minimum_size = Vector2(220.0, 0.0)
	row.add_child(label)
	_difficulty_option = OptionButton.new()
	for difficulty_name in Settings.DIFFICULTY_NAMES:
		_difficulty_option.add_item(String(difficulty_name))
	var current: int = clampi(int(Settings.get_value("difficulty")), 0, Settings.DIFFICULTY_NAMES.size() - 1)
	_difficulty_option.select(current)
	_difficulty_option.item_selected.connect(_on_difficulty_selected)
	row.add_child(_difficulty_option)


func _on_difficulty_selected(index: int) -> void:
	# Мануал p.8: сменить сложность можно вне боя (set_difficulty_locked — P6).
	Settings.set_value("difficulty", index)


func _on_remap_pressed() -> void:
	print("TODO: key remap")
