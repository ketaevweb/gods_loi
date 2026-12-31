# Autoload Settings — настройки игры и Input Map, создаваемый кодом.
# Правила проекта: без class_name; обращение по имени Settings.
# Секция [input] в project.godot отсутствует — все действия регистрируются здесь в _ready().
extends Node

## Значения по умолчанию (мануал, p.6 CONTROLS AND OPTIONS).
const DEFAULTS: Dictionary = {
                                                                "autosave": true,          # автосейв при появлении в новой локации (p.7)
                                                                "post_process": true,      # post process effect
                                                                "battle_cam_anim": true,   # battle camera animation
                                                                "edge_scroll": true,       # scroll on screen border
                                                                "footsteps": true,         # footsteps sound
                                                                "vol_music": 0.8,          # громкость музыки
                                                                "vol_sfx": 0.8,            # громкость sfx
                                                                "vol_voice": 0.8,          # громкость speech
                                                                "brightness": 1.0,         # яркость
                                                                "difficulty": 1,           # 0 Easy, 1 Normal, 2 Hard
                                                                "mouse_sens": 0.02,        # чувствительность мыши
                                                                "battle_anim_speed": 1.0,  # P11: скорость анимаций боя (0.5/1/2/4)
                                                                "locale": "ru",            # P10: язык интерфейса ("ru" | "en")
                                                                "level_up_mode": "auto",   # P12: распределение очков ("auto" | "manual")
                                                                # P13 BLOCK 1: инвентарь — сортировка и фильтр (search эфемерный, НЕ сохраняется).
                                                                "inventory_sort": "name_asc",   # name_asc|name_desc|type|weight_asc|weight_desc|value_asc|value_desc
                                                                "inventory_filter": "all",      # all|weapons|armor|potions|ingredients|food|misc
                                                                # P13 BLOCK 3: авто-подкрепление (порог в % шкалы food/water).
                                                                "auto_consume_food": true,
                                                                "auto_consume_threshold": 25,   # 10..50, шаг 5
                                                                # P13 BLOCK 5: масштаб интерфейса (допустимые 0.75/1.0/1.25/1.5).
                                                                "ui_scale": 1.0,
                                                                # P13 BLOCK 4: оверрайды клавиш {action: [physical_keycode,...]};
                                                                # отсутствует/пусто -> DEFAULT_KEYBINDS. См. set_keybind/reset_keybinds.
                                                                "keybinds": {},
}

const SETTINGS_PATH: String = "user://settings.json"
const DIFFICULTY_NAMES: Array[String] = ["Easy", "Normal", "Hard"]
# P13 BLOCK 5: допустимые масштабы интерфейса (OptionButton в Options → Video).
const UI_SCALE_VALUES: Array[float] = [0.75, 1.0, 1.25, 1.5]

## P9 (техдолг P3): запись файла откладывается на DEBOUNCE_DELAY секунд.
## Слайдеры дёргают set_value десятки раз в секунду — раньше каждый вызов
## писал user://settings.json. Теперь: первый set_value запускает таймер,
## последующие перезапускают; срабатывание — save_settings(). Значения в
## памяти (values) доступны СРАЗУ, откладывается только диск.
const DEBOUNCE_DELAY: float = 0.25

## Текущие значения (поверх DEFAULTS; ключи из файла настроек).
var values: Dictionary = {}

var _debounce_timer: Timer = null


func _ready() -> void:
                                                                _register_input_map()
                                                                load_settings()
                                                                apply_all()
                                                                _debounce_timer = Timer.new()
                                                                _debounce_timer.one_shot = true
                                                                _debounce_timer.wait_time = DEBOUNCE_DELAY
                                                                _debounce_timer.timeout.connect(_on_debounce_timeout)
                                                                add_child(_debounce_timer)


func _exit_tree() -> void:
                                                                # Выход/закрытие игры — незаписанные изменения не теряем.
                                                                flush()


# ---------- Доступ к значениям ----------

func get_value(key: String) -> Variant:
                                                                if values.has(key):
                                                                                                                                return values[key]
                                                                return DEFAULTS.get(key, null)


func set_value(key: String, value: Variant) -> void:
                                                                values[key] = value
                                                                # P9: вместо немедленной записи — debounce (см. DEBOUNCE_DELAY).
                                                                if _debounce_timer != null:
                                                                                                                                _debounce_timer.start()
                                                                Events.settings_changed.emit()


## Отложенная запись сработала: файл актуален.
func _on_debounce_timeout() -> void:
                                                                save_settings()


