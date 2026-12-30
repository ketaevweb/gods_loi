# LevelUpWindow — окно повышения уровня (P12 BLOCK 1, мануал p.12 CHARACTER
# DEVELOPMENT «свободные очки»). ModalStack-модал layer=43 (как CampWindow).
# Показывается ТОЛЬКО в manual mode (Settings.level_up_mode == "manual") и
# ТОЛЬКО вне боя (WorldRoot гейтит; в бою level-up ставится в очередь до конца
# боя — решение P12). Auto mode (default) окно не показывает: калибровка P2
# (Ervin 14: 30/10/18/45/21) сохраняется молча.
# Решения P12 (STATUS):
#   - «Готово» disabled пока free_stat_points > 0; Esc при непотраченных очках
#     НЕ закрывает — показывает предупреждение (нельзя случайно потерять очки).
#   - «Авто» = auto_allocate_all() + закрытие окна (перки — опциональный выбор,
#     пропуск разрешён: остаются доступными на следующем level-up, BLOCK 2).
#   - allocate_point идёт через Character (headless-тестируется), окно — только
#     отображение: [+] disabled при 0 очков, значения статов обновляются сразу.
extends CanvasLayer

signal closed

const LAYER: int = 43
const STAT_ORDER: Array[String] = ["str", "dex", "int", "vit", "luck"]
const STAT_LABELS: Dictionary = {"str": "Str", "dex": "Dex", "int": "Int", "vit": "Vit", "luck": "Luck"}

var character: Character

var _title_label: Label
var _points_label: Label
var _warning_label: Label
var _stat_value_labels: Dictionary = {}   # stat -> Label (значение)
var _plus_buttons: Dictionary = {}        # stat -> Button ([+])
var _perk_header: Label
var _perk_row: HBoxContainer
var _perk_buttons: Dictionary = {}        # perk_id -> Button
var _perk_chosen_id: String = ""
var _offered_perks: Array[String] = []    # 3 (или меньше) детерминированных варианта
var _auto_btn: Button
var _done_btn: Button


## Целевой герой (вызывающий — WorldRoot._open_level_up_window / тесты).
func setup(ch: Character) -> void:
        character = ch


func _ready() -> void:
        layer = LAYER
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        _build_ui()
        _refresh()
        # P12: окно живо реагирует на распределение извне (тесты/будущие вызовы
        # allocate_point мимо [+]) и на ДОПОЛНИТЕЛЬНЫЕ level-up того же героя
        # (крупный XP-бросок при открытом окне) — иначе «Готово»/кнопки/заголовок
        # неактуальны. Отключение при освобождении окна Godot делает автоматически.
        Events.stat_allocated.connect(_on_stat_allocated_external)
        Events.level_up.connect(_on_level_up_external)


func _on_stat_allocated_external(_character_id: String, _stat: String) -> void:
        if character != null and _character_id == character.data.id:
                _refresh()


func _on_level_up_external(ch_id: String, _new_level: int) -> void:
        if character != null and ch_id == character.data.id:
                _refresh()


func _unhandled_input(event: InputEvent) -> void:
        if not event.is_action_pressed("pause"):
                return
        if ModalStack.top() != self:
                return
        if character != null and character.free_stat_points > 0:
                # Решение P12: Esc при непотраченных очках не закрывает окно.
                _warning_label.text = Loc.t("Distribute all points first.")
                get_viewport().set_input_as_handled()
                return
        close()
        get_viewport().set_input_as_handled()


