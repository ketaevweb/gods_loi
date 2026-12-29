# TradeWindow — торговля с NPC (P7; мануал стр. 33-34 TRADE).
# Открывается кнопкой «Trade» из диалога торговца (trader_id из traders.json).
# Вкладки Buy / Sell (две кнопки-тумблера — решение P7: TabContainer не стилизован
# под плейсхолдер-тему, тумблеры проще и тестируемее):
#   Buy  — ассортимент торговца (items_buy): название, цена (value × 1.5 или
#          price_override), кнопка Buy (disabled: золото/вес).
#   Sell — сумка АКТИВНОГО героя: название, кол-во, цена продажи (value × 0.5),
#          кнопка Sell (disabled: тип не покупается / золота торговца мало).
# Внизу — «Your gold / Trader gold». Золото торговца — world_flags (с сейвом).
# BlackBox: trade.buy / trade.sell. ModalStack-модал layer=43.
class_name TradeWindow
extends CanvasLayer

signal closed

const LAYER: int = 43

var trader_id: String = ""                # traders.json id (задаёт DialogueWindow)
var _title_label: Label
var _gold_label: Label
var _list_box: VBoxContainer
var _buy_tab_btn: Button
var _sell_tab_btn: Button
var _mode: String = "buy"                 # "buy" | "sell"
var _result_label: Label


func _ready() -> void:
        layer = LAYER
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        _build_ui()
        _refresh()
        Events.gold_changed.connect(_refresh)
        Events.inventory_changed.connect(_refresh)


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
        panel.custom_minimum_size = Vector2(680.0, 0.0)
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

        _title_label = Assets.make_label("", 22)
        _title_label.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
        column.add_child(_title_label)

        var tabs_row := HBoxContainer.new()
        tabs_row.add_theme_constant_override("separation", 10)
        column.add_child(tabs_row)
        _buy_tab_btn = _make_tab_button(tabs_row, Loc.t("Buy"))
        _buy_tab_btn.pressed.connect(func() -> void: _set_mode("buy"))
        _sell_tab_btn = _make_tab_button(tabs_row, Loc.t("Sell"))
        _sell_tab_btn.pressed.connect(func() -> void: _set_mode("sell"))

        _result_label = Assets.make_label("", 13)
        column.add_child(_result_label)

        var scroll := ScrollContainer.new()
        scroll.custom_minimum_size = Vector2(648.0, 300.0)
        column.add_child(scroll)
        _list_box = VBoxContainer.new()
        _list_box.add_theme_constant_override("separation", 4)
        _list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        scroll.add_child(_list_box)

        _gold_label = Assets.make_label("", 15)
        column.add_child(_gold_label)

        var close_row := HBoxContainer.new()
        close_row.alignment = BoxContainer.ALIGNMENT_END
        var close_btn := Button.new()
        close_btn.text = Loc.t("Close (Esc)")
        close_btn.custom_minimum_size = Vector2(150.0, 36.0)
        close_btn.pressed.connect(close)
        close_row.add_child(close_btn)
        column.add_child(close_row)


func _make_tab_button(parent: Control, text: String) -> Button:
        var btn := Button.new()
        btn.text = text
        btn.toggle_mode = true
        btn.custom_minimum_size = Vector2(120.0, 32.0)
        parent.add_child(btn)
        return btn


func _set_mode(mode: String) -> void:
        _mode = mode
        _refresh()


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


# ---------- Данные ----------

func _refresh() -> void:
        var trader := TradeManager.trader_record(trader_id)
        var trader_name := Loc.d("traders", trader_id, "display_name",
                        trader_id if not trader_id.is_empty() else "?")
        _title_label.text = Loc.t("Trade — %s") % trader_name
        _gold_label.text = Loc.t("Your gold: %d   |   Trader gold: %d") % [
                        Game.gold, TradeManager.get_trader_gold(trader_id)]
        _buy_tab_btn.button_pressed = _mode == "buy"
        _sell_tab_btn.button_pressed = _mode == "sell"
        for child in _list_box.get_children():
                child.queue_free()
        if _mode == "buy":
            for entry in trader.get("items_buy", []):
                var item_id := String(entry.get("item_id", ""))
                _list_box.add_child(_make_buy_row(item_id))
        else:
            var ch := Game.get_active_character()
            if ch == null:
                return
            for stack in ch.inventory.get_all_stacks():
                _list_box.add_child(_make_sell_row(ch, String(stack.get("item_id", "")),
                                int(stack.get("count", 0))))


