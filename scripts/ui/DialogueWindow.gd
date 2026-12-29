# DialogueWindow — диалог NPC (P5; P8: ВЕТВЛЕНИЯ через DialogueManager).
# Два режима:
#   use_manager == false (legacy, тесты/скриншоты со статичным диалогом):
#     текст из dialogues.json по dialogue_id (DB.get_dialogue); отсутствующий
#     id — fallback «Hello, I am <name>.» (правило 5).
#   use_manager == true (мир через WorldRoot._open_dialogue_window):
#     DialogueManager выбрал entry по entry_conditions (квесты/флаги/сумка),
#     окно показывает текст текущего узла + кнопки ОПЦИЙ (фильтр условий);
#     выбор опции -> DialogueManager.choose_option -> новый узел или закрытие.
# ModalStack-модал layer=41 (над мировыми окнами 40, под SaveLoad 45).
# P7: если у NPC есть trader_id (traders.json) — кнопки действий:
#   Trade   -> TradeWindow (trader_elena)
#   Alchemy -> AlchemyWindow (alchemist_mira: у неё станок)
#   Learn   -> LearnSpellWindow (magister_orlof: покупка заклинаний)
# Подокна пушатся ПОВЕРХ диалога (как Equipment поверх Stats) — Esc закрывает
# подокно и возвращает диалог.
class_name DialogueWindow
extends CanvasLayer

signal closed

const LAYER: int = 41

var npc_display_name: String = ""
var dialogue_id: String = ""
var trader_id: String = ""          # P7: id из traders.json (пусто — NPC без торговли)
var use_manager: bool = false       # P8: режим ветвлений (DialogueManager)

var _text_label: Label
var _options_box: VBoxContainer = null


func _ready() -> void:
        layer = LAYER
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        _build_ui()
        BlackBox.log("dialogue.open", {"npc": npc_display_name, "id": dialogue_id})


func _unhandled_input(event: InputEvent) -> void:
        if not event.is_action_pressed("pause"):
                return
        if ModalStack.top() != self:
                return
        get_viewport().set_input_as_handled()
        _close()


func _close() -> void:
        BlackBox.log("dialogue.close", {"npc": npc_display_name})
        if use_manager:
                DialogueManager.close_dialogue()
        closed.emit()
        ModalStack.pop()
        if not ModalStack.is_any_open():
                Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _build_ui() -> void:
        var dim := ColorRect.new()
        dim.color = Color(0.0, 0.0, 0.0, 0.45)
        dim.set_anchors_preset(Control.PRESET_FULL_RECT)
        dim.mouse_filter = Control.MOUSE_FILTER_STOP
        add_child(dim)

        var center := CenterContainer.new()
        center.set_anchors_preset(Control.PRESET_FULL_RECT)
        center.mouse_filter = Control.MOUSE_FILTER_IGNORE
        add_child(center)

        var panel := PanelContainer.new()
        panel.custom_minimum_size = Vector2(560.0, 0.0)
        panel.mouse_filter = Control.MOUSE_FILTER_STOP
        panel.add_theme_stylebox_override("panel", _panel_style())
        center.add_child(panel)

        var column := VBoxContainer.new()
        column.add_theme_constant_override("separation", 12)
        panel.add_child(column)

        var name_label := Assets.make_label(npc_display_name, 28)
        name_label.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
        column.add_child(name_label)

        _text_label = Assets.make_label(_node_text(), 17)
        _text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        _text_label.custom_minimum_size = Vector2(520.0, 0.0)
        column.add_child(_text_label)

        # P8: опции ветвления (кнопки-строки) — между текстом и рядом кнопок.
        if use_manager:
                _options_box = VBoxContainer.new()
                _options_box.add_theme_constant_override("separation", 6)
                column.add_child(_options_box)

        var close_button := Button.new()
        close_button.text = Loc.t("Close")
        close_button.custom_minimum_size = Vector2(160.0, 38.0)
        close_button.pressed.connect(_close)
        var row := HBoxContainer.new()
        row.alignment = BoxContainer.ALIGNMENT_END
        row.add_theme_constant_override("separation", 8)
        # P7: кнопки торговца/мастера СЛЕВА от Close (единственный источник правды —
        # traders.json: magister_orlof учит, alchemist_mira варит, trader_elena торгует).
        var trader: Dictionary = DB.get_table("traders").get(trader_id, {})
        if not trader.is_empty():
                if trader_id == "magister_orlof":
                        var learn_btn := Button.new()
                        learn_btn.text = Loc.t("Learn")
                        learn_btn.custom_minimum_size = Vector2(130.0, 38.0)
                        learn_btn.pressed.connect(_on_learn_pressed)
                        row.add_child(learn_btn)
                elif trader_id == "alchemist_mira":
                        var alchemy_btn := Button.new()
                        alchemy_btn.text = Loc.t("Alchemy")
                        alchemy_btn.custom_minimum_size = Vector2(130.0, 38.0)
                        alchemy_btn.pressed.connect(_on_alchemy_pressed)
                        row.add_child(alchemy_btn)
                var trade_btn := Button.new()
                trade_btn.text = Loc.t("Trade")
                trade_btn.custom_minimum_size = Vector2(130.0, 38.0)
                # Orlof не торгует предметами (items_buy пуст) — Trade только у остальных.
                trade_btn.visible = not (trader.get("items_buy", []) as Array).is_empty() \
                                or not (trader.get("buys_types", []) as Array).is_empty()
                trade_btn.pressed.connect(_on_trade_pressed)
                row.add_child(trade_btn)
        row.add_child(close_button)
        column.add_child(row)

        if _options_box != null:
                _refresh_options()


