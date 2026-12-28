# Главное меню (CanvasLayer, собирается кодом).
# Сигналы слушает scripts/Main.gd: New Game / Load (окно слотов P3) /
# Options (окно настроек P3) / Exit.
extends CanvasLayer

signal new_game_pressed
signal load_pressed
signal options_pressed
signal exit_pressed


func _ready() -> void:
	layer = 10

	var background := ColorRect.new()
	background.color = Color(0.03, 0.03, 0.06)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	# Единая колонка: заголовок сверху, меню по центру, подпись снизу.
	var root := MarginContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("margin_top", 60)
	root.add_theme_constant_override("margin_bottom", 40)
	add_child(root)

	var column := VBoxContainer.new()
	root.add_child(column)

	var title := Assets.make_label("GODS: Lands of Infinity SE — Remake", 40)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
	column.add_child(title)

	var spacer_top := Control.new()
	spacer_top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer_top)

	var menu := VBoxContainer.new()
	menu.add_theme_constant_override("separation", 14)
	menu.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(menu)

	menu.add_child(_make_button("New Game", _on_new_game_pressed))
	menu.add_child(_make_button("Load", _on_load_pressed))
	menu.add_child(_make_button("Options", _on_options_pressed))
	menu.add_child(_make_button("Exit", _on_exit_pressed))

	var spacer_bottom := Control.new()
	spacer_bottom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer_bottom)

	var caption := Assets.make_label("Fan remake prototype", 14)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.modulate = Color(1.0, 1.0, 1.0, 0.7)
	column.add_child(caption)


func _make_button(text: String, handler: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(280.0, 44.0)
	button.add_theme_font_size_override("font_size", 20)
	button.pressed.connect(handler)
	return button


func _on_new_game_pressed() -> void:
	new_game_pressed.emit()


func _on_load_pressed() -> void:
	load_pressed.emit()


func _on_options_pressed() -> void:
	# Мануал p.6: окно Options открывает Main (show_with_context("main_menu")).
	options_pressed.emit()


func _on_exit_pressed() -> void:
	exit_pressed.emit()
