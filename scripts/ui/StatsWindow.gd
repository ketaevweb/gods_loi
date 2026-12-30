# Окно статистики персонажа (CanvasLayer, Alt+I — мануал стр. 9 Statistics ALT+I).
# Вёрстка по скриншоту: заголовок, xp-бар, Health/Mana, Melee/Magic/Critical,
# Food/Water, Walk Speed, Statuses, Jobs, справа статы и Defences (нули — «—»),
# внизу кнопки Journal / Equipment / Preview / Spellbook / Alchemy.
# Слой выше HUD (layer 3): см. PROJECT_MAP. Данные — Game.get_active_character().
# P3: окно модальное — создаётся по требованию (TestBoot), регистрируется в
# ModalStack; Esc/Alt+I закрывают только верхнее окно; время жизни — ModalStack.
extends CanvasLayer

signal closed

# P7 (BLOCK 0.1): единая фиксированная ширина баров окна (см. _make_bar).
const BAR_WIDTH: float = 200.0

const DEFENCE_ORDER: Array[String] = ["pierce", "crush", "fire", "poison", "ice", "death", "holy"]
const DEFENCE_LABELS: Dictionary = {
        "pierce": "Pierce",
        "crush": "Crush",
        "fire": "Fire",
        "poison": "Poison",
        "ice": "Ice",
        "death": "Death",
        "holy": "Holy",
}

# Отображаемое имя -> свойство Character (int_stat, т.к. "int" — тип GDScript).
const STAT_FIELDS: Dictionary = {
        "Str": "str",
        "Dex": "dex",
        "Int": "int_stat",
        "Vit": "vit",
        "Luck": "luck",
}

var _root: Control
var _title: Label
var _xp_bar: ProgressBar
var _xp_value: Label
var _hp_bar: ProgressBar
var _hp_value: Label
var _mp_bar: ProgressBar
var _mp_value: Label
var _melee_value: Label
var _magic_value: Label
var _crit_value: Label
var _food_bar: ProgressBar
var _food_value: Label
var _water_bar: ProgressBar
var _water_value: Label
var _walk_value: Label
var _status_value: Label
var _job_mage_label: Label
var _job_fighter_label: Label
var _stat_values: Dictionary = {}  # stat -> Label
var _defence_values: Dictionary = {}  # def_type -> Label
var _equip_window: Node = null    # EquipmentWindow поверх этого окна (P4)
var _journal_window: Node = null  # JournalWindow поверх этого окна (P8)
var _preview_window: Node = null  # PreviewWindow поверх этого окна (P4)
var _spellbook_window: Node = null  # SpellbookWindow поверх этого окна (P7)
var _alchemy_window: Node = null    # AlchemyWindow поверх этого окна (P7)
var _career_window: Node = null     # CareerWindow поверх этого окна (P12 BLOCK 3)


func _ready() -> void:
        layer = 3
        _build_ui()
        _refresh()
        # Окно с кнопками — курсор должен быть виден.
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        Events.xp_gained.connect(_on_progress_changed)
        Events.level_up.connect(_on_progress_changed)
        Events.inventory_changed.connect(_refresh)
        Events.active_character_changed.connect(_on_active_changed)
        Events.game_loaded.connect(_refresh)


func _unhandled_input(event: InputEvent) -> void:
        # Alt+I или Esc закрывают окно. Перехват только если окно ВЕРХНЕЕ в
        # ModalStack (окно выше, например Options поверх EscMenu, обработает само);
        # set_input_as_handled() не даёт Esc дойти до EscMenu/мира.
        if not event.is_action_pressed("stats") and not event.is_action_pressed("pause"):
                return
        if ModalStack.top() != self:
                return
        close()
        get_viewport().set_input_as_handled()


## Закрытие: снимаем себя со стека (pop() free-ит верхний узел — это мы),
## курсор возвращаем в захват, только если других окон не осталось.
func close() -> void:
        closed.emit()
        ModalStack.pop()
        if not ModalStack.is_any_open():
                Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ---------- Построение UI ----------

