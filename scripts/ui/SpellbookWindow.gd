# SpellbookWindow — книга заклинаний (P7, мануал стр. 26-30 MAGIC / MAGIC SPELLS).
# Открывается кнопкой «Spellbook» из StatsWindow (ряд Journal/Equipment/Preview/
# Spellbook/Alchemy). Книга ПРИНАДЛЕЖИТ активному герою (Game.get_active_character):
# заголовок «Spellbook — Ervin: lvl 14», список известных заклинаний (школа,
# стоимость маны, эффект) + кнопка Cast для применимых вне боя (heal/buff/
# resurrection); damage/debuff вне боя не работают — кнопка «Info».
# Ниже — серый список НЕизвестных learnable-заклинаний (заголовок с требованием
# ранга/цены — изучение у Magister Orlof через LearnSpellWindow).
# ModalStack-модал layer=43 (как EquipmentWindow): Esc закрывает верхнее окно.
class_name SpellbookWindow
extends CanvasLayer

signal closed

const LAYER: int = 43

var _title_label: Label
var _spells_box: VBoxContainer
var _learnable_box: VBoxContainer
var _result_label: Label


func _ready() -> void:
        layer = LAYER
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        _build_ui()
        _refresh()
        Events.spell_cast.connect(_on_spell_cast)
        # ФИКС P8 (пойман тестом): active_character_changed — сигнал С аргументом
        # (index); прямое подключение _refresh падало при смене героя с открытой
        # книгой. Лямбда гасит аргумент.
        Events.active_character_changed.connect(func(_index: int) -> void: _refresh())
        Events.game_loaded.connect(_refresh)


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

        _result_label = Assets.make_label("", 14)
        _result_label.add_theme_color_override("font_color", Color(0.6, 0.9, 0.6))
        column.add_child(_result_label)

        var scroll := ScrollContainer.new()
        scroll.custom_minimum_size = Vector2(648.0, 320.0)
        column.add_child(scroll)
        var inner := VBoxContainer.new()
        inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        scroll.add_child(inner)

        inner.add_child(_section_header(Loc.t("Known spells")))
        _spells_box = VBoxContainer.new()
        _spells_box.add_theme_constant_override("separation", 4)
        inner.add_child(_spells_box)

        inner.add_child(_section_header(Loc.t("Learnable at Magister Orlof")))
        _learnable_box = VBoxContainer.new()
        _learnable_box.add_theme_constant_override("separation", 4)
        inner.add_child(_learnable_box)

        # UX-улучшение P8 (BLOCK 0.4): подсказка под серым списком — в списке
        # видно ТОЛЬКО требования; куда идти, чтобы учиться, не говорилось.
        var learn_hint := Assets.make_label(
                        Loc.t("Talk to Magister Orlof in the castle to learn these spells."), 13)
        learn_hint.modulate = Color(0.75, 0.7, 0.55)
        inner.add_child(learn_hint)

        var close_row := HBoxContainer.new()
        close_row.alignment = BoxContainer.ALIGNMENT_END
        var close_btn := Button.new()
        close_btn.text = Loc.t("Close (Esc)")
        close_btn.custom_minimum_size = Vector2(150.0, 36.0)
        close_btn.pressed.connect(close)
        close_row.add_child(close_btn)
        column.add_child(close_row)


func _section_header(text: String) -> Label:
        var header := Assets.make_label(text, 16)
        header.add_theme_color_override("font_color", Color(0.85, 0.8, 0.65))
        return header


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
                _title_label.text = Loc.t("Spellbook — no active hero")
                return
        _title_label.text = Loc.t("Spellbook — %s: lvl %d (Mage %s)") % [
                        ch.data.loc_name(), ch.hero_level, Loc.t(ch.mage_rank())]
        _clear(_spells_box)
        _clear(_learnable_box)
        for spell_id in ch.spells_known:
                _spells_box.add_child(_make_known_row(ch, spell_id))
        if ch.spells_known.is_empty():
                var empty := Assets.make_label(Loc.t("(no spells known — visit Magister Orlof)"), 14)
                empty.modulate = Color(0.7, 0.7, 0.7)
                _spells_box.add_child(empty)
        var known_ids := ch.spells_known
        for spell in DB.get_table("spells").values():
                var spell_id := String(spell.get("id", ""))
                if spell_id in known_ids or not bool(spell.get("is_learnable", false)):
                        continue
                _learnable_box.add_child(_make_learnable_row(spell))


