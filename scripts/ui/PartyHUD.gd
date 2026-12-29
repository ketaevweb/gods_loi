# HUD партии (CanvasLayer) — мануал стр. 8: портреты партии внизу слева,
# золото внизу справа. Портреты: TextureRect через Assets.load_tex(portrait_path),
# без текстуры — цветной квадрат из portrait_color (правило 5 проекта).
# Клик по портрету — Game.set_active(i); работает при видимом курсоре
# (пауза или открытое окно статов), чтобы не менять героя случайно во время боя.
# Слой layer=2 между HUD (1) и StatsWindow (3) — см. PROJECT_MAP.
extends CanvasLayer

const SLOT_MIN_SIZE: Vector2 = Vector2(170.0, 76.0)
const PORTRAIT_SIZE: Vector2 = Vector2(56.0, 56.0)
const BAR_SIZE: Vector2 = Vector2(92.0, 10.0)

var _slots: Array[Dictionary] = []  # {panel, hp_bar, hp_value, mp_bar, mp_value, name_label, index}
var _gold_label: Label
var _active_style: StyleBoxFlat
var _inactive_style: StyleBoxFlat


func _ready() -> void:
        layer = 2
        _build_styles()
        _build_slots()
        _build_gold_label()
        Events.gold_changed.connect(_on_gold_changed)
        Events.active_character_changed.connect(_on_active_changed)
        _refresh_styles()
        _on_gold_changed(Game.gold)


# HP/MP меняются и без событий (heal/spend_mana) — обновляем бары каждый кадр
# (4 слота, дёшево). P7 (BLOCK 0.3): строка «локация | время | золото» тоже
# здесь (переехала из HUD-подсказок — теперь HUD держит только 2 строки клавиш).
func _process(_delta: float) -> void:
        _refresh_bars()
        _refresh_status_line()


# ---------- Построение ----------

func _build_styles() -> void:
        _active_style = StyleBoxFlat.new()
        _active_style.bg_color = Color(0.05, 0.08, 0.09, 0.85)
        _active_style.border_color = Color(0.9, 0.82, 0.55)
        _active_style.set_border_width_all(2)
        _active_style.set_corner_radius_all(4)
        _inactive_style = StyleBoxFlat.new()
        _inactive_style.bg_color = Color(0.05, 0.08, 0.09, 0.85)
        _inactive_style.border_color = Color(0.35, 0.35, 0.35)
        _inactive_style.set_border_width_all(1)
        _inactive_style.set_corner_radius_all(4)


func _build_slots() -> void:
        var root := Control.new()
        root.set_anchors_preset(Control.PRESET_FULL_RECT)
        root.mouse_filter = Control.MOUSE_FILTER_IGNORE
        add_child(root)

        var box := HBoxContainer.new()
        box.add_theme_constant_override("separation", 6)
        box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
        box.grow_horizontal = Control.GROW_DIRECTION_END
        box.grow_vertical = Control.GROW_DIRECTION_BEGIN
        box.offset_left = 12.0
        box.offset_bottom = -10.0
        root.add_child(box)

        for index in range(Game.party.size()):
                box.add_child(_make_slot(index))


func _make_slot(index: int) -> PanelContainer:
        var panel := PanelContainer.new()
        panel.custom_minimum_size = SLOT_MIN_SIZE
        panel.mouse_filter = Control.MOUSE_FILTER_STOP
        panel.add_theme_stylebox_override("panel", _inactive_style)
        panel.gui_input.connect(_on_slot_gui_input.bind(index))

        var content := HBoxContainer.new()
        content.add_theme_constant_override("separation", 8)
        content.mouse_filter = Control.MOUSE_FILTER_IGNORE
        panel.add_child(content)

        var ch := Game.party[index]

        var portrait := _make_portrait(ch)
        content.add_child(portrait)

        var info := VBoxContainer.new()
        info.add_theme_constant_override("separation", 2)
        info.mouse_filter = Control.MOUSE_FILTER_IGNORE
        info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        content.add_child(info)

        var name_label := Assets.make_label(ch.data.loc_name(), 14)
        name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
        info.add_child(name_label)

        var hp_bar := _make_bar(Color(0.75, 0.2, 0.2))
        var mp_bar := _make_bar(Color(0.25, 0.45, 0.8))
        info.add_child(hp_bar)
        info.add_child(mp_bar)

        _slots.append({
                "panel": panel,
                "hp_bar": hp_bar,
                "mp_bar": mp_bar,
                "index": index,
        })
        return panel


