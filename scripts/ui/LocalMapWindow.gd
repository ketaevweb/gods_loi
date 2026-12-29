# LocalMapWindow — локальная карта (Alt+M, мануал p.8): схема локации, метка
# игрока, тумблер Traders/Persons, заметки ЛКМ. ModalStack-модал, layer=40
# (уровень OptionsWindow — «мировые» окна одного яруса;решение P5).
#
# РЕШЕНИЕ P5 — 2D-СХЕМА на Control._draw, НЕ SubViewport с ортокамерой:
# (1) детерминированная вёрстка без пересборки 3D-сцены в окне;
# (2) заметки/клики — обычный gui_input по плоскому контролю;
# (3) под gl_compatibility/Xvfb SubViewport-ортокамера — лишний риск чёрного
#     кадра (см. Р1). 3D-миникарта — полировка P9, если понадобится.
#
# Заметки: Game.world_flags["local_map_notes"][location_id] =
#   [{pos: [x, z], text: String}] — едут в сейв вместе с world_flags.
class_name LocalMapWindow
extends CanvasLayer

signal closed

const MAP_SIZE: Vector2 = Vector2(520.0, 520.0)
const WORLD_EXTENT: float = 64.0   # мировые координаты локации ±32 м
const ANIMAL_DOT_COLOR: Color = Color(0.6, 0.75, 0.6)

var _map_control: Control
var _note_popup: PanelContainer = null
var _note_edit: LineEdit = null
var _note_world_pos: Vector2 = Vector2.ZERO
var _hover_note_text: String = ""
var _font: Font
var _show_persons: bool = true


func _ready() -> void:
        layer = 40
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        _build_ui()
        _font = ThemeDB.fallback_font
        BlackBox.log("localmap.open", {"location": Game.current_location})


func _unhandled_input(event: InputEvent) -> void:
        if not event.is_action_pressed("pause") and not event.is_action_pressed("local_map"):
                return
        if ModalStack.top() != self:
                return
        get_viewport().set_input_as_handled()
        _close()


func _close() -> void:
        BlackBox.log("localmap.close", {})
        closed.emit()
        ModalStack.pop()
        if not ModalStack.is_any_open():
                Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ---------- Построение ----------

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

        var title := Assets.make_label(Loc.t("Local Map — %s") % _location_display_name(), 24)
        title.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
        column.add_child(title)

        _map_control = Control.new()
        _map_control.custom_minimum_size = MAP_SIZE
        _map_control.mouse_filter = Control.MOUSE_FILTER_STOP
        _map_control.draw.connect(_redraw_map)
        _map_control.gui_input.connect(_on_map_gui_input)
        var map_bg := StyleBoxFlat.new()
        map_bg.bg_color = Color(0.02, 0.05, 0.04, 0.95)
        map_bg.border_color = Color(0.35, 0.35, 0.35)
        map_bg.set_border_width_all(1)
        _map_control.add_theme_stylebox_override("panel", map_bg)
        column.add_child(_map_control)

        var row := HBoxContainer.new()
        row.add_theme_constant_override("separation", 10)
        column.add_child(row)

        var toggle := Button.new()
        toggle.text = Loc.t("Traders/Persons")
        toggle.custom_minimum_size = Vector2(180.0, 34.0)
        toggle.pressed.connect(_on_toggle_persons)
        row.add_child(toggle)

        _hover_note_text = Loc.t("LMB — add note, Esc — close")
        var hint := Assets.make_label(_hover_note_text, 14)
        hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        hint.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
        row.add_child(hint)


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


# ---------- Координаты ----------

func _location_display_name() -> String:
        var scene := LocationManager.current_scene
        if scene != null and scene.location_data != null:
                return scene.location_data.loc_name()
        return Game.current_location


func _world_to_map(world_xz: Vector2) -> Vector2:
        var center := MAP_SIZE * 0.5
        var scale := MAP_SIZE.x / (WORLD_EXTENT * 2.0)
        return center + world_xz * scale


func _map_to_world(map_pos: Vector2) -> Vector2:
        var center := MAP_SIZE * 0.5
        var scale := MAP_SIZE.x / (WORLD_EXTENT * 2.0)
        return (map_pos - center) / scale


# ---------- Рисование схемы ----------

