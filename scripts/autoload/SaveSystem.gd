# Autoload SaveSystem — слоты сохранений в user://saves.
# Правила проекта: без class_name; обращение по имени SaveSystem.
# Битый/отсутствующий JSON — push_warning и return false, игра не падает.
extends Node

const SAVE_DIR: String = "user://saves"
const SAVE_VERSION: int = 1
const AUTOSAVE_SLOT: int = 0  # слот 0 — автосейв (мануал, p.7)
const MANUAL_SLOTS: int = 5   # слоты 1..5 — ручные сохранения
const MAX_SLOTS: int = 1 + MANUAL_SLOTS


func _ready() -> void:
        if not DirAccess.dir_exists_absolute(SAVE_DIR):
                var err := DirAccess.make_dir_recursive_absolute(SAVE_DIR)
                if err != OK:
                        push_warning("SaveSystem: не удалось создать папку %s (код %d)" % [SAVE_DIR, err])


func _slot_path(slot: int) -> String:
        return "%s/slot_%d.json" % [SAVE_DIR, slot]


func save_slot(slot: int) -> bool:
        var data := {
                "version": SAVE_VERSION,
                "timestamp": Time.get_datetime_string_from_system(),
                "game": Game.serialize(),
        }
        var file := FileAccess.open(_slot_path(slot), FileAccess.WRITE)
        var ok := file != null
        if file != null:
                file.store_string(JSON.stringify(data, "\t"))
        BlackBox.log("save", {"slot": slot, "ok": ok})
        BlackBox.flush()  # сейв — точка фиксации: буфер журнала на диск
        if not ok:
                push_warning("SaveSystem: не удалось открыть файл на запись: %s" % _slot_path(slot))
        return ok


func load_slot(slot: int) -> bool:
        var parsed: Variant = _read_slot_json(slot)
        if parsed == null or not (parsed is Dictionary):
                push_warning("SaveSystem: слот %d отсутствует или повреждён" % slot)
                BlackBox.log("load", {"slot": slot, "ok": false})
                return false
        var data: Dictionary = parsed
        var game_data: Variant = data.get("game", {})
        if not (game_data is Dictionary):
                push_warning("SaveSystem: слот %d не содержит данных игры" % slot)
                BlackBox.log("load", {"slot": slot, "ok": false})
                return false
        Game.deserialize(game_data)
        Events.game_loaded.emit()
        BlackBox.log("load", {"slot": slot, "ok": true})
        BlackBox.flush()
        return true


## Автосейв в слот 0. Выполняется только при включённой опции autosave.
## Триггер «появился в новой локации» подключится на этапе локаций (мануал, p.7).
func autosave() -> bool:
        if not bool(Settings.get_value("autosave")):
                return false
        return save_slot(AUTOSAVE_SLOT)


## Список всех слотов для будущего UI загрузки: {slot, timestamp, exists, location, day}.
func list_saves() -> Array[Dictionary]:
        var result: Array[Dictionary] = []
        for slot in range(MAX_SLOTS):
                var entry := {
                        "slot": slot,
                        "timestamp": "",
                        "exists": false,
                        "location": "",
                        "day": 0,
                }
                if slot_exists(slot):
                        entry["exists"] = true
                        var parsed: Variant = _read_slot_json(slot)
                        if parsed is Dictionary:
                                entry["timestamp"] = String(parsed.get("timestamp", ""))
                                var game_data: Variant = parsed.get("game", {})
                                if game_data is Dictionary:
                                        entry["location"] = String(game_data.get("current_location", ""))
                                        entry["day"] = int(game_data.get("day", 0))
                result.append(entry)
        return result


func slot_exists(slot: int) -> bool:
        return FileAccess.file_exists(_slot_path(slot))


## Удаляет файл слота (кнопка Delete в SaveLoadWindow, P3).
## false — слот отсутствовал или файл удалить не удалось.
func delete_slot(slot: int) -> bool:
        if not slot_exists(slot):
                push_warning("SaveSystem.delete_slot: слот %d отсутствует" % slot)
                BlackBox.log("delete", {"slot": slot, "ok": false})
                return false
        var err := DirAccess.remove_absolute(ProjectSettings.globalize_path(_slot_path(slot)))
        if err != OK:
                push_warning("SaveSystem.delete_slot: не удалось удалить %s (код %d)" % [_slot_path(slot), err])
                BlackBox.log("delete", {"slot": slot, "ok": false})
                return false
        BlackBox.log("delete", {"slot": slot, "ok": true})
        return true


## Возвращает разобранный JSON слота или null (файл отсутствует/пуст/битый).
func _read_slot_json(slot: int) -> Variant:
        var path := _slot_path(slot)
        if not FileAccess.file_exists(path):
                return null
        var text := FileAccess.get_file_as_string(path)
        if text.is_empty():
                return null
        return JSON.parse_string(text)