## Немедленная запись отложенных изменений (тесты/exit).
## true — отложенная запись была и выполнена; false — нечего было писать.
func flush() -> bool:
                                                                if _debounce_timer == null or _debounce_timer.time_left <= 0.0:
                                                                                                                                return false
                                                                _debounce_timer.stop()
                                                                save_settings()
                                                                return true


func difficulty_name() -> String:
                                                                var idx: int = clampi(int(get_value("difficulty")), 0, DIFFICULTY_NAMES.size() - 1)
                                                                return DIFFICULTY_NAMES[idx]


# ---------- Сохранение/загрузку ----------

func save_settings() -> bool:
                                                                var file := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
                                                                if file == null:
                                                                                                                                push_warning("Settings: не удалось открыть файл на запись: %s" % SETTINGS_PATH)
                                                                                                                                return false
                                                                file.store_string(JSON.stringify(values, "\t"))
                                                                return true


func load_settings() -> bool:
                                                                values.clear()
                                                                if not FileAccess.file_exists(SETTINGS_PATH):
                                                                                                                                # Первый запуск — работаем на DEFAULTS, файл появится после первого set_value.
                                                                                                                                return false
                                                                var text := FileAccess.get_file_as_string(SETTINGS_PATH)
                                                                if text.is_empty():
                                                                                                                                push_warning("Settings: файл настроек пуст: %s" % SETTINGS_PATH)
                                                                                                                                return false
                                                                var parsed: Variant = JSON.parse_string(text)
                                                                if parsed == null or not (parsed is Dictionary):
                                                                                                                                push_warning("Settings: повреждённый файл настроек: %s — использую значения по умолчанию" % SETTINGS_PATH)
                                                                                                                                return false
                                                                values = parsed
                                                                return true


## Применяет настройки к движку. Вызывается и из _ready(), и после смены опций.
func apply_all() -> void:
                                                                # Громкости: шины Music/SFX/Voice создаёт autoload Audio ПОСЛЕ Settings,
                                                                # поэтому здесь bus_index == -1 безопасно пропускается; Audio применит сам.
                                                                _apply_volume("Music", float(get_value("vol_music")))
                                                                _apply_volume("SFX", float(get_value("vol_sfx")))
                                                                _apply_volume("Voice", float(get_value("vol_voice")))
                                                                # P13 BLOCK 5: масштаб интерфейса — Window.content_scale_factor (Godot 4,
                                                                # режим stretch canvas_items масштабирует ВСЁ содержимое, включая
                                                                # CanvasLayer-окна). Значение читается и в headless (для теста).
                                                                _apply_ui_scale()
                                                                # Остальные опции (post_process, battle_cam_anim, edge_scroll, footsteps,
                                                                # brightness, difficulty, mouse_sens, locale) читаются системами по мере надобности.


## P13 BLOCK 5: применить ui_scale к корневому окну. Невалидное значение
## (не из UI_SCALE_VALUES, напр. битый settings.json) — ОТКАЗ: сброс к 1.0
## (решение P13: OptionButton не даст невалидных, файл мог быть правлен руками).
func _apply_ui_scale() -> void:
                                                                var us := float(get_value("ui_scale"))
                                                                if not UI_SCALE_VALUES.has(us):
                                                                        us = 1.0
                                                                        values["ui_scale"] = us
                                                                var win := get_window()
                                                                if win != null:
                                                                        win.content_scale_factor = us


func _apply_volume(bus_name: String, linear: float) -> void:
                                                                var idx := AudioServer.get_bus_index(bus_name)
                                                                if idx == -1:
                                                                                                                                return
                                                                var v := clampf(linear, 0.0, 1.0)
                                                                AudioServer.set_bus_volume_db(idx, _linear_to_db_safe(v))
                                                                AudioServer.set_bus_mute(idx, v <= 0.001)


# -80 дБ вместо -inf, чтобы не видеть inf в микшере и не делить на ноль.
func _linear_to_db_safe(linear: float) -> float:
                                                                if linear <= 0.001:
                                                                                                                                return -80.0
                                                                return linear_to_db(linear)


# ---------- Input Map (только код, без секции [input]) ----------