func _clear(box: VBoxContainer) -> void:
        for child in box.get_children():
                child.queue_free()


## Строка известного заклинания: название (школа, MP) | эффект | Cast/Info.
func _make_known_row(ch: Character, spell_id: String) -> Control:
        var spell := SpellData.from_id(spell_id)
        if spell == null:
                var broken := Assets.make_label("%s (broken data)" % spell_id, 14)
                broken.modulate = Color(0.9, 0.4, 0.4)
                return broken
        var row := HBoxContainer.new()
        row.add_theme_constant_override("separation", 10)
        var name_label := Assets.make_label(
                        Loc.t("%s  (%s, %d MP)") % [spell.loc_name(), Loc.t(spell.school), spell.mana_cost], 15)
        name_label.custom_minimum_size = Vector2(280.0, 0.0)
        row.add_child(name_label)
        var effect_label := Assets.make_label(spell.effect_text(), 14)
        effect_label.modulate = Color(0.75, 0.78, 0.85)
        effect_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        row.add_child(effect_label)
        var blocker := ch.cast_blocker(spell_id, false)
        if blocker.is_empty():
                var cast_btn := Button.new()
                cast_btn.text = Loc.t("Cast")
                cast_btn.custom_minimum_size = Vector2(96.0, 30.0)
                cast_btn.pressed.connect(_on_cast_pressed.bind(spell_id))
                row.add_child(cast_btn)
        else:
                var info_btn := Button.new()
                info_btn.text = Loc.t("Info")
                info_btn.tooltip_text = blocker
                info_btn.custom_minimum_size = Vector2(96.0, 30.0)
                info_btn.pressed.connect(_on_info_pressed.bind(spell_id, blocker))
                row.add_child(info_btn)
        return row


## Строка неизвестного learnable-заклинания (серая): название + ранг/цена.
func _make_learnable_row(spell: Dictionary) -> Control:
        var row := HBoxContainer.new()
        row.add_theme_constant_override("separation", 10)
        var name_label := Assets.make_label(
                        Loc.t("%s  (%s, %d MP)") % [Loc.d("spells", String(spell.get("id", "?")), "display_name", String(spell.get("display_name", "?"))),
                                        Loc.t(String(spell.get("school", "?"))), int(spell.get("mana_cost", 0))], 14)
        name_label.modulate = Color(0.6, 0.6, 0.62)
        name_label.custom_minimum_size = Vector2(280.0, 0.0)
        row.add_child(name_label)
        var req_label := Assets.make_label(Loc.t("needs %s — %d gold") % [
                        Loc.t(String(spell.get("min_mage_rank", "?"))), int(spell.get("learn_price", 0))], 13)
        req_label.modulate = Color(0.55, 0.55, 0.58)
        req_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        row.add_child(req_label)
        return row


# ---------- Действия ----------

## Cast вне боя: heal лечит кастера, buff вешает статус (до конца следующего
## боя), resurrection поднимает первого павшего. Result-строка — обратная
## связь в окне (и в тесте через Character.cast_spell напрямую).
func _on_cast_pressed(spell_id: String) -> void:
        var ch := Game.get_active_character()
        if ch == null:
                return
        var result := ch.cast_spell(spell_id)
        if bool(result.get("ok", false)):
                var cast_spell_id := String(result.get("spell", ""))
                var line := Loc.t("%s: cast %s") % [ch.data.loc_name(),
                                Loc.d("spells", cast_spell_id, "display_name", cast_spell_id)]
                if result.has("heal"):
                        line += Loc.t(" — healed +%d HP") % int(result["heal"])
                elif result.has("status"):
                        line += Loc.t(" — %s active until battle end") % Loc.t(String(result["status"]))
                elif result.has("revived"):
                        line += Loc.t(" — %s revived") % Loc.d("characters", String(result["revived"]),
                                        "display_name", String(result["revived"]))
                _result_label.text = line
                _result_label.modulate = Color(0.6, 0.9, 0.6)
        else:
                _result_label.text = Loc.t("Cannot cast: %s") % Loc.t(String(result.get("reason", "?")))
                _result_label.modulate = Color(0.9, 0.5, 0.4)
        _refresh()


func _on_info_pressed(spell_id: String, blocker: String) -> void:
        _result_label.text = "%s: %s" % [spell_id, blocker]
        _result_label.modulate = Color(0.75, 0.75, 0.8)


func _on_spell_cast(_spell_id: String, _caster_id: String, _target_id: String) -> void:
        _refresh()