func _build_ui() -> void:
        _root = Control.new()
        _root.set_anchors_preset(Control.PRESET_FULL_RECT)
        _root.mouse_filter = Control.MOUSE_FILTER_IGNORE
        _root.visible = true
        add_child(_root)

        var center := CenterContainer.new()
        center.set_anchors_preset(Control.PRESET_FULL_RECT)
        center.mouse_filter = Control.MOUSE_FILTER_IGNORE
        _root.add_child(center)

        var panel := PanelContainer.new()
        panel.mouse_filter = Control.MOUSE_FILTER_STOP
        panel.add_theme_stylebox_override("panel", _panel_style())
        center.add_child(panel)

        var margin := MarginContainer.new()
        margin.add_theme_constant_override("margin_left", 18)
        margin.add_theme_constant_override("margin_right", 18)
        margin.add_theme_constant_override("margin_top", 12)
        margin.add_theme_constant_override("margin_bottom", 12)
        panel.add_child(margin)

        var column := VBoxContainer.new()
        column.add_theme_constant_override("separation", 8)
        margin.add_child(column)

        _title = Assets.make_label("", 26)
        _title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        _title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        _title.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
        column.add_child(_title)

        # XP-бар: процент xp / xp_to_next (на скриншоте стр. 9 бар показывает 53.0%).
        # P7 (BLOCK 0.1): бар фиксированной ширины, как все бары окна.
        var xp_row := HBoxContainer.new()
        xp_row.add_theme_constant_override("separation", 8)
        column.add_child(xp_row)
        var xp_caption := Assets.make_label(Loc.t("XP"), 15)
        xp_caption.custom_minimum_size = Vector2(100.0, 0.0)
        xp_row.add_child(xp_caption)
        _xp_bar = _make_bar(Color(0.45, 0.65, 0.3))
        xp_row.add_child(_xp_bar)
        _xp_value = Assets.make_label("0%", 15)
        # ФИКС P5 (BLOCK 0): фиксированная ширина столбца значений — все бары
        # окна (XP/Health/Mana/Food/Water) получают ОДИНАКОВУЮ ширину и правую
        # границу. Причина бага из приёмки P4.6: подписи разной ширины
        # ("183/183" vs "65%") сдвигали правый край баров — полный HP выглядел
        # «~70%» при сравнении с XP-баром. Пиксельный замер: бары были
        # пропорциональны (ratio hp/max_hp = 1.0), геометрия — нет.
        _xp_value.custom_minimum_size = Vector2(64.0, 0.0)
        xp_row.add_child(_xp_value)

        var split := HBoxContainer.new()
        split.add_theme_constant_override("separation", 24)
        column.add_child(split)

        var left := VBoxContainer.new()
        left.add_theme_constant_override("separation", 6)
        left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        split.add_child(left)

        var right := VBoxContainer.new()
        right.add_theme_constant_override("separation", 6)
        right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        split.add_child(right)

        # --- Левая колонка: жизнь/мана/мощь/еда/вода/скорость/статусы/профессии ---
        var health_row := _make_row(left, Loc.t("Health"), _make_bar(Color(0.75, 0.2, 0.2)))
        _hp_bar = health_row["bar"]
        _hp_value = health_row["value"]
        var mana_row := _make_row(left, Loc.t("Mana"), _make_bar(Color(0.25, 0.45, 0.8)))
        _mp_bar = mana_row["bar"]
        _mp_value = mana_row["value"]

        _melee_value = _make_value_row(left, Loc.t("Melee Power"))
        _magic_value = _make_value_row(left, Loc.t("Magic Power"))
        _crit_value = _make_value_row(left, Loc.t("Critical"))

        var food_row := _make_row(left, Loc.t("Food"), _make_bar(Color(0.3, 0.7, 0.3)))
        _food_bar = food_row["bar"]
        _food_value = food_row["value"]
        var water_row := _make_row(left, Loc.t("Water"), _make_bar(Color(0.25, 0.5, 0.8)))
        _water_bar = water_row["bar"]
        _water_value = water_row["value"]

        _walk_value = _make_value_row(left, Loc.t("Walk Speed"))

        _status_value = _make_value_row(left, Loc.t("Status"))

        _add_header(left, Loc.t("Jobs"))
        _job_mage_label = Assets.make_label("", 14)
        left.add_child(_job_mage_label)
        _job_fighter_label = Assets.make_label("", 14)
        left.add_child(_job_fighter_label)

        # --- Правая колонка: статы и защиты ---
        _add_header(right, Loc.t("Attributes"))
        for stat_caption in STAT_FIELDS:
                _stat_values[String(stat_caption)] = _make_value_row(right, Loc.t(String(stat_caption)))
        _add_header(right, Loc.t("Defences"))
        for def_type in DEFENCE_ORDER:
                _defence_values[def_type] = _make_value_row(right, Loc.t(String(DEFENCE_LABELS[def_type])))

        # --- Нижние кнопки: Journal / Equipment / Preview / Spellbook / Alchemy ---
        var buttons := HBoxContainer.new()
        buttons.add_theme_constant_override("separation", 8)
        buttons.alignment = BoxContainer.ALIGNMENT_CENTER
        column.add_child(buttons)
        buttons.add_child(_make_stub_button(Loc.t("Journal"), _on_journal_pressed))
        buttons.add_child(_make_stub_button(Loc.t("Equipment"), _on_equipment_pressed))
        buttons.add_child(_make_stub_button(Loc.t("Preview"), _on_preview_pressed))
        buttons.add_child(_make_stub_button(Loc.t("Spellbook"), _on_spellbook_pressed))
        buttons.add_child(_make_stub_button(Loc.t("Alchemy"), _on_alchemy_pressed))
        # P12 BLOCK 3: карьерное дерево профессий (read-only).
        buttons.add_child(_make_stub_button(Loc.t("Jobs"), _on_jobs_pressed))


