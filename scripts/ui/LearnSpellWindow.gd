# LearnSpellWindow — изучение заклинаний у Magister Orlof (P7; мануал стр. 13
# JOB LEVELS: обучение у мастеров за монеты + стр. 26-30 требования рангов).
# Открывается кнопкой «Learn» из диалога магистра (DialogueWindow, trader_id =
# magister_orlof). Учит ВСЕ learnable-заклинания spells.json (traders.json
# magister_orlof.teaches = "all_learnable"); цена — learn_price заклинания.
# Learn → проверка золота (Game.gold) → Character.learn_spell (ранг/уровень) →
# Game.add_gold(-price). При недостатке золота/ранга — disabled + причина.
# ModalStack-модал layer=43; Esc закрывает верхнее окно.
class_name LearnSpellWindow
extends CanvasLayer

signal closed

const LAYER: int = 43

var trader_id: String = ""                # ожидаемо "magister_orlof"
var _title_label: Label
var _rows_box: VBoxContainer
var _gold_label: Label


func _ready() -> void:
        layer = LAYER
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        _build_ui()
        _refresh()
        Events.gold_changed.connect(_on_gold_changed)
        Events.spell_cast.connect(_on_spell_cast)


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
        panel.custom_minimum_size = Vector2(660.0, 0.0)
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
        _gold_label = Assets.make_label("", 14)
        column.add_child(_gold_label)

        var scroll := ScrollContainer.new()
        scroll.custom_minimum_size = Vector2(628.0, 300.0)
        column.add_child(scroll)
        _rows_box = VBoxContainer.new()
        _rows_box.add_theme_constant_override("separation", 4)
        _rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        scroll.add_child(_rows_box)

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


# ---------- Данные ----------

func _refresh() -> void:
        var ch := Game.get_active_character()
        if ch == null:
                _title_label.text = Loc.t("Learn — no active hero")
                return
        _title_label.text = Loc.t("Learn spells — %s (Mage %s)") % [ch.data.loc_name(), Loc.t(ch.mage_rank())]
        _gold_label.text = Loc.t("Your gold: %d") % Game.gold
        for child in _rows_box.get_children():
                child.queue_free()
        for spell in DB.get_table("spells").values():
                if not bool(spell.get("is_learnable", false)):
                        continue
                _rows_box.add_child(_make_row(ch, spell))


## Строка заклинания: имя (ранг, цена) | требование/причина | кнопка Learn.
func _make_row(ch: Character, spell: Dictionary) -> Control:
        var spell_id := String(spell.get("id", ""))
        var price := int(spell.get("learn_price", 0))
        var row := HBoxContainer.new()
        row.add_theme_constant_override("separation", 10)
        var name_label := Assets.make_label(Loc.t("%s  (%s, %d MP)") % [
                        Loc.d("spells", spell_id, "display_name", String(spell.get("display_name", "?"))),
                        Loc.t(String(spell.get("school", "?"))), int(spell.get("mana_cost", 0))], 15)
        name_label.custom_minimum_size = Vector2(260.0, 0.0)
        row.add_child(name_label)
        var learn_btn := Button.new()
        learn_btn.custom_minimum_size = Vector2(120.0, 30.0)
        var reason := learn_blocker(ch, spell_id, price)
        if reason.is_empty():
                learn_btn.text = Loc.t("Learn (%d g)") % price
                learn_btn.pressed.connect(_on_learn_pressed.bind(spell_id, price))
        else:
                learn_btn.text = Loc.t("Learn (%d g)") % price
                learn_btn.disabled = true
                learn_btn.tooltip_text = reason
                var req_label := Assets.make_label(reason, 13)
                req_label.modulate = Color(0.85, 0.55, 0.45) if reason.begins_with(Loc.t("needs gold %d (have %d)").split(" %d")[0]) \
                                else Color(0.7, 0.7, 0.75)
                req_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
                row.add_child(req_label)
        row.add_child(learn_btn)
        return row


## Транзакция изучения (тестируется в test_p7_learn_spell БЕЗ окна —
## статическая функция, окно только рисует её результат).
## Порядок проверок: ранг/уровень/известность (Character.learn_spell) → золото.
static func learn_blocker(ch: Character, spell_id: String, price: int) -> String:
        if ch == null:
                return Loc.t("no hero")
        if ch.spells_known.has(spell_id):
                return Loc.t("already known")
        if Game.gold < price:
                return Loc.t("needs gold %d (have %d)") % [price, Game.gold]
        var spell := SpellData.from_id(spell_id)
        if spell != null and not SpellData.rank_sufficient(ch.mage_rank(), spell.min_mage_rank):
                return Loc.t("needs %s rank") % spell.min_mage_rank
        if spell != null and ch.hero_level < spell.min_hero_level:
                return Loc.t("needs hero level %d") % spell.min_hero_level
        return ""


## Покупка заклинания: списание золота + learn_spell. Возвращает {ok, reason} —
## тот же путь, что кнопка Learn (и playtest).
static func learn_for_gold(ch: Character, spell_id: String) -> Dictionary:
        var spell := SpellData.from_id(spell_id)
        if spell == null:
                return {"ok": false, "reason": "unknown spell"}
        var price := spell.learn_price
        var blocker := learn_blocker(ch, spell_id, price)
        if not blocker.is_empty():
                BlackBox.log("spell.buy", {"spell": spell_id, "char": ch.data.id, "ok": false, "reason": blocker})
                return {"ok": false, "reason": blocker}
        Game.add_gold(-price)
        var learned := ch.learn_spell(spell_id)
        if not learned:
                # learn_spell отклонил (гонка данных) — золото возвращаем: атомарно.
                Game.add_gold(price)
                return {"ok": false, "reason": "learn refused"}
        BlackBox.log("spell.buy", {"spell": spell_id, "char": ch.data.id, "ok": true, "price": price})
        return {"ok": true, "reason": "", "price": price}


# ---------- Действия ----------

func _on_learn_pressed(spell_id: String, _price: int) -> void:
        var ch := Game.get_active_character()
        if ch == null:
                return
        learn_for_gold(ch, spell_id)
        _refresh()


func _on_gold_changed(_value: int) -> void:
        _refresh()


func _on_spell_cast(_spell_id: String, _caster_id: String, target_id: String) -> void:
        if target_id == "learn":
                _refresh()
