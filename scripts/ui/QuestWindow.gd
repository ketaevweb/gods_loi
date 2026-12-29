# QuestWindow — журнал квестов (P8, мануал стр. 8: ALT+Q — Quests; «quests in
# progress will tell you exactly what to do»). ModalStack-модал layer=43.
# Вёрстка: заголовок «Quests», вкладки-тумблеры «In Progress» / «Completed»
# (две кнопки, НЕ TabContainer — решение P7 про плейсхолдер-тему), список
# активных квестов: display_name + описание ТЕКУЩЕЙ стадии («что делать») +
# objectives с прогрессом «Kill rat 3/5»; завершённые: имя + дата.
# Обновление: Events.quest_updated + Events.game_loaded.
class_name QuestWindow
extends CanvasLayer

signal closed

const LAYER: int = 43

var _title_label: Label
var _list_box: VBoxContainer
var _result_label: Label
var _in_progress_btn: Button
var _completed_btn: Button
var _show_completed: bool = false


func _ready() -> void:
        layer = LAYER
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        _build_ui()
        _refresh()
        Events.quest_updated.connect(_on_quest_updated)
        Events.game_loaded.connect(_refresh)


func _unhandled_input(event: InputEvent) -> void:
        if not event.is_action_pressed("pause") and not event.is_action_pressed("quests"):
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


# ---------- UI ----------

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
        panel.custom_minimum_size = Vector2(640.0, 0.0)
        panel.mouse_filter = Control.MOUSE_FILTER_STOP
        panel.add_theme_stylebox_override("panel", _panel_style())
        center.add_child(panel)

        var margin := MarginContainer.new()
        margin.add_theme_constant_override("margin_left", 16)
        margin.add_theme_constant_override("margin_right", 16)
        margin.add_theme_constant_override("margin_top", 10)
        margin.add_theme_constant_override("margin_bottom", 10)
        panel.add_child(margin)

        var column := VBoxContainer.new()
        column.add_theme_constant_override("separation", 8)
        margin.add_child(column)

        _title_label = Assets.make_label(Loc.t("Quests"), 24)
        _title_label.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
        column.add_child(_title_label)

        # Вкладки-тумблеры (как Buy/Sell в TradeWindow — решение P7.8).
        var tabs := HBoxContainer.new()
        tabs.add_theme_constant_override("separation", 10)
        _in_progress_btn = Button.new()
        _in_progress_btn.text = Loc.t("In Progress")
        _in_progress_btn.custom_minimum_size = Vector2(170.0, 34.0)
        _in_progress_btn.pressed.connect(_on_tab_pressed.bind(false))
        tabs.add_child(_in_progress_btn)
        _completed_btn = Button.new()
        _completed_btn.text = Loc.t("Completed")
        _completed_btn.custom_minimum_size = Vector2(170.0, 34.0)
        _completed_btn.pressed.connect(_on_tab_pressed.bind(true))
        tabs.add_child(_completed_btn)
        column.add_child(tabs)

        var scroll := ScrollContainer.new()
        scroll.custom_minimum_size = Vector2(608.0, 320.0)
        column.add_child(scroll)
        _list_box = VBoxContainer.new()
        _list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        _list_box.add_theme_constant_override("separation", 10)
        scroll.add_child(_list_box)

        _result_label = Assets.make_label("", 14)
        _result_label.add_theme_color_override("font_color", Color(0.75, 0.78, 0.85))
        column.add_child(_result_label)

        var close_row := HBoxContainer.new()
        close_row.alignment = BoxContainer.ALIGNMENT_END
        var close_btn := Button.new()
        close_btn.text = Loc.t("Close (Esc)")
        close_btn.custom_minimum_size = Vector2(150.0, 36.0)
        close_btn.pressed.connect(close)
        close_row.add_child(close_btn)
        column.add_child(close_row)


func _panel_style() -> StyleBoxFlat:
        var style := StyleBoxFlat.new()
        style.bg_color = Color(0.05, 0.08, 0.09, 0.96)
        style.border_color = Color(0.62, 0.55, 0.35)
        style.set_border_width_all(2)
        style.set_corner_radius_all(6)
        style.content_margin_left = 8.0
        style.content_margin_right = 8.0
        style.content_margin_top = 6.0
        style.content_margin_bottom = 6.0
        return style


func _on_tab_pressed(show_completed: bool) -> void:
        _show_completed = show_completed
        _refresh()


func _on_quest_updated(_quest_id: String) -> void:
        _refresh()


# ---------- Данные ----------