func _panel_style() -> StyleBoxFlat:
        # Тёмная панель с «орнаментальной» золотой рамкой-плейсхолдером.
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


## ФИКС P7 (BLOCK 0.1): фиксированная ширина баров 200px — ПРИЧИНА претензии
## приёмки P5/P6 «полный HP выглядит ~70%»: XP-бар лежал ВНЕ split и растягивался
## на всю панель (~380px), а HP/Mana-бары жили в левой колонке split (~200px).
func _make_bar(fill_color: Color) -> ProgressBar:
        var bar := ProgressBar.new()
        bar.min_value = 0.0
        bar.max_value = 1.0
        bar.value = 0.0
        # ФИКС P5 (BLOCK 0): step=0 — без квантования. Дефолтный step=0.01
        # округлял ratio 100/183=0.5464 до 0.55 (поймано тестом); бары —
        # непрерывные отношения hp/max_hp.
        bar.step = 0.0
        bar.show_percentage = false
        bar.custom_minimum_size = Vector2(BAR_WIDTH, 16.0)
        # SHRINK_BEGIN: бар не растягивается контейнером — держит 200px всегда.
        bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
        var bg := StyleBoxFlat.new()
        bg.bg_color = Color(0.0, 0.0, 0.0, 0.6)
        bg.border_color = Color(0.35, 0.35, 0.35)
        bg.set_border_width_all(1)
        var fill := StyleBoxFlat.new()
        fill.bg_color = fill_color
        bar.add_theme_stylebox_override("background", bg)
        bar.add_theme_stylebox_override("fill", fill)
        return bar


