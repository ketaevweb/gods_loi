# DialogueWindow — приветствие NPC (P5, мануал p.8: NPC на локации).
# Текст из res://data/dialogues.json по dialogue_id (DB.get_dialogue);
# отсутствующий id — fallback «Hello, I am <name>.» (правило 5).
# ModalStack-модал layer=41 (над мировыми окнами 40, под SaveLoad 45).
# Диалоги-ветвления — P8.
# P7: если у NPC есть trader_id (traders.json) — кнопки действий:
#   Trade   -> TradeWindow (trader_elena)
#   Alchemy -> AlchemyWindow (alchemist_mira: у неё станок)
#   Learn   -> LearnSpellWindow (magister_orlof: покупка заклинаний)
# Подокна пушатся ПОВЕРХ диалога (как Equipment поверх Stats) — Esc закрывает
# подокно и возвращает диалог.
class_name DialogueWindow
extends CanvasLayer

signal closed

var npc_display_name: String = ""
var dialogue_id: String = ""
var trader_id: String = ""          # P7: id из traders.json (пусто — NPC без торговли)

var _text_label: Label


func _ready() -> void:
        layer = 41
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

        _text_label = Assets.make_label(_greeting_text(), 17)
        _text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        _text_label.custom_minimum_size = Vector2(520.0, 0.0)
        column.add_child(_text_label)

        var close_button := Button.new()
        close_button.text = "Close"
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
                        learn_btn.text = "Learn"
                        learn_btn.custom_minimum_size = Vector2(130.0, 38.0)
                        learn_btn.pressed.connect(_on_learn_pressed)
                        row.add_child(learn_btn)
                elif trader_id == "alchemist_mira":
                        var alchemy_btn := Button.new()
                        alchemy_btn.text = "Alchemy"
                        alchemy_btn.custom_minimum_size = Vector2(130.0, 38.0)
                        alchemy_btn.pressed.connect(_on_alchemy_pressed)
                        row.add_child(alchemy_btn)
                var trade_btn := Button.new()
                trade_btn.text = "Trade"
                trade_btn.custom_minimum_size = Vector2(130.0, 38.0)
                # Orlof не торгует предметами (items_buy пуст) — Trade только у остальных.
                trade_btn.visible = not (trader.get("items_buy", []) as Array).is_empty() \
                                or not (trader.get("buys_types", []) as Array).is_empty()
                trade_btn.pressed.connect(_on_trade_pressed)
                row.add_child(trade_btn)
        row.add_child(close_button)
        column.add_child(row)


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


func _greeting_text() -> String:
        var dialogue: Dictionary = DB.get_dialogue(dialogue_id)
        if not dialogue.is_empty():
                return String(dialogue.get("text", ""))
        return "Hello, I am %s." % npc_display_name