func _redraw_map() -> void:
        _map_control.draw_rect(Rect2(Vector2.ZERO, MAP_SIZE), Color(0.02, 0.05, 0.04, 0.95))
        var scene := LocationManager.current_scene
        if scene == null or scene.location_data == null:
                _map_control.draw_string(_font, Vector2(20.0, 40.0), "Нет активной локации",
                                HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.8, 0.6, 0.6))
                return
        var data := scene.location_data
        for landmark in data.landmarks:
                _draw_landmark(landmark)
        for exit_def in data.exits:
                var pos := LocationData._vec3(exit_def.get("position", [0, 0, 0]))
                _draw_exit_marker(Vector2(pos.x, pos.z), Loc.t(String(exit_def.get("label", ""))))
        if _show_persons:
                for npc_def in data.npcs:
                        var pos := LocationData._vec3(npc_def.get("position", [0, 0, 0]))
                        _draw_person_marker(Vector2(pos.x, pos.z),
                                        Loc.d("npcs", String(npc_def.get("id", "?")), "display_name",
                                                        String(npc_def.get("display_name", String(npc_def.get("id", "?"))))))
        # Животные — зелёные точки (живые позиции из сцены).
        for animal in scene.animals:
                if is_instance_valid(animal):
                        var pos := animal.global_position
                        _map_control.draw_circle(_world_to_map(Vector2(pos.x, pos.z)), 3.0, ANIMAL_DOT_COLOR)
        _draw_notes()
        _draw_quest_marker()
        _draw_player_marker()


func _draw_landmark(landmark: Dictionary) -> void:
        var pos := LocationData._vec3(landmark.get("position", [0, 0, 0]))
        var scale_v := CastleBuilder._scale3(landmark)
        var type := String(landmark.get("type", ""))
        var map_pos := _world_to_map(Vector2(pos.x, pos.z))
        var color := Color(0.45, 0.45, 0.45)
        match type:
                "floor":
                        return  # фон уже нарисован
                "wall", "keep":
                        color = Color(0.62, 0.6, 0.55)
                "tower":
                        color = Color(0.55, 0.53, 0.5)
                "gate":
                        color = Color(0.5, 0.38, 0.24)
                "tree":
                        color = Color(0.2, 0.4, 0.18)
                "rock":
                        color = Color(0.5, 0.5, 0.48)
                "path":
                        color = Color(0.52, 0.42, 0.3)
                "stream":
                        color = Color(0.35, 0.55, 0.75)
                "lamp":
                        color = Color(0.9, 0.8, 0.45)
                "banner":
                        color = Color(0.7, 0.15, 0.12)
                _:
                        color = Color(0.45, 0.45, 0.45)
        if type == "tree" or type == "lamp":
                _map_control.draw_circle(map_pos, 4.0, color)
        elif type == "path" or type == "stream":
                var rect := Rect2(map_pos - Vector2(scale_v.x, scale_v.z) * 0.5 * (MAP_SIZE.x / (WORLD_EXTENT * 2.0)),
                                Vector2(scale_v.x, scale_v.z) * (MAP_SIZE.x / (WORLD_EXTENT * 2.0)))
                _map_control.draw_rect(rect, color)
        else:
                var rect := Rect2(map_pos - Vector2(scale_v.x, scale_v.z) * 0.5 * (MAP_SIZE.x / (WORLD_EXTENT * 2.0)),
                                Vector2(maxf(scale_v.x, 1.0), maxf(scale_v.z, 1.0)) * (MAP_SIZE.x / (WORLD_EXTENT * 2.0)))
                _map_control.draw_rect(rect, color)


func _draw_exit_marker(world_xz: Vector2, label: String) -> void:
        var map_pos := _world_to_map(world_xz)
        _map_control.draw_circle(map_pos, 7.0, Color(0.9, 0.75, 0.3))
        _map_control.draw_arc(map_pos, 10.0, 0.0, TAU, 24, Color(0.95, 0.85, 0.5), 1.5)
        if not label.is_empty():
                _map_control.draw_string(_font, map_pos + Vector2(-30.0, 24.0), label,
                                HORIZONTAL_ALIGNMENT_CENTER, 60, 12, Color(0.95, 0.85, 0.5))


func _draw_person_marker(world_xz: Vector2, label: String) -> void:
        var map_pos := _world_to_map(world_xz)
        _map_control.draw_circle(map_pos, 5.0, Color(0.5, 0.7, 0.95))
        _map_control.draw_string(_font, map_pos + Vector2(8.0, 4.0), label,
                        HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.75, 0.85, 0.95))


func _draw_player_marker() -> void:
        var scene := LocationManager.current_scene
        if scene == null or scene.player == null:
                return
        var pos := scene.player.global_position
        var map_pos := _world_to_map(Vector2(pos.x, pos.z))
        # Треугольник по направлению взгляда (heading = -yaw).
        var heading := wrapf(-_player_yaw(), -PI, PI)
        var dir := Vector2(sin(heading), cos(heading))  # map: up = север (-Z)
        var p1 := map_pos + dir * 9.0
        var p2 := map_pos - dir * 5.0 + dir.orthogonal() * 6.0
        var p3 := map_pos - dir * 5.0 - dir.orthogonal() * 6.0
        _map_control.draw_colored_polygon(PackedVector2Array([p1, p2, p3]), Color(0.95, 0.9, 0.55))