## Строка «подпись + бар + значение»; возвращает bar и value для обновления.
## Значение — фиксированная ширина 64px (BLOCK 0: единая геометрия баров).
func _make_row(parent: Control, caption_text: String, bar: ProgressBar) -> Dictionary:
        var row := HBoxContainer.new()
        row.add_theme_constant_override("separation", 8)
        parent.add_child(row)
        var caption := Assets.make_label(caption_text, 15)
        caption.custom_minimum_size = Vector2(100.0, 0.0)
        row.add_child(caption)
        row.add_child(bar)
        var value := Assets.make_label("-", 15)
        value.custom_minimum_size = Vector2(64.0, 0.0)
        row.add_child(value)
        return {"bar": bar, "value": value}


## Строка «подпись + значение» без бара (та же фиксированная ширина значения).
func _make_value_row(parent: Control, caption_text: String) -> Label:
        var row := HBoxContainer.new()
        row.add_theme_constant_override("separation", 8)
        parent.add_child(row)
        var caption := Assets.make_label(caption_text, 15)
        caption.custom_minimum_size = Vector2(100.0, 0.0)
        row.add_child(caption)
        var value := Assets.make_label("-", 15)
        value.custom_minimum_size = Vector2(64.0, 0.0)
        row.add_child(value)
        return value


func _add_header(parent: Control, text: String) -> void:
        var header := Assets.make_label(text, 16)
        header.add_theme_color_override("font_color", Color(0.85, 0.8, 0.65))
        parent.add_child(header)


func _make_stub_button(text: String, handler: Callable) -> Button:
        var button := Button.new()
        button.text = text
        button.custom_minimum_size = Vector2(120.0, 34.0)
        button.pressed.connect(handler)
        return button


# ---------- Обновление данных ----------

func _refresh() -> void:
        var ch := Game.get_active_character()
        if ch == null:
                _title.text = "Нет активного персонажа"
                return
        _title.text = Loc.t("%s: lvl %d") % [ch.data.loc_name(), ch.hero_level]

        # XP-бар (xp / xp_to_next).
        var to_next := ch.xp_to_next()
        var xp_ratio := 1.0 if to_next <= 0 else clampf(float(ch.xp) / float(to_next), 0.0, 1.0)
        _xp_bar.value = xp_ratio
        _xp_value.text = "%.1f%%" % (xp_ratio * 100.0)

        # Health / Mana (стр. 9: 180/180, 21/72). РЕШЕНИЕ P5 (BLOCK 0): бар —
        # отношение (0..1, max_value == 1.0 всегда), НЕ max_value = max_hp.
        _hp_bar.value = 1.0 if ch.max_hp <= 0 else clampf(float(ch.hp) / float(ch.max_hp), 0.0, 1.0)
        _hp_value.text = "%d/%d" % [ch.hp, ch.max_hp]
        _mp_bar.value = 1.0 if ch.max_mp <= 0 else clampf(float(ch.mp) / float(ch.max_mp), 0.0, 1.0)
        _mp_value.text = "%d/%d" % [ch.mp, ch.max_mp]
        BlackBox.log("ui.stats_bar_sync", {"char_id": ch.data.id, "hp": ch.hp, "max_hp": ch.max_hp})

        _melee_value.text = "%d" % ch.get_melee_power()
        _magic_value.text = "%d" % ch.get_magic_power()
        _crit_value.text = Loc.t("%d%% for x%.2f") % [roundi(ch.get_crit_chance() * 100.0), ch.get_crit_multiplier()]

        _food_bar.value = clampf(ch.food / Character.FOOD_MAX, 0.0, 1.0)
        _food_value.text = "%d%%" % roundi(ch.food)
        _water_bar.value = clampf(ch.water / Character.WATER_MAX, 0.0, 1.0)
        _water_value.text = "%d%%" % roundi(ch.water)

        # units = round(walk_speed * 10) — соответствие «Walk Speed: 68» мануала.
        _walk_value.text = "%d" % ch.get_walk_speed_units()

        # Statuses: на P2 пусто — точка расширения.
        if ch.statuses.is_empty():
                _status_value.text = "—"
        else:
                var names: Array[String] = []
                for entry in ch.statuses:
                        names.append(String(entry.get("name", "?")))
                _status_value.text = ", ".join(names)

        _job_mage_label.text = Loc.t("Mage job at level %s") % Loc.t(String(ch.job_mage.get("rank", "?")))
        _job_fighter_label.text = Loc.t("Fighter job at level %s") % Loc.t(String(ch.job_fighter.get("rank", "?")))

        for stat_caption in _stat_values:
                (_stat_values[stat_caption] as Label).text = "%d" % ch.get(String(STAT_FIELDS[stat_caption]))
        for def_type in _defence_values:
                var value := ch.get_defence(String(def_type))
                (_defence_values[def_type] as Label).text = "—" if value <= 0 else "%d" % value