## Строка ассортимента: имя | цена | Buy.
func _make_buy_row(item_id: String) -> Control:
        var item := DB.get_item_data(item_id)
        if item == null:
                var broken := Assets.make_label("%s (broken data)" % item_id, 14)
                broken.modulate = Color(0.9, 0.4, 0.4)
                return broken
        var price := TradeManager.buy_price(trader_id, item_id)
        var row := HBoxContainer.new()
        row.add_theme_constant_override("separation", 10)
        var name_label := Assets.make_label(item.loc_name(), 15)
        name_label.custom_minimum_size = Vector2(280.0, 0.0)
        row.add_child(name_label)
        var price_label := Assets.make_label(Loc.t("%d g") % price, 14)
        price_label.custom_minimum_size = Vector2(80.0, 0.0)
        price_label.modulate = Color(0.95, 0.85, 0.4)
        row.add_child(price_label)
        var buy_btn := Button.new()
        buy_btn.text = Loc.t("Buy")
        buy_btn.custom_minimum_size = Vector2(96.0, 30.0)
        var ch := Game.get_active_character()
        var affordable := Game.gold >= price and ch != null \
                        and ch.inventory.can_add(item_id, 1, ch)
        buy_btn.disabled = not affordable
        if not affordable:
            buy_btn.tooltip_text = Loc.t("not enough gold") if Game.gold < price else Loc.t("inventory full")
        buy_btn.pressed.connect(_on_buy_pressed.bind(item_id))
        row.add_child(buy_btn)
        return row


## Строка сумки: имя xN | цена продажи | Sell.
func _make_sell_row(ch: Character, item_id: String, count: int) -> Control:
        var item := DB.get_item_data(item_id)
        if item == null:
                return Assets.make_label("%s (broken data)" % item_id, 14)
        var price := TradeManager.sell_price(trader_id, item_id)
        var row := HBoxContainer.new()
        row.add_theme_constant_override("separation", 10)
        var name_label := Assets.make_label(Loc.t("%s x%d") % [item.loc_name(), count], 15)
        name_label.custom_minimum_size = Vector2(280.0, 0.0)
        row.add_child(name_label)
        var price_label := Assets.make_label(Loc.t("%d g") % price, 14)
        price_label.custom_minimum_size = Vector2(80.0, 0.0)
        price_label.modulate = Color(0.95, 0.85, 0.4)
        row.add_child(price_label)
        var sell_btn := Button.new()
        sell_btn.text = Loc.t("Sell")
        sell_btn.custom_minimum_size = Vector2(96.0, 30.0)
        sell_btn.disabled = not TradeManager.can_sell(ch, trader_id, item_id)
        if sell_btn.disabled:
            sell_btn.tooltip_text = Loc.t("trader does not buy this type or has not enough gold")
        sell_btn.pressed.connect(_on_sell_pressed.bind(item_id))
        row.add_child(sell_btn)
        return row


# ---------- Действия ----------

func _on_buy_pressed(item_id: String) -> void:
        var ch := Game.get_active_character()
        if ch == null:
                return
        var result := TradeManager.buy(ch, trader_id, item_id)
        _show_result("Buy", result)
        _refresh()


func _on_sell_pressed(item_id: String) -> void:
        var ch := Game.get_active_character()
        if ch == null:
                return
        var result := TradeManager.sell(ch, trader_id, item_id)
        _show_result("Sell", result)
        _refresh()


func _show_result(verb: String, result: Dictionary) -> void:
        var verb_text := Loc.t(verb)
        if bool(result.get("ok", false)):
                _result_label.text = Loc.t("%s: %s x%d for %d g") % [verb_text,
                                Loc.d("items", String(result.get("item_id", "?")), "display_name",
                                                String(result.get("item_id", "?"))),
                                int(result.get("count", 0)), int(result.get("total_price", 0))]
                _result_label.modulate = Color(0.6, 0.9, 0.6)
        else:
                _result_label.text = Loc.t("%s refused: %s") % [verb_text,
                                Loc.t(String(result.get("reason", "?")))]
                _result_label.modulate = Color(0.9, 0.5, 0.4)
