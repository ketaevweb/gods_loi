# Autoload DB — загрузчик JSON-данных из res://data/*.json.
# Правила проекта: без class_name; обращение по имени DB.
# Отсутствие папки/файла/битый JSON — push_warning, но игра не падает.
extends Node

## Таблицы: имя файла без расширения -> Dictionary (записи, проиндексированные по "id").
var tables: Dictionary = {}

## Кэш ItemData (P4): id -> ItemData; чистится в reload().
var _item_data_cache: Dictionary = {}


func _ready() -> void:
        reload()


## Повторно сканирует res://data и пересобирает все таблицы.
func reload() -> void:
        tables.clear()
        _item_data_cache.clear()
        var dir := DirAccess.open("res://data")
        if dir == null:
                # Папки может не быть (ранние этапы / пустой экспорт) — это не ошибка.
                push_warning("DB: папка res://data не найдена — таблицы данных не загружены.")
                return
        dir.list_dir_begin()
        var file_name := dir.get_next()
        while file_name != "":
                if not dir.current_is_dir() and file_name.get_extension().to_lower() == "json":
                        _load_table("res://data/" + file_name, file_name.get_basename())
                file_name = dir.get_next()
        dir.list_dir_end()


func _load_table(path: String, table_name: String) -> void:
        if not FileAccess.file_exists(path):
                push_warning("DB: файл не найден: %s" % path)
                return
        var text := FileAccess.get_file_as_string(path)
        if text.is_empty():
                # Пустой файл (например, .gitkeep-подобные) — пропускаем тихо.
                return
        var parsed: Variant = JSON.parse_string(text)
        if parsed == null:
                push_warning("DB: не удалось разобрать JSON: %s" % path)
                return
        if parsed is Dictionary:
                # Формат {id: запись} — как есть.
                tables[table_name] = parsed
        elif parsed is Array:
                # Формат [ {id: "...", ...}, ... ] — индексируем по полю "id".
                var by_id: Dictionary = {}
                for entry in parsed:
                        if entry is Dictionary and entry.has("id"):
                                by_id[String(entry["id"])] = entry
                        else:
                                push_warning("DB: запись без поля 'id' в %s — пропущена" % path)
                tables[table_name] = by_id
        else:
                push_warning("DB: неожиданный корневой тип JSON в %s (нужен Dictionary или Array)" % path)


## Возвращает таблицу целиком или пустой Dictionary, если её нет.
func get_table(table_name: String) -> Dictionary:
        var value: Variant = tables.get(table_name, {})
        if value is Dictionary:
                return value
        return {}


func get_item(id: String) -> Dictionary:
        return _get_by_id("items", id)


## Сырая запись items.json -> ItemData с кэшем (P4). Неизвестный id -> null:
## вызывающий код обязан обрабатывать null и использовать плейсхолдер (правило 5).
func get_item_data(id: String) -> ItemData:
        if id.is_empty():
                return null
        if _item_data_cache.has(id):
                return _item_data_cache[id]
        var raw := get_item(id)
        if raw.is_empty():
                return null
        var item := ItemData.from_dict(raw)
        _item_data_cache[id] = item
        return item


func get_character(id: String) -> Dictionary:
        return _get_by_id("characters", id)


func get_enemy(id: String) -> Dictionary:
        return _get_by_id("enemies", id)


func get_spell(id: String) -> Dictionary:
        return _get_by_id("spells", id)


func get_recipe(id: String) -> Dictionary:
        return _get_by_id("recipes", id)


func get_quest(id: String) -> Dictionary:
        return _get_by_id("quests", id)


func get_dialogue(id: String) -> Dictionary:
        return _get_by_id("dialogues", id)


func get_location(id: String) -> Dictionary:
        return _get_by_id("locations", id)


func _get_by_id(table_name: String, id: String) -> Dictionary:
        var table := get_table(table_name)
        if table.is_empty():
                return {}
        var value: Variant = table.get(id, {})
        if value is Dictionary:
                return value
        return {}
