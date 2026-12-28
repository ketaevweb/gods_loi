# Autoload BlackBox — чёрный ящик: журнал последних действий игры (P4.6).
# Правила проекта: без class_name; обращение по имени BlackBox.
#
# НАЗНАЧЕНИЕ: при баг-репорте игрок/тестировщик прикладывает dump_tail() —
# видно последние ~15 действий до сбоя (equip → drop → save...). Инструмент для
# P5+: location.enter, npc.interact, dialogue.start, battle.start/end — по мере
# появления. НЕ эмитит Events-сигналы (никаких циклов и лишней нагрузки).
#
# ПОРЯДОК АВТОЗАГРУЗКИ (project.godot): ..., ModalStack, BlackBox, SaveSystem, ...
# — BlackBox не зависит от SaveSystem/Audio; Game/ModalStack пишут в него уже
# после полного старта autoload-цепочки, поэтому null-ссылок нет.
#
# РЕШЕНИЕ ПО ЗАПИСИ (P4.6, задокументировано): каждая строка пишется на диск
# СРАЗУ (append через FileAccess READ_WRITE + seek в конец) — журнал выживает
# краш. Цена — открытие файла на вызов: при 8–10 действиях/с это дёшево;
# при бое (>1000 вызовов/с, P6) переключаемся на буферизацию + flush() на
# save/load — метод flush() уже есть, политика меняется одним местом.
#
# РОТАЦИЯ: при старте, если blackbox.log > 1 МБ → переименовать в blackbox.log.1
# (один резервный файл), текущий журнал начинается с нуля. Каждый запуск —
# свой журнал: старые строки НЕ читаются в память (решение P4.6).
extends Node

const LOG_PATH: String = "user://blackbox.log"
const ROTATE_PATH: String = "user://blackbox.log.1"
const MAX_LINES: int = 500              # кольцевой буфер в памяти и в файле
const MAX_FILE_BYTES: int = 1048576     # 1 МБ — порог ротации при старте

var _lines: Array[String] = []


func _ready() -> void:
        _rotate_if_needed()
        # Каждый запуск — свой журнал: truncate/создать. Старые строки не читаем.
        var file := FileAccess.open(LOG_PATH, FileAccess.WRITE)
        if file == null:
                push_warning("BlackBox: не удалось открыть журнал %s на запись" % LOG_PATH)


# ---------- Публичный API ----------

## Записать событие. data — ПЛОСКИЙ словарь (String/int/float/bool); сложные
## значения приводятся к str() (Vector3 — к "x/y/z" без пробелов).
## Формат строки: "[HH:MM:SS.mmm] event_name k1=v1 k2=v2 ..." (реальное время).
func log(event_name: String, data: Dictionary = {}) -> void:
        var line := "[%s] %s" % [_timestamp(), event_name]
        if not data.is_empty():
                var parts := PackedStringArray()
                for key in data.keys():
                        parts.append("%s=%s" % [String(key), _flat_value(data[key])])
                line += " " + " ".join(parts)
        _lines.append(line)
        if _lines.size() > MAX_LINES:
                _lines.pop_front()
                # Кольцо переполнилось: файл перезаписывается из буфера — на диске
                # тоже не больше MAX_LINES строк (иначе файл рос бы бесконечно).
                flush()
        else:
                _append_to_disk(line)


## Последние n строк журнала (по умолчанию 100) — для баг-репорта.
func dump_tail(n: int = 100) -> String:
        var count := mini(n, _lines.size())
        var tail: Array[String] = []
        for i in range(_lines.size() - count, _lines.size()):
                tail.append(_lines[i])
        return "\n".join(tail)


## Очистить буфер и файл (используется тестами).
func clear() -> void:
        _lines.clear()
        var file := FileAccess.open(LOG_PATH, FileAccess.WRITE)
        if file == null:
                push_warning("BlackBox.clear: не удалось перезаписать %s" % LOG_PATH)


## Принудительная запись буфера на диск (вызывается SaveSystem на save/load).
## При текущей политике «каждая строка сразу» — консистентная перезапись файла
## из буфера; при смене политики на буферизацию (P6) станет обязательной точкой.
func flush() -> void:
        var file := FileAccess.open(LOG_PATH, FileAccess.WRITE)
        if file == null:
                push_warning("BlackBox.flush: не удалось перезаписать %s" % LOG_PATH)
                return
        for line in _lines:
                file.store_line(line)


# ---------- Внутреннее ----------

func _timestamp() -> String:
        var t := Time.get_time_string_from_system()  # "HH:MM:SS"
        var ms := int(round(fmod(Time.get_unix_time_from_system(), 1.0) * 1000.0)) % 1000
        return "%s.%03d" % [t, ms]


func _flat_value(value: Variant) -> String:
        if value is Vector3:
                return "%.1f/%.1f/%.1f" % [value.x, value.y, value.z]
        return str(value)  # String/int/float/bool — плоские представления GDScript


func _append_to_disk(line: String) -> void:
        var file: FileAccess = null
        if FileAccess.file_exists(LOG_PATH):
                file = FileAccess.open(LOG_PATH, FileAccess.READ_WRITE)
        else:
                file = FileAccess.open(LOG_PATH, FileAccess.WRITE)
        if file == null:
                # Диск недоступен — журнал продолжает жить в памяти (dump_tail работает).
                return
        file.seek(file.get_length())
        file.store_line(line)


func _rotate_if_needed() -> void:
        if not FileAccess.file_exists(LOG_PATH):
                return
        var probe := FileAccess.open(LOG_PATH, FileAccess.READ)
        if probe == null:
                return
        var too_big := probe.get_length() > MAX_FILE_BYTES
        probe = null
        if not too_big:
                return
        var err := DirAccess.rename_absolute(
                        ProjectSettings.globalize_path(LOG_PATH),
                        ProjectSettings.globalize_path(ROTATE_PATH))
        if err != OK:
                push_warning("BlackBox: ротация %s не удалась (код %d)" % [LOG_PATH, err])