func _refresh() -> void:
        _in_progress_btn.modulate = Color(1, 1, 1) if not _show_completed else Color(0.6, 0.6, 0.6)
        _completed_btn.modulate = Color(1, 1, 1) if _show_completed else Color(0.6, 0.6, 0.6)
        for child in _list_box.get_children():
                child.queue_free()
        if _show_completed:
                var completed := QuestManager.get_completed_quests()
                if completed.is_empty():
                        _list_box.add_child(_empty_label(Loc.t("No completed quests yet.")))
                for quest in completed:
                        _list_box.add_child(_make_completed_row(quest))
                _result_label.text = Loc.t("%d completed.") % completed.size()
        else:
                var active := QuestManager.get_active_quests()
                if active.is_empty():
                        _list_box.add_child(_empty_label(Loc.t(
                                        "No quests in progress. Talk to the castle folk - work finds the willing.")))
                for quest in active:
                        _list_box.add_child(_make_active_row(quest))
                _result_label.text = Loc.t("%d in progress.") % active.size()


func _empty_label(text: String) -> Label:
        var label := Assets.make_label(text, 15)
        label.modulate = Color(0.7, 0.7, 0.72)
        return label


## Активный квест: имя (тип) + стадия «что делать» + objectives с прогрессом.
func _make_active_row(quest: Dictionary) -> Control:
        var box := VBoxContainer.new()
        box.add_theme_constant_override("separation", 2)
        var type_tag := "MAIN QUEST" if String(quest.get("type", "side")) == "main" else "Side quest"
        var name_label := Assets.make_label(Loc.t("%s  (%s)") % [
                        Loc.d("quests", String(quest.get("id", "?")), "display_name",
                                        String(quest.get("display_name", "?"))), Loc.t(type_tag)], 16)
        name_label.add_theme_color_override("font_color",
                        Color(0.95, 0.85, 0.5) if type_tag == "MAIN QUEST" else Color(0.85, 0.9, 0.95))
        box.add_child(name_label)
        var stage_label := Assets.make_label(Loc.d("quests", String(quest.get("id", "?")),
                        "stage_%d_description" % int(quest.get("stage_index", 0)),
                        String(quest.get("stage_text", ""))), 14)
        stage_label.modulate = Color(0.8, 0.82, 0.85)
        box.add_child(stage_label)
        for obj in quest.get("objectives", []):
                var line := _objective_text(obj)
                var obj_label := Assets.make_label("  - %s" % line, 14)
                var done := int(obj.get("current", 0)) >= int(obj.get("count", 1))
                obj_label.add_theme_color_override("font_color",
                                Color(0.55, 0.9, 0.55) if done else Color(0.75, 0.78, 0.85))
                box.add_child(obj_label)
        return box


## Человекочитаемая строка objective: «Kill rat: 3/5». P10: Loc.t + Loc.target_name.
func _objective_text(obj: Dictionary) -> String:
        var obj_type := String(obj.get("type", ""))
        var target := Loc.target_name(String(obj.get("target", "?")))
        var current := int(obj.get("current", 0))
        var count := int(obj.get("count", 1))
        match obj_type:
                "kill":
                        return Loc.t("Kill %s: %d/%d") % [target, current, count]
                "collect":
                        return Loc.t("Collect %s: %d/%d") % [target, current, count]
                "talk":
                        return Loc.t("Talk to %s: %d/%d") % [target, mini(current, count), count]
                "reach":
                        return Loc.t("Reach %s: %d/%d") % [target, current, count]
                "kill_and_collect":
                        return Loc.t("Defeat %s and take %s: %d/%d") % [
                                        target, Loc.target_name(String(obj.get("item", "item"))), current, count]
        return Loc.t("%s %d/%d") % [target, current, count]


## rat -> Rat; herb_bloodroot -> Bloodroot (для строк окна).
## P10: имя цели решает Loc.target_name (enemies/items/locations/npcs);
## _pretty остаётся fallback для неизвестных id.
func _pretty(id: String) -> String:
        if id.is_empty():
                return "?"
        var pretty := id.replace("_", " ")
        return pretty[0].to_upper() + pretty.substr(1)


## Завершённый квест: имя + дата завершения.
func _make_completed_row(quest: Dictionary) -> Control:
        var box := VBoxContainer.new()
        box.add_theme_constant_override("separation", 2)
        var name_label := Assets.make_label(Loc.d("quests", String(quest.get("id", "?")),
                        "display_name", String(quest.get("display_name", "?"))), 16)
        name_label.add_theme_color_override("font_color", Color(0.6, 0.9, 0.6))
        box.add_child(name_label)
        var date_label := Assets.make_label(Loc.t("Completed: %s") % String(quest.get("completed_at", "?")), 13)
        date_label.modulate = Color(0.6, 0.7, 0.6)
        box.add_child(date_label)
        return box
