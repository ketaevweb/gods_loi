# JournalWindow — журнал Вивьен (P8, мануал стр. 8: ALT+J — Journal; «Vivien
# records most of her dialogues»). ModalStack-модал layer=43.
# Хранилище: Game.world_flags["journal"] = [{timestamp, text, type}] — едет
# с сейвом (world_flags). Записи пишут: QuestManager (start/stage/complete),
# DialogueManager (флаг journal у entry/узла), level up, смена дня.
# Фильтр по типу — тумблеры All / Dialogue / Quests / Events (решение P8).
class_name JournalWindow
extends CanvasLayer

signal closed

const LAYER: int = 43

const TYPE_COLORS: Dictionary = {
        "dialogue": Color(0.65, 0.8, 0.95),
        "quest": Color(0.95, 0.85, 0.5),
        "event": Color(0.7, 0.85, 0.7),
        "note": Color(0.9, 0.75, 0.7),
}

var _list_box: VBoxContainer
var _result_label: Label
var _filter: String = "all"
var _filter_buttons: Array[Button] = []


func _ready() -> void:
        layer = LAYER
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        _build_ui()
        _refresh()
        Events.journal_updated.connect(_refresh)
        Events.quest_updated.connect(_on_quest_updated)
        Events.game_loaded.connect(_refresh)


func _unhandled_input(event: InputEvent) -> void:
        if not event.is_action_pressed("pause") and not event.is_action_pressed("journal"):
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

        var title := Assets.make_label(Loc.t("Journal"), 24)
        title.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
        column.add_child(title)

        var subtitle := Assets.make_label(Loc.t("Vivien records most of her dialogues."), 13)
        subtitle.modulate = Color(0.65, 0.68, 0.75)
        column.add_child(subtitle)

        # Фильтр по типу — кнопки-тумблеры (решение P7.8 против TabContainer).
        # P10: подписи локализуются, bind-значение остаётся каноническим ключом.
        const FILTER_LABELS: Dictionary = {
                "all": "All", "dialogue": "Dialogue", "quest": "Quest", "event": "Event",
        }
        var filters := HBoxContainer.new()
        filters.add_theme_constant_override("separation", 8)
        for filter_name in ["all", "dialogue", "quest", "event"]:
                var btn := Button.new()
                btn.text = Loc.t(String(FILTER_LABELS[filter_name]))
                btn.custom_minimum_size = Vector2(110.0, 30.0)
                btn.pressed.connect(_on_filter_pressed.bind(filter_name))
                filters.add_child(btn)
                _filter_buttons.append(btn)
        column.add_child(filters)

        var scroll := ScrollContainer.new()
        scroll.custom_minimum_size = Vector2(608.0, 320.0)
        column.add_child(scroll)
        _list_box = VBoxContainer.new()
        _list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        _list_box.add_theme_constant_override("separation", 4)
        scroll.add_child(_list_box)

        _result_label = Assets.make_label("", 13)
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


func _on_filter_pressed(filter_name: String) -> void:
        _filter = filter_name
        _refresh()


func _on_quest_updated(_quest_id: String) -> void:
        _refresh()


# ---------- Данные ----------

func _refresh() -> void:
        # P10: modulate по ПОЗИЦИИ кнопки (текст локализован — сравнение по нему хрупко).
        const FILTER_ORDER: Array[String] = ["all", "dialogue", "quest", "event"]
        for i in range(_filter_buttons.size()):
                var btn_filter := FILTER_ORDER[i] if i < FILTER_ORDER.size() else "all"
                _filter_buttons[i].modulate = Color(1, 1, 1) if btn_filter == _filter else Color(0.6, 0.6, 0.6)
        for child in _list_box.get_children():
                child.queue_free()
        var entries: Array = QuestManager.journal_entries()
        var shown := 0
        for entry in entries:
                if not (entry is Dictionary):
                        continue
                var entry_type := String(entry.get("type", "event"))
                if _filter != "all" and entry_type != _filter:
                        continue
                _list_box.add_child(_make_entry_row(entry, entry_type))
                shown += 1
        if shown == 0:
                var empty := Assets.make_label(
                                Loc.t("The journal is empty. Talk to the castle folk - Vivien writes down what matters."), 15)
                empty.modulate = Color(0.7, 0.7, 0.72)
                _list_box.add_child(empty)
        _result_label.text = Loc.t("%d of %d entries.") % [shown, entries.size()]


func _make_entry_row(entry: Dictionary, entry_type: String) -> Control:
        var row := VBoxContainer.new()
        row.add_theme_constant_override("separation", 1)
        var timestamp := String(entry.get("timestamp", Loc.t("Day ?, ??:??")))
        var time_label := Assets.make_label("[%s]  %s" % [timestamp, _type_tag(entry_type)], 12)
        time_label.add_theme_color_override("font_color",
                        TYPE_COLORS.get(entry_type, Color(0.7, 0.7, 0.7)))
        row.add_child(time_label)
        var text_label := Assets.make_label(String(entry.get("text", "")), 14)
        text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        text_label.custom_minimum_size = Vector2(580.0, 0.0)
        text_label.add_theme_color_override("font_color",
                        TYPE_COLORS.get(entry_type, Color(0.85, 0.85, 0.85)))
        row.add_child(text_label)
        return row


func _type_tag(entry_type: String) -> String:
        match entry_type:
                "dialogue":
                        return Loc.t("dialogue")
                "quest":
                        return Loc.t("quest")
                "event":
                        return Loc.t("event")
                "note":
                        return Loc.t("note")
        return entry_type
