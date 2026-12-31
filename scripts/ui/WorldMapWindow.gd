# WorldMapWindow — карта мира (Alt+W, мануал p.8): обе локации на своих
# map_position (0..1), текущая — ЖЁЛТАЯ руна; открытые — видны, закрытые —
# серые. ModalStack-модал, layer=40 (ярус OptionsWindow).
#
# РЕШЕНИЕ P5 (изменено P13 BLOCK 2 — fast travel): клик по ПОСЕЩЁННОЙ и не
# текущей локации — подтверждение «Путешествовать в <name>? 4 часа в пути»
# [Да/Нет] -> LocationManager.fast_travel (современное улучшение, мануал:
# «new locations gradually appear» — в оригинале перехода с карты не было).
# Не посещённая — «Не исследовано»; текущая — «Вы здесь»; в бою/при другом
# модальном окне fast_travel заблокирован (LocationManager.can_fast_travel).
# Tooltip при наведении — display_name + description внизу окна.
class_name WorldMapWindow
extends CanvasLayer

signal closed

const MAP_SIZE: Vector2 = Vector2(600.0, 400.0)

var _map_control: Control
var _info_label: Label
var _font: Font
var _hover_id: String = ""
# P13 BLOCK 2: панель подтверждения fast travel.
var _travel_panel: PanelContainer
var _travel_label: Label
var _travel_target: String = ""


func _ready() -> void:
        layer = 40
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        _build_ui()
        _font = ThemeDB.fallback_font
        BlackBox.log("worldmap.open", {"location": Game.current_location})


func _unhandled_input(event: InputEvent) -> void:
        if not event.is_action_pressed("pause") and not event.is_action_pressed("world_map"):
                return
        if ModalStack.top() != self:
                return
        get_viewport().set_input_as_handled()
        _close()


func _close() -> void:
        BlackBox.log("worldmap.close", {})
        closed.emit()
        ModalStack.pop()
        if not ModalStack.is_any_open():
                Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _build_ui() -> void:
        var dim := ColorRect.new()
        dim.color = Color(0.0, 0.0, 0.0, 0.55)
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

        var column := VBoxContainer.new()
        column.add_theme_constant_override("separation", 8)
        panel.add_child(column)

        var title := Assets.make_label(Loc.t("World Map"), 24)
        title.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
        column.add_child(title)

        _map_control = Control.new()
        _map_control.custom_minimum_size = MAP_SIZE
        _map_control.mouse_filter = Control.MOUSE_FILTER_STOP
        _map_control.draw.connect(_redraw_map)
        _map_control.gui_input.connect(_on_map_gui_input)
        var map_bg := StyleBoxFlat.new()
        map_bg.bg_color = Color(0.03, 0.06, 0.05, 0.95)
        map_bg.border_color = Color(0.35, 0.35, 0.35)
        map_bg.set_border_width_all(1)
        _map_control.add_theme_stylebox_override("panel", map_bg)
        column.add_child(_map_control)

        # Tooltip/информация по наведению/клику.
        _info_label = Assets.make_label(_default_hint(), 14)
        _info_label.custom_minimum_size = Vector2(MAP_SIZE.x, 44.0)
        _info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        _info_label.add_theme_color_override("font_color", Color(0.75, 0.75, 0.7))
        column.add_child(_info_label)

        # P13 BLOCK 2: панель подтверждения путешествия (скрыта по умолчанию).
        _build_travel_panel(column)


func _panel_style() -> StyleBoxFlat:
        var style := StyleBoxFlat.new()
        style.bg_color = Color(0.05, 0.08, 0.09, 0.96)
        style.border_color = Color(0.62, 0.55, 0.35)
        style.set_border_width_all(2)
        style.set_corner_radius_all(6)
        style.content_margin_left = 12.0
        style.content_margin_right = 12.0
        style.content_margin_top = 8.0
        style.content_margin_bottom = 8.0
        return style


func _default_hint() -> String:
        return Loc.t("Hover — info, click a visited location to travel (the yellow rune marks your location). Esc — close.")


## P13 BLOCK 2: панель «Путешествовать в <name>? 4 часа в пути. [Да/Нет]».
func _build_travel_panel(parent: Control) -> void:
        _travel_panel = PanelContainer.new()
        _travel_panel.visible = false
        _travel_panel.add_theme_stylebox_override("panel", _panel_style())
        var box := VBoxContainer.new()
        box.add_theme_constant_override("separation", 8)
        _travel_panel.add_child(box)
        _travel_label = Assets.make_label("", 15)
        box.add_child(_travel_label)
        var buttons := HBoxContainer.new()
        buttons.alignment = BoxContainer.ALIGNMENT_END
        buttons.add_theme_constant_override("separation", 10)
        box.add_child(buttons)
        var yes_btn := Button.new()
        yes_btn.text = Loc.t("Yes")
        yes_btn.custom_minimum_size = Vector2(120.0, 34.0)
        yes_btn.pressed.connect(_on_travel_yes)
        buttons.add_child(yes_btn)
        var no_btn := Button.new()
        no_btn.text = Loc.t("No")
        no_btn.custom_minimum_size = Vector2(120.0, 34.0)
        no_btn.pressed.connect(_on_travel_no)
        buttons.add_child(no_btn)
        parent.add_child(_travel_panel)


# ---------- Схема мира ----------

func _map_to_world(map_position: Vector2) -> Vector2:
        # map_position 0..1 -> координата контрола (отступ 40px по краям).
        var inner := MAP_SIZE - Vector2(80.0, 80.0)
        return Vector2(40.0, 40.0) + Vector2(map_position.x, map_position.y) * inner