# ---------- События ----------

func _on_progress_changed(_id: String, _amount_or_level: int) -> void:
        _refresh()


func _on_active_changed(_index: int) -> void:
        _refresh()


# Кнопки (мануал стр. 9-11): Journal — P8 (JournalWindow поверх статистики);
# Equipment/Preview — P4, Spellbook/Alchemy — P7; все открываются ПОВЕРХ
# статистики (push в ModalStack): Esc закрывает подокно и возвращает
# статистику — то же поведение, что Options поверх EscMenu (решение P3/P4).
func _on_journal_pressed() -> void:
        if _journal_window != null:
                return
        _journal_window = (load("res://scripts/ui/JournalWindow.gd") as GDScript).new()
        add_child(_journal_window)
        ModalStack.push(_journal_window)
        _journal_window.connect("closed", _on_journal_window_closed)


func _on_journal_window_closed() -> void:
        _journal_window = null


func _on_equipment_pressed() -> void:
        if _equip_window != null:
                return
        _equip_window = (load("res://scripts/ui/EquipmentWindow.gd") as GDScript).new()
        add_child(_equip_window)
        ModalStack.push(_equip_window)
        _equip_window.connect("closed", _on_equip_window_closed)


func _on_equip_window_closed() -> void:
        _equip_window = null


func _on_preview_pressed() -> void:
        if _preview_window != null:
                return
        _preview_window = (load("res://scripts/ui/PreviewWindow.gd") as GDScript).new()
        add_child(_preview_window)
        ModalStack.push(_preview_window)
        _preview_window.connect("closed", _on_preview_window_closed)


func _on_preview_window_closed() -> void:
        _preview_window = null


# P7: книга заклинаний и алхимия открываются ПОВЕРХ StatsWindow (как
# Equipment/Preview — push в ModalStack; Esc закрывает подокно и возвращает
# статистику). Окна берут активного героя сами (Game.get_active_character()).
func _on_spellbook_pressed() -> void:
        if _spellbook_window != null:
                return
        _spellbook_window = (load("res://scripts/ui/SpellbookWindow.gd") as GDScript).new()
        add_child(_spellbook_window)
        ModalStack.push(_spellbook_window)
        _spellbook_window.connect("closed", _on_spellbook_window_closed)


func _on_spellbook_window_closed() -> void:
        _spellbook_window = null


func _on_alchemy_pressed() -> void:
        if _alchemy_window != null:
                return
        _alchemy_window = (load("res://scripts/ui/AlchemyWindow.gd") as GDScript).new()
        add_child(_alchemy_window)
        ModalStack.push(_alchemy_window)
        _alchemy_window.connect("closed", _on_alchemy_window_closed)


func _on_alchemy_window_closed() -> void:
        _alchemy_window = null


## P12 BLOCK 3: CareerWindow — поверх StatsWindow (как Spellbook/Alchemy).
func _on_jobs_pressed() -> void:
        if _career_window != null:
                return
        _career_window = (load("res://scripts/ui/CareerWindow.gd") as GDScript).new()
        add_child(_career_window)
        ModalStack.push(_career_window)
        _career_window.connect("closed", _on_career_window_closed)


func _on_career_window_closed() -> void:
        _career_window = null