func _draw_notes() -> void:
        for note in _notes():
                var pos := Vector2(float(note.get("pos", [0, 0])[0]), float(note.get("pos", [0, 0])[1]))
                var map_pos := _world_to_map(pos)
                _map_control.draw_circle(map_pos, 4.0, Color(0.9, 0.85, 0.4))
                _map_control.draw_string(_font, map_pos + Vector2(7.0, -7.0), String(note.get("text", "?")),
                                HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.9, 0.85, 0.4))


## P8: маркер цели активного квеста на карте (жёлтое кольцо + подпись «!»),
## если цель в текущей локации (QuestManager.compass_target_position).
func _draw_quest_marker() -> void:
        var target: Variant = QuestManager.compass_target_position()
        if target == null or not (target is Vector3):
                return
        var world_pos: Vector3 = target
        var map_pos := _world_to_map(Vector2(world_pos.x, world_pos.z))
        _map_control.draw_arc(map_pos, 9.0, 0.0, TAU, 24, Color(0.95, 0.8, 0.15), 2.0)
        _map_control.draw_arc(map_pos, 4.0, 0.0, TAU, 16, Color(0.95, 0.8, 0.15), 1.5)
        _map_control.draw_string(_font, map_pos + Vector2(9.0, -9.0), "quest",
                        HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.95, 0.8, 0.15))


func _player_yaw() -> float:
        var scene := LocationManager.current_scene
        if scene != null and scene.player != null:
                return scene.player.rotation.y
        return 0.0


# ---------- Заметки ----------

func _notes() -> Array:
        if not Game.world_flags.has("local_map_notes"):
                Game.world_flags["local_map_notes"] = {}
        var per_location: Dictionary = Game.world_flags["local_map_notes"]
        if not per_location.has(Game.current_location):
                per_location[Game.current_location] = []
        return per_location[Game.current_location]


func _add_note(world_xz: Vector2, text: String) -> void:
        if text.is_empty():
                return
        var list: Array = _notes()
        list.append({"pos": [world_xz.x, world_xz.y], "text": text})
        BlackBox.log("map.note_add", {"location": Game.current_location, "text": text})
        _map_control.queue_redraw()


func _on_toggle_persons() -> void:
        _show_persons = not _show_persons
        _map_control.queue_redraw()


func _on_map_gui_input(event: InputEvent) -> void:
        var mb := event as InputEventMouseButton
        if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
                return
        if _note_popup != null:
                return
        # Клик только внутри карты.
        if not Rect2(Vector2.ZERO, MAP_SIZE).has_point(mb.position):
                return
        _note_world_pos = _map_to_world(mb.position)
        _open_note_popup(mb.position)


## Попап ввода заметки у точки клика (клампится в границы карты).
func _open_note_popup(at_map_pos: Vector2) -> void:
        _note_popup = PanelContainer.new()
        var style := StyleBoxFlat.new()
        style.bg_color = Color(0.08, 0.1, 0.12, 0.98)
        style.border_color = Color(0.62, 0.55, 0.35)
        style.set_border_width_all(1)
        _note_popup.add_theme_stylebox_override("panel", style)
        var box := VBoxContainer.new()
        _note_popup.add_child(box)
        var caption := Assets.make_label(Loc.t("Note text:"), 13)
        box.add_child(caption)
        _note_edit = LineEdit.new()
        _note_edit.custom_minimum_size = Vector2(180.0, 28.0)
        _note_edit.text_submitted.connect(_on_note_submitted)
        box.add_child(_note_edit)
        # В координатах окна: карта начинается после заголовка — берём глобальную
        # позицию клика и клампим в экран.
        var vp_size := get_viewport().get_visible_rect().size
        var popup_pos := get_viewport().get_mouse_position() + Vector2(10.0, 10.0)
        popup_pos.x = clampf(popup_pos.x, 4.0, vp_size.x - 200.0)
        popup_pos.y = clampf(popup_pos.y, 4.0, vp_size.y - 90.0)
        _note_popup.position = popup_pos
        add_child(_note_popup)
        _note_edit.grab_focus()


func _on_note_submitted(text: String) -> void:
        _add_note(_note_world_pos, text.strip_edges())
        _close_note_popup()


func _close_note_popup() -> void:
        if _note_popup != null and is_instance_valid(_note_popup):
                _note_popup.queue_free()
        _note_popup = null
        _note_edit = null