func close() -> void:
        if character != null:
                BlackBox.log("level_up.manual", {
                        "char_id": character.data.id,
                        "level": character.hero_level,
                        "unspent": character.free_stat_points,
                })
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
        panel.custom_minimum_size = Vector2(520.0, 0.0)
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

        var title_text := ""
        if character != null:
                title_text = Loc.t("%s reached level %d!") % [character.data.loc_name(), character.hero_level]
        _title_label = Assets.make_label(title_text, 22)
        _title_label.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
        column.add_child(_title_label)

        _points_label = Assets.make_label("", 15)
        column.add_child(_points_label)

        # 5 строк статов: Str 30 [+].
        for stat in STAT_ORDER:
                var row := HBoxContainer.new()
                row.add_theme_constant_override("separation", 8)
                column.add_child(row)
                var name_label := Assets.make_label(Loc.t(String(STAT_LABELS.get(stat, stat))), 14)
                name_label.custom_minimum_size = Vector2(90.0, 0.0)
                row.add_child(name_label)
                var value_label := Assets.make_label("", 14)
                value_label.custom_minimum_size = Vector2(60.0, 0.0)
                row.add_child(value_label)
                _stat_value_labels[stat] = value_label
                var plus := Button.new()
                plus.text = "+"
                plus.custom_minimum_size = Vector2(44.0, 30.0)
                plus.pressed.connect(_on_plus_pressed.bind(stat))
                row.add_child(plus)
                _plus_buttons[stat] = plus

        # P12 BLOCK 2: секция «Перк» — до 3 детерминированных варианта (Game.rng);
        # пусто (нет доступных по min_level/prerequisites) — секция скрыта.
        if character != null:
                _offered_perks = _pick_offered_perks(character.available_perks())
        if _offered_perks.is_empty():
                _perk_header = null
                _perk_row = null
        else:
                _perk_header = Assets.make_label(Loc.t("Perk"), 16)
                _perk_header.add_theme_color_override("font_color", Color(0.85, 0.8, 0.65))
                column.add_child(_perk_header)
                _perk_row = HBoxContainer.new()
                _perk_row.add_theme_constant_override("separation", 8)
                column.add_child(_perk_row)
                for pid in _offered_perks:
                        var card := Button.new()
                        card.text = "%s\n%s" % [
                                Loc.d("perks", pid, "display_name", String(pid)),
                                Loc.d("perks", pid, "description", ""),
                        ]
                        card.custom_minimum_size = Vector2(150.0, 64.0)
                        card.clip_text = true
                        card.tooltip_text = Loc.d("perks", pid, "description", "")
                        card.pressed.connect(_on_perk_pressed.bind(pid))
                        _perk_row.add_child(card)
                        _perk_buttons[pid] = card

        _warning_label = Assets.make_label("", 13)
        _warning_label.add_theme_color_override("font_color", Color(0.9, 0.5, 0.4))
        column.add_child(_warning_label)

        var buttons := HBoxContainer.new()
        buttons.alignment = BoxContainer.ALIGNMENT_END
        buttons.add_theme_constant_override("separation", 10)
        column.add_child(buttons)

        _auto_btn = Button.new()
        _auto_btn.text = Loc.t("Auto")
        _auto_btn.custom_minimum_size = Vector2(120.0, 38.0)
        _auto_btn.pressed.connect(_on_auto_pressed)
        buttons.add_child(_auto_btn)

        _done_btn = Button.new()
        _done_btn.text = Loc.t("Done")
        _done_btn.custom_minimum_size = Vector2(140.0, 38.0)
        _done_btn.pressed.connect(close)
        buttons.add_child(_done_btn)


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


## Обновление значений статов, счётчика очков и состояний кнопок.
func _refresh() -> void:
        if character == null:
                return
        # Заголовок обновляется: между открытием окна и «Готово» может прийти ещё
        # level-up того же героя (крупный XP-бросок) — окно одно, данные живые.
        _title_label.text = Loc.t("%s reached level %d!") % [character.data.loc_name(), character.hero_level]
        _points_label.text = Loc.t("Attribute points: %d") % character.free_stat_points
        for stat in STAT_ORDER:
                var value := 0
                match stat:
                        "str":
                                value = character.str
                        "dex":
                                value = character.dex
                        "int":
                                value = character.int_stat
                        "vit":
                                value = character.vit
                        "luck":
                                value = character.luck
                (_stat_value_labels.get(stat) as Label).text = String.num_int64(value)
                (_plus_buttons.get(stat) as Button).disabled = character.free_stat_points <= 0
        _auto_btn.disabled = character.free_stat_points <= 0
        _done_btn.disabled = character.free_stat_points > 0
        if _warning_label.text == Loc.t("Distribute all points first.") and character.free_stat_points == 0:
                _warning_label.text = ""


func _on_plus_pressed(stat: String) -> void:
        if character == null:
                return
        character.allocate_point(stat)
        _refresh()


## До 3 случайных (Game.rng — детерминизм) из доступных; меньше — все.
func _pick_offered_perks(pool: Array[String]) -> Array[String]:
        if pool.size() <= 3:
                return pool.duplicate()
        var copy := pool.duplicate()
        var picks: Array[String] = []
        while picks.size() < 3 and not copy.is_empty():
                var idx := Game.rng.randi_range(0, copy.size() - 1)
                picks.append(copy[idx])
                copy.remove_at(idx)
        return picks


## Выбор перка: Character.choose_perk -> все карты disabled, выбранная — золото.
## Решение P12: выбор ОКОНЧАТЕЛЬНЫЙ для этого level-up; два других варианта
## остаются доступными на следующем level-up (не теряются).
func _on_perk_pressed(pid: String) -> void:
        if character == null or _perk_chosen_id != "":
                return
        if not character.choose_perk(pid):
                return
        _perk_chosen_id = pid
        for card_id in _perk_buttons:
                var card: Button = _perk_buttons[card_id]
                card.disabled = true
                if card_id == pid:
                        # Золотая подсветка выбранного: font_color-override у
                        # disabled-кнопки приглушается disabled-стилем —
                        # подсвечиваем font_disabled_color + modulate.
                        card.add_theme_color_override("font_disabled_color", Color(0.9, 0.82, 0.55))
                        card.self_modulate = Color(1.25, 1.15, 0.85)
        _warning_label.text = ""


func _on_auto_pressed() -> void:
        if character == null:
                return
        character.auto_allocate_all()
        # Решение P12: «Авто» распределяет всё и закрывает окно (перки опциональны).
        close()