# P13 BLOCK 4: перебиндиваемые действия (16, промпт; debug_* скрыты,
# rotate_camera — мышь hardcoded). ALT-модификатор фиксирован ЗА ДЕЙСТВИЕМ
# (stats/formation/quests/journal/world_map/local_map/camp — ALT+клавиша,
# мануал p.8) — перебинд назначает клавишу, ALT сохраняется (решение P13).
const REBINDABLE_ACTIONS: Array[String] = [
        "move_up", "move_down", "move_left", "move_right", "interact",
        "inventory", "stats", "formation", "quests", "journal", "world_map",
        "local_map", "camp", "pause", "run", "help",
]
const ALT_ACTIONS: Array[String] = ["stats", "formation", "quests", "journal", "world_map", "local_map", "camp"]
const DEFAULT_KEYBINDS: Dictionary = {
        "move_up": [KEY_W, KEY_UP],
        "move_down": [KEY_S, KEY_DOWN],
        "move_left": [KEY_A, KEY_LEFT],
        "move_right": [KEY_D, KEY_RIGHT],
        "interact": [KEY_E],           # ЛКМ остаётся hardcoded (решение P13)
        "inventory": [KEY_I, KEY_TAB],
        "stats": [KEY_I],
        "formation": [KEY_F],
        "quests": [KEY_Q],
        "journal": [KEY_J],
        "world_map": [KEY_W],
        "local_map": [KEY_M],
        "camp": [KEY_C],
        "pause": [KEY_ESCAPE],
        "run": [KEY_SHIFT],
        "help": [KEY_F1],
}

## Слияние дефолтов с оверрайдами values["keybinds"] ({action: [keycode,...]}).
func effective_keybinds() -> Dictionary:
        var overrides: Variant = values.get("keybinds", null)
        var clean_overrides: Dictionary = overrides if overrides is Dictionary else {}
        var out := {}
        for action in DEFAULT_KEYBINDS:
                if clean_overrides.has(action):
                        var keys: Variant = clean_overrides[action]
                        if keys is Array and not (keys as Array).is_empty():
                                out[action] = (keys as Array).duplicate()
                                continue
                out[action] = (DEFAULT_KEYBINDS[action] as Array).duplicate()
        return out


## P13 BLOCK 4: назначить клавиши действию (замена ВСЕХ клавиш — UI даёт одну).
## false — действие не ребиндовится/список пуст/невалидный keycode.
func set_keybind(action: String, keys: Array) -> bool:
        if not REBINDABLE_ACTIONS.has(action):
                return false
        if keys.is_empty():
                return false
        var clean: Array = []
        for k in keys:
                var code := int(k)
                if code <= 0:
                        return false
                clean.append(code)
        var overrides: Variant = values.get("keybinds", null)
        var clean_overrides: Dictionary = overrides if overrides is Dictionary else {}
        clean_overrides[action] = clean
        set_value("keybinds", clean_overrides)
        _register_input_map()
        return true


## P13 BLOCK 4: вернуть все клавиши к дефолтам.
func reset_keybinds() -> void:
        set_value("keybinds", {})
        _register_input_map()


func _register_input_map() -> void:
        # P13: бинды из effective_keybinds (переживают перезапуск через
        # settings.json и применяются СРАЗУ при set_keybind — без перезапуска).
        var binds := effective_keybinds()
        for action in binds:
                var events: Array[InputEvent] = []
                for code in binds[action]:
                        events.append(_key(int(code), ALT_ACTIONS.has(String(action))))
                # interact: E ребиндуема, ЛКМ остаётся hardcoded (решение P13).
                if String(action) == "interact":
                        events.append(_mouse(MOUSE_BUTTON_LEFT))
                _define_action(action, events)
        # Не подлежащие ребинду (hardcoded, решение P13).
        _define_action("rotate_camera", [_mouse(MOUSE_BUTTON_RIGHT)])
        _define_action("debug_levelup", [_key(KEY_F9)])
        _define_action("debug_save", [_key(KEY_F10)])
        _define_action("debug_load", [_key(KEY_F11)])
        # Отладка времени (P5): F12 — +1 час для проверки дня/ночи (не в мануале).
        _define_action("debug_add_hour", [_key(KEY_F12)])


## Перезарагистрация действия с нуля: erase -> add -> add_event.
func _define_action(action_name: StringName, events: Array[InputEvent]) -> void:
                                                                if InputMap.has_action(action_name):
                                                                                                                                InputMap.erase_action(action_name)
                                                                InputMap.add_action(action_name)
                                                                for ev in events:
                                                                                                                                InputMap.action_add_event(action_name, ev)


func _key(physical: Key, with_alt: bool = false) -> InputEventKey:
                                                                var ev := InputEventKey.new()
                                                                ev.physical_keycode = physical
                                                                ev.alt_pressed = with_alt
                                                                return ev


func _mouse(button: MouseButton) -> InputEventMouseButton:
                                                                var ev := InputEventMouseButton.new()
                                                                ev.button_index = button
                                                                return ev