## Портрет: текстура по data.portrait_path, иначе цветной квадрат data.portrait_color.
func _make_portrait(ch: Character) -> Control:
        var texture := Assets.load_tex(ch.data.portrait_path)
        if texture != null:
                var rect := TextureRect.new()
                rect.texture = texture
                rect.custom_minimum_size = PORTRAIT_SIZE
                rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
                rect.stretch_mode = TextureRect.STRETCH_SCALE
                return rect
        var color_rect := ColorRect.new()
        color_rect.color = ch.data.portrait_color
        color_rect.custom_minimum_size = PORTRAIT_SIZE
        return color_rect


func _make_bar(fill_color: Color) -> ProgressBar:
        var bar := ProgressBar.new()
        bar.min_value = 0.0
        bar.max_value = 1.0
        bar.value = 0.0
        # ФИКС P5 (BLOCK 0): step=0 — без квантования (дефолтный step=0.01
        # округлял ratio hp/max_hp; поймано тестом stats_ui).
        bar.step = 0.0
        bar.show_percentage = false
        bar.custom_minimum_size = BAR_SIZE
        var bg := StyleBoxFlat.new()
        bg.bg_color = Color(0.0, 0.0, 0.0, 0.6)
        bg.border_color = Color(0.35, 0.35, 0.35)
        bg.set_border_width_all(1)
        var fill := StyleBoxFlat.new()
        fill.bg_color = fill_color
        bar.add_theme_stylebox_override("background", bg)
        bar.add_theme_stylebox_override("fill", fill)
        return bar


func _build_gold_label() -> void:
        var root := Control.new()
        root.set_anchors_preset(Control.PRESET_FULL_RECT)
        root.mouse_filter = Control.MOUSE_FILTER_IGNORE
        add_child(root)
        # Золото внизу справа (мануал стр. 8: "1000 Gold").
        _gold_label = Assets.make_label("", 18)
        _gold_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
        _gold_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
        _gold_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
        _gold_label.offset_right = -16.0
        _gold_label.offset_bottom = -10.0
        root.add_child(_gold_label)


# ---------- Обновление ----------

func _refresh_bars() -> void:
        for slot in _slots:
                var index := int(slot["index"])
                if index >= Game.party.size():
                        continue
                var ch := Game.party[index]
                var hp_bar: ProgressBar = slot["hp_bar"]
                var mp_bar: ProgressBar = slot["mp_bar"]
                hp_bar.value = 1.0 if ch.max_hp <= 0 else clampf(float(ch.hp) / float(ch.max_hp), 0.0, 1.0)
                mp_bar.value = 1.0 if ch.max_mp <= 0 else clampf(float(ch.mp) / float(ch.max_mp), 0.0, 1.0)


func _refresh_styles() -> void:
        for slot in _slots:
                var panel: PanelContainer = slot["panel"]
                var is_active := int(slot["index"]) == Game.active_index
                panel.add_theme_stylebox_override("panel", _active_style if is_active else _inactive_style)


# ---------- События и клики ----------

func _on_gold_changed(value: int) -> void:
        _gold_label.text = Loc.t("%d Gold") % value
        _refresh_status_line()


## P7 (BLOCK 0.3): строка статуса «Локация | 12:34, день N | N Gold» внизу справа.
## Время/локация переехали сюда из HUD-подсказок (см. WorldRoot._update_hud).
func _refresh_status_line() -> void:
        if _gold_label == null:
                return
        var location_name := Game.current_location
        var scene := LocationManager.current_scene
        if scene != null and scene.location_data != null:
                location_name = scene.location_data.loc_name()
        var day_night := "ночь" if Game.is_night() else "день"
        _gold_label.text = Loc.t("%s | %02d:%02d, день %d (%s) | %d Gold") % [
                        location_name, Game.get_hour(), Game.get_minute(), Game.day,
                        day_night, Game.gold]


func _on_active_changed(_index: int) -> void:
        _refresh_styles()


func _on_slot_gui_input(event: InputEvent, index: int) -> void:
        var mb := event as InputEventMouseButton
        if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
                return
        # Курсор должен быть виден: в обычном режиме мышь захвачена и клики идут
        # «из центра экрана» — случайные смены героя недопустимы.
        if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
                return
        Game.set_active(index)