# ---------- P8: ветвления (режим use_manager) ----------

## Текст текущего узла (manager) или приветствие (legacy).
func _node_text() -> String:
        if use_manager and DialogueManager.is_active():
                var node := DialogueManager.get_current_node()
                if not node.is_empty():
                        return Loc.dd(dialogue_id, DialogueManager.current_node_id, String(node.get("text", "")))
        var dialogue: Dictionary = DB.get_dialogue(dialogue_id)
        if not dialogue.is_empty():
                return Loc.dd(dialogue_id, "start", String(dialogue.get("text", "")))
        return Loc.t("Hello, I am %s.") % npc_display_name


## Перестроить кнопки опций по get_visible_options() (фильтр условий).
func _refresh_options() -> void:
        if _options_box == null:
                return
        for child in _options_box.get_children():
                child.queue_free()
        var options := DialogueManager.get_visible_options()
        for i in range(options.size()):
                var option_text := Loc.do_(dialogue_id, DialogueManager.current_node_id, i,
                                String(options[i].get("text", "Next")))
                var btn := Button.new()
                btn.text = "> %s" % option_text
                btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
                btn.custom_minimum_size = Vector2(520.0, 34.0)
                btn.pressed.connect(_on_option_pressed.bind(i))
                _options_box.add_child(btn)


func _on_option_pressed(index: int) -> void:
        var next_id := DialogueManager.choose_option(index)
        if next_id == "__close__":
                _close()
                return
        # Новый узел: текст + опции обновляются (окно остаётся открытым).
        _text_label.text = _node_text()
        _refresh_options()


# ---------- P7: подокна торговли/алхимии/обучения ----------

func _on_trade_pressed() -> void:
        _open_subwindow("res://scripts/ui/TradeWindow.gd", trader_id)


func _on_alchemy_pressed() -> void:
        _open_subwindow("res://scripts/ui/AlchemyWindow.gd", "")


func _on_learn_pressed() -> void:
        _open_subwindow("res://scripts/ui/LearnSpellWindow.gd", trader_id)


## Подокно пушится поверх диалога (владелец — этот CanvasLayer, как Equipment
## поверх StatsWindow): Esc закрывает верхнее, диалог остаётся под ним.
func _open_subwindow(script_path: String, window_trader_id: String) -> void:
        var window: Node = (load(script_path) as GDScript).new()
        if not window_trader_id.is_empty() and "trader_id" in window:
                window.trader_id = window_trader_id
        add_child(window)
        ModalStack.push(window)


func _panel_style() -> StyleBoxFlat:
        var style := StyleBoxFlat.new()
        style.bg_color = Color(0.05, 0.08, 0.09, 0.96)
        style.border_color = Color(0.62, 0.55, 0.35)
        style.set_border_width_all(2)
        style.set_corner_radius_all(6)
        style.content_margin_left = 18.0
        style.content_margin_right = 18.0
        style.content_margin_top = 14.0
        style.content_margin_bottom = 14.0
        return style
