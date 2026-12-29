# HelpWindow — справка по управлению (P9, BLOCK 4): F1 открывает модальное
# окно со всеми клавишами. HUD-подсказки (2 строки) остаются как есть.
# В бою не открывается (мир гейтит: battle UI layer 50 выше окна 43).
class_name HelpWindow
extends CanvasLayer

signal closed

const LAYER: int = 43

const SECTION_COLOR: Color = Color(0.9, 0.82, 0.55)
const KEY_COLOR: Color = Color(0.75, 0.85, 0.95)


func _ready() -> void:
        layer = LAYER
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        _build_ui()


func _unhandled_input(event: InputEvent) -> void:
        if not event.is_action_pressed("pause") and not event.is_action_pressed("help"):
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
        panel.custom_minimum_size = Vector2(700.0, 0.0)
        panel.add_theme_stylebox_override("panel", _panel_style())
        center.add_child(panel)

        var margin := MarginContainer.new()
        margin.add_theme_constant_override("margin_left", 16)
        margin.add_theme_constant_override("margin_right", 16)
        margin.add_theme_constant_override("margin_top", 10)
        margin.add_theme_constant_override("margin_bottom", 10)
        panel.add_child(margin)

        var column := VBoxContainer.new()
        column.add_theme_constant_override("separation", 6)
        margin.add_child(column)

        var title := Assets.make_label(Loc.t("Help — Controls"), 24)
        title.add_theme_color_override("font_color", SECTION_COLOR)
        column.add_child(title)

        var scroll := ScrollContainer.new()
        scroll.custom_minimum_size = Vector2(668.0, 380.0)
        column.add_child(scroll)
        var list := VBoxContainer.new()
        list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        list.add_theme_constant_override("separation", 3)
        scroll.add_child(list)

        _add_section(list, Loc.t("World"), [
                Loc.t("W A S D / Arrows — move"),
                Loc.t("Mouse — look; Right button — rotate camera"),
                Loc.t("Shift — run"),
                Loc.t("E / Left button — interact (NPC, chests, exits, pickups)"),
                Loc.t("Esc — menu / close windows"),
        ])
        _add_section(list, Loc.t("Windows (manual p.8)"), [
                Loc.t("I / Tab — inventory;  Alt+I — character stats"),
                Loc.t("Alt+M — local map;  Alt+W — world map"),
                Loc.t("Alt+Q — quest log;  Alt+J — journal"),
                Loc.t("Alt+C — camp;  Alt+F — formation (world)"),
                Loc.t("F1 — this help"),
        ])
        _add_section(list, Loc.t("Combat (manual p.14)"), [
                Loc.t("Attack / Skill / Item / Defend / Flee — action menu"),
                Loc.t("Alt+F — formation IN battle: move heroes between rows"),
                Loc.t("Front row takes melee hits; back row deals -50% melee"),
                Loc.t("(bows and staffs attack from back without penalty)"),
                Loc.t("Esc — toggle battle menu"),
        ])
        _add_section(list, Loc.t("Tips"), [
                Loc.t("Save regularly (Esc -> Save). Autosave happens when you enter a new location."),
                Loc.t("Camping (Alt+C) restores HP/MP fully but consumes food and water -"),
                Loc.t("stock up at Elena's before long trips. You cannot rest without supplies."),
                Loc.t("Sell loot to Elena, brew potions with Mira, learn spells from Magister Orlof."),
        ])
        _add_section(list, Loc.t("Debug (development only)"), [
                Loc.t("F9 — level up;  F10 — save slot 2;  F11 — load slot 2;  F12 — +1 hour"),
        ])

        var close_row := HBoxContainer.new()
        close_row.alignment = BoxContainer.ALIGNMENT_END
        var close_btn := Button.new()
        close_btn.text = Loc.t("Close (Esc)")
        close_btn.custom_minimum_size = Vector2(150.0, 36.0)
        close_btn.pressed.connect(close)
        close_row.add_child(close_btn)
        column.add_child(close_row)


func _add_section(list: VBoxContainer, section_name: String, lines: Array[String]) -> void:
        var header := Assets.make_label(section_name, 16)
        header.add_theme_color_override("font_color", SECTION_COLOR)
        list.add_child(header)
        for line in lines:
                var label := Assets.make_label(line, 13)
                label.add_theme_color_override("font_color", KEY_COLOR)
                list.add_child(label)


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
