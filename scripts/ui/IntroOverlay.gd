# IntroOverlay — интро-лор новой игры (P9, BLOCK 5; мануал p.11 THE WAR OF GODS).
# 3 текстовых экрана (Bellarion/Xarax -> Mortagorn/кристаллы смерти ->
# Arswaargh/Vivien/Antasion) + Skip/Next(Begin). Появление мира ПОСЛЕ интро
# (Main.gd: new_game_pressed -> интро -> intro_finished -> _spawn_world).
# Текст оригинальный (лор мануала пересказан своими словами, без копирования).
# Fade-in через Tween (UI-анимация — не геймплей, детерминизм не задет).
class_name IntroOverlay
extends CanvasLayer

signal intro_finished

const LAYER: int = 25
const FADE_SECONDS: float = 0.4

const SCREENS: Array[String] = [
        "Bellarion, world of the gods.\n\nAfter Xarax was murdered, the gods waged war\nfor the empty throne.\n\nBrother turned against brother,\nand the Lands of Infinity burned.",
        "Mortagorn, God of Darkness, forged the death crystals.\n\nNo shield could stop them.\n\nKingdoms fell — and the war of gods\ndevoured the world itself.",
        "Arswaargh, God of Fire, shaped Vivien\nfrom his own astral body\nand sent her to Antasion.\n\nHer trial is the Ultimate Challenge.\nHer path begins now.",
]
# P10: англ. канон выше; при locale=ru рендерится перевод (Loc.t по литералу).

var _screen_label: Label
var _next_btn: Button
var _skip_btn: Button
var _index: int = 0
var _fade_tween: Tween = null


func _ready() -> void:
        layer = LAYER
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

        var background := ColorRect.new()
        background.color = Color(0.02, 0.02, 0.04)
        background.set_anchors_preset(Control.PRESET_FULL_RECT)
        add_child(background)

        var column := VBoxContainer.new()
        column.set_anchors_preset(Control.PRESET_FULL_RECT)
        column.add_theme_constant_override("separation", 26)
        column.alignment = BoxContainer.ALIGNMENT_CENTER
        # Отступы по краям, чтобы текст не прилипал к границам.
        var margin := MarginContainer.new()
        margin.set_anchors_preset(Control.PRESET_FULL_RECT)
        margin.add_theme_constant_override("margin_left", 120)
        margin.add_theme_constant_override("margin_right", 120)
        margin.add_theme_constant_override("margin_top", 60)
        margin.add_theme_constant_override("margin_bottom", 60)
        margin.add_child(column)
        add_child(margin)

        _screen_label = Assets.make_label("", 22)
        _screen_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        _screen_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
        _screen_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        _screen_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
        column.add_child(_screen_label)

        var buttons := HBoxContainer.new()
        buttons.alignment = BoxContainer.ALIGNMENT_CENTER
        buttons.add_theme_constant_override("separation", 20)
        column.add_child(buttons)

        _skip_btn = Button.new()
        _skip_btn.text = Loc.t("Skip intro")
        _skip_btn.custom_minimum_size = Vector2(160.0, 44.0)
        _skip_btn.pressed.connect(finish)
        buttons.add_child(_skip_btn)

        _next_btn = Button.new()
        _next_btn.text = Loc.t("Next")
        _next_btn.custom_minimum_size = Vector2(160.0, 44.0)
        _next_btn.pressed.connect(_on_next_pressed)
        buttons.add_child(_next_btn)

        _show_screen(0)


func _unhandled_input(event: InputEvent) -> void:
        # Esc = пропустить интро (решение P9: Esc — всегда быстрый выход).
        if event.is_action_pressed("pause"):
                finish()
                get_viewport().set_input_as_handled()


func _on_next_pressed() -> void:
        if _index >= SCREENS.size() - 1:
                finish()
                return
        _show_screen(_index + 1)


func _show_screen(index: int) -> void:
        _index = clampi(index, 0, SCREENS.size() - 1)
        _screen_label.text = Loc.t(SCREENS[_index])
        _next_btn.text = Loc.t("Begin") if _index == SCREENS.size() - 1 else Loc.t("Next")
        # Fade-in экрана (Tween живёт на overlay, умирает с ним же).
        _screen_label.modulate = Color(1.0, 1.0, 1.0, 0.0)
        if _fade_tween != null and _fade_tween.is_valid():
                _fade_tween.kill()
        _fade_tween = create_tween()
        _fade_tween.tween_property(_screen_label, "modulate:a", 1.0, FADE_SECONDS)


## Завершение интро: сигнал слушает Main (мир спавнится ПОСЛЕ).
func finish() -> void:
        if _fade_tween != null and _fade_tween.is_valid():
                _fade_tween.kill()
        BlackBox.log("intro.finished", {"index": _index})
        intro_finished.emit()
        queue_free()
