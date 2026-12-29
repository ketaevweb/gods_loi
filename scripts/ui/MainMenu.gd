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

        # P9 (BLOCK 5): анимированный знак богов за заголовком (процедурный,
        # без чужого арта) + портрет Вивьен справа (texture или плейсхолдер).
        # P10-восстановление: тип через load (не зависит от кеша class_name).
        var sign: Node2D = (load("res://scripts/ui/GodsSign.gd") as GDScript).new()
        sign.position = Vector2(640.0, 205.0)  # лучи не задевают заголовок
        add_child(sign)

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

        menu.add_child(_make_button(Loc.t("New Game"), _on_new_game_pressed))
        menu.add_child(_make_button(Loc.t("Load"), _on_load_pressed))
        menu.add_child(_make_button(Loc.t("Options"), _on_options_pressed))
        menu.add_child(_make_button(Loc.t("Exit"), _on_exit_pressed))

        var spacer_bottom := Control.new()
        spacer_bottom.size_flags_vertical = Control.SIZE_EXPAND_FILL
        column.add_child(spacer_bottom)

        _build_vivien_portrait()

        var caption := Assets.make_label(Loc.t("Fan remake prototype"), 14)
        caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        caption.modulate = Color(1.0, 1.0, 1.0, 0.7)
        column.add_child(caption)


## Портрет Вивьен (мануал p.4/p.7: «new face of Vivien»): если
## res://assets/portraits/vivien.png существует — TextureRect, иначе
## цветной квадрат portrait_color + подпись (правило 5, copyright-safe).
func _build_vivien_portrait() -> void:
        var raw: Dictionary = DB.get_character("vivien")
        if raw.is_empty():
                return
        var portrait_color := Color(0.43, 0.31, 0.62)
        var color_text := String(raw.get("portrait_color", ""))
        if color_text.begins_with("#") and color_text.is_valid_html_color():
                portrait_color = Color(color_text)
        var box := PanelContainer.new()
        box.position = Vector2(1020.0, 380.0)
        box.custom_minimum_size = Vector2(190.0, 250.0)
        box.add_theme_stylebox_override("panel", _portrait_style())
        var inner := VBoxContainer.new()
        inner.alignment = BoxContainer.ALIGNMENT_CENTER
        inner.add_theme_constant_override("separation", 6)
        box.add_child(inner)
        var texture := Assets.load_tex(String(raw.get("portrait_path", "")))
        var face: Control = null
        if texture != null:
                var rect := TextureRect.new()
                rect.texture = texture
                rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
                rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
                rect.custom_minimum_size = Vector2(160.0, 190.0)
                face = rect
        else:
                var placeholder := ColorRect.new()
                placeholder.color = portrait_color
                placeholder.custom_minimum_size = Vector2(160.0, 190.0)
                face = placeholder
        inner.add_child(face)
        var name_label := Assets.make_label(Loc.d("characters", "vivien", "display_name", "Vivien"), 15)
        name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        name_label.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
        inner.add_child(name_label)
        add_child(box)


func _portrait_style() -> StyleBoxFlat:
        var style := StyleBoxFlat.new()
        style.bg_color = Color(0.04, 0.05, 0.08, 0.9)
        style.border_color = Color(0.62, 0.55, 0.35, 0.8)
        style.set_border_width_all(2)
        style.set_corner_radius_all(6)
        style.content_margin_left = 10.0
        style.content_margin_right = 10.0
        style.content_margin_top = 10.0
        style.content_margin_bottom = 10.0
        return style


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