func _redraw_map() -> void:
        _map_control.draw_rect(Rect2(Vector2.ZERO, MAP_SIZE), Color(0.03, 0.06, 0.05, 0.95))
        var locations: Dictionary = DB.get_table("locations")
        _hover_id = _hover_location(_map_control.get_local_mouse_position())
        for id in locations:
                var raw: Dictionary = locations[id]
                var map_position := LocationData._vec2(raw.get("map_position", [0.5, 0.5]))
                var pos := _map_to_world(map_position)
                var unlocked := LocationManager.is_unlocked(String(id))
                var is_current := String(id) == Game.current_location
                if is_current:
                        _draw_rune(pos, Color(0.95, 0.8, 0.2))
                elif unlocked:
                        _draw_rune(pos, Color(0.7, 0.72, 0.7))
                else:
                        _draw_rune(pos, Color(0.35, 0.37, 0.37))
                var label_color := Color(0.95, 0.85, 0.5) if is_current else Color(0.8, 0.8, 0.8)
                if not unlocked:
                        label_color = Color(0.45, 0.45, 0.45)
                _map_control.draw_string(_font, pos + Vector2(-85.0, -14.0), Loc.d("locations", String(id),
                                "display_name", String(raw.get("display_name", id))),
                                HORIZONTAL_ALIGNMENT_CENTER, 170, 14, label_color)


## Жёлтая руна-звезда (плейсхолдер «текущая локация», мануал p.8).
func _draw_rune(pos: Vector2, color: Color) -> void:
        var points := PackedVector2Array()
        for i in range(8):
                var angle := PI * 2.0 * float(i) / 8.0 - PI * 0.5
                var radius := 12.0 if i % 2 == 0 else 5.0
                points.append(pos + Vector2(sin(angle), -cos(angle)) * radius)
        _map_control.draw_colored_polygon(points, color)


func _hover_location(mouse_pos: Vector2) -> String:
        var locations: Dictionary = DB.get_table("locations")
        for id in locations:
                var raw: Dictionary = locations[id]
                var pos := _map_to_world(LocationData._vec2(raw.get("map_position", [0.5, 0.5])))
                if pos.distance_to(mouse_pos) <= 24.0:
                        return String(id)
        return ""


func _process(_delta: float) -> void:
        if _map_control == null:
                return
        # Tooltip при наведении: name + description + статус fast travel.
        if _hover_id.is_empty():
                _info_label.text = _default_hint()
        else:
                var raw: Dictionary = DB.get_location(_hover_id)
                var name := Loc.d("locations", _hover_id, "display_name", String(raw.get("display_name", _hover_id)))
                var desc := Loc.d("locations", _hover_id, "description", String(raw.get("description", "")))
                if String(_hover_id) == Game.current_location:
                        _info_label.text = "%s — %s (%s)" % [name, desc, Loc.t("You are here")]
                elif not LocationManager.is_visited(String(_hover_id)):
                        _info_label.text = "%s — %s (%s)" % [name, desc, Loc.t("Not explored")]
                else:
                        _info_label.text = "%s — %s" % [name, desc]
        _map_control.queue_redraw()


func _on_map_gui_input(event: InputEvent) -> void:
        var mb := event as InputEventMouseButton
        if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
                return
        var clicked := _hover_location(mb.position)
        if clicked.is_empty():
                return
        # P13 BLOCK 2: посещённая и не текущая — подтверждение путешествия;
        # остальное — информационный tooltip (решение P5 в части закрытых локаций).
        var check := LocationManager.can_fast_travel(clicked, self)
        var raw: Dictionary = DB.get_location(clicked)
        var name := Loc.d("locations", clicked, "display_name", String(raw.get("display_name", clicked)))
        var desc := Loc.d("locations", clicked, "description", String(raw.get("description", "")))
        if bool(check.get("ok", false)):
                _travel_target = clicked
                _travel_label.text = "%s %s? %s" % [
                        Loc.t("Travel to"), name, Loc.t("4 hours in travel")]
                _travel_panel.visible = true
                _info_label.text = ""
        else:
                _travel_panel.visible = false
                _travel_target = ""
                var reason := String(check.get("reason", ""))
                match reason:
                        "already_here":
                                _info_label.text = "%s — %s (%s)" % [name, desc, Loc.t("You are here")]
                        "not_visited":
                                _info_label.text = "%s — %s (%s)" % [name, desc, Loc.t("Not explored")]
                        "in_battle":
                                _info_label.text = Loc.t("Cannot travel during battle.")
                        "modal_open":
                                _info_label.text = Loc.t("Cannot travel while another window is open.")
                        _:
                                # not_unlocked/unknown — прежнее информационное поведение P5.
                                _info_label.text = Loc.t("%s — %s (travel through exits in the world)") % [name, desc]
        BlackBox.log("worldmap.click", {"id": clicked, "unlocked": LocationManager.is_unlocked(clicked),
                        "visited": LocationManager.is_visited(clicked)})


## P13 BLOCK 2: «Да» — fast_travel (self как ignore_modal), закрыть карту;
## enter_location строит новую локацию и делает автосейв (мануал p.7).
func _on_travel_yes() -> void:
        var target := _travel_target
        _travel_panel.visible = false
        _travel_target = ""
        if target.is_empty():
                return
        if LocationManager.fast_travel(target, self):
                BlackBox.log("worldmap.travel", {"to": target})
                _close()
        else:
                _info_label.text = Loc.t("Cannot travel during battle.")


func _on_travel_no() -> void:
        _travel_panel.visible = false
        _travel_target = ""
        _info_label.text = _default_hint()
