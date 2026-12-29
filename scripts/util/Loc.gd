# class_name Loc — статическая утилита локализации (P10).
# Решение P10 (зафиксировано в docs/LOCALIZATION.md): СЛОЙ, не in-place —
# английский остаётся каноном в коде и res://data/*.json, русский живёт в
# res://locale/*.json и подключается на отображении.
#   Loc.t("English literal")            — UI-строки; ключ = английская строка.
#   Loc.d(table, id, field [, fallback])— данные; ключ = "<table>.<id>.<field>".
#   Loc.dd(dlg, node, text) / Loc.do_(dlg, node, i, text) — тексты диалогов.
#   Loc.target_name(id)                 — человекочитаемое имя цели objective.
# Locale хранится в Settings ("locale": "ru" (default) | "en").
# Fallback: отсутствующий перевод -> английский канон + push_warning РАЗ на
# ключ (спам-гвард) + учёт в missing_keys() для теста полноты (test_p10_loc).
# Тесты: TestRunner выставляет Settings.values["locale"]="en" в setup —
# 200 существующих тестов с английскими ассертами остаются зелёными;
# русский покрывается отдельным модулем test_p10_loc.gd.
# Журнал: записи пишутся в момент события на ТЕКУЩЕМ locale; смена языка
# НЕ ретроактивна (решение P10, см. LOCALIZATION.md).
class_name Loc
extends RefCounted

const STRINGS_PATH: String = "res://locale/strings_ru.json"
const DATA_PATH: String = "res://locale/data_ru.json"

static var _strings: Dictionary = {}   # "English literal" -> "Русский"
static var _data: Dictionary = {}      # "items.iron_sword.display_name" -> "Железный меч"
static var _loaded: bool = false
static var _missing: Dictionary = {}   # ключи без перевода (тест полноты)


# ---------- Locale ----------

## Текущий язык. Читается из Settings КАЖДЫЙ вызов (без кеша) — смена языка
## в Options применяется к новым окнам немедленно, reload() не обязателен.
static func current_locale() -> String:
        var value: Variant = Settings.get_value("locale")
        var locale := "ru" if value == null else String(value)
        return locale if locale == "en" or locale == "ru" else "ru"


## Смена языка через Settings (с debounce-записью и events.settings_changed).
static func set_locale(locale: String) -> void:
        Settings.set_value("locale", "en" if locale == "en" else "ru")
        reload()


## Перечитать оба словаря (при смене языка; словари от языка не зависят,
## но вызов оставлен по контракту промпта — «мусорные» ключи сбрасываются).
static func reload() -> void:
        _strings.clear()
        _data.clear()
        _loaded = false


# ---------- Чтение словарей ----------

static func _load_all() -> void:
        if _loaded:
                return
        _loaded = true
        _strings = _read_json(STRINGS_PATH)
        _data = _read_json(DATA_PATH)


static func _read_json(path: String) -> Dictionary:
        if not FileAccess.file_exists(path):
                push_warning("Loc: файл не найден: %s" % path)
                return {}
        var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
        if parsed is Dictionary:
                return parsed
        push_warning("Loc: повреждённый JSON: %s" % path)
        return {}


# ---------- UI-строки ----------

## Английский литерал -> перевод при locale=ru; en -> литерал как есть.
static func t(en_text: String) -> String:
        if current_locale() == "en":
                return en_text
        _load_all()
        if _strings.has(en_text):
                return String(_strings[en_text])
        _mark_missing(en_text)
        return en_text


# ---------- Данные ----------

## Поле данных: канон в DB (res://data/<table>.json), перевод в data_ru.json.
## fallback — значение, если записи нет и в DB (напр. таблица "npcs" в DB
## отсутствует — имена NPC лежат в def-словарях locations.json).
static func d(table: String, id: String, field: String, fallback: String = "") -> String:
        var raw := _raw(table, id, field)
        if raw.is_empty():
                raw = fallback
        if current_locale() == "en":
                return raw
        _load_all()
        var key := "%s.%s.%s" % [table, id, field]
        if _data.has(key):
                return String(_data[key])
        _mark_missing(key)
        return raw


## Сырое английское значение из DB (пустая строка — записи нет).
static func _raw(table: String, id: String, field: String) -> String:
        var table_data: Dictionary = DB.get_table(table)
        if table_data.is_empty():
                return ""
        var record: Variant = (table_data as Dictionary).get(id, {})
        if record is Dictionary:
                return String((record as Dictionary).get(field, ""))
        return ""


# ---------- Тексты диалогов (dialogues.json) ----------

## Текст узла диалога. Ключ data_ru: "dialogues.<dlg>.node.<node>.text".
static func dd(dialogue_id: String, node_id: String, en_text: String) -> String:
        if current_locale() == "en":
                return en_text
        _load_all()
        var key := "dialogues.%s.node.%s.text" % [dialogue_id, node_id]
        if _data.has(key):
                return String(_data[key])
        _mark_missing(key)
        return en_text


## Текст опции диалога. Ключ: "dialogues.<dlg>.node.<node>.option_<i>".
static func do_(dialogue_id: String, node_id: String, option_index: int, en_text: String) -> String:
        if current_locale() == "en":
                return en_text
        _load_all()
        var key := "dialogues.%s.node.%s.option_%d" % [dialogue_id, node_id, option_index]
        if _data.has(key):
                return String(_data[key])
        _mark_missing(key)
        return en_text


# ---------- Имена целей objectives ----------

## Человекочитаемое имя цели objective (kill/collect/talk/reach):
## enemies -> items -> locations -> npcs (data_ru) -> prettified id.
static func target_name(id: String) -> String:
        if id.is_empty():
                return "?"
        for table in ["enemies", "items", "locations"]:
                var raw := _raw(table, id, "display_name")
                if not raw.is_empty():
                        return d(table, id, "display_name", raw)
        var pretty := id.replace("_", " ")
        var en := pretty[0].to_upper() + pretty.substr(1)
        return d("npcs", id, "display_name", en)


## P10: имя NPC в творительном падеже (журнал «Разговор с ...»).
## en -> fallback (номинатив); ru -> npcs.<id>.display_name_instrumental.
static func npc_instrumental(id: String, fallback: String) -> String:
        if current_locale() == "en":
                return fallback
        _load_all()
        var key := "npcs.%s.display_name_instrumental" % id
        if _data.has(key):
                return String(_data[key])
        return fallback


# ---------- Полнота (тесты) ----------

## Ключи, запрошенные без перевода с последнего reset_missing().
static func missing_keys() -> Array[String]:
        var out: Array[String] = []
        for key in _missing:
                out.append(String(key))
        out.sort()
        return out


static func reset_missing() -> void:
        _missing.clear()


static func _mark_missing(key: String) -> void:
        if _missing.has(key):
                return
        _missing[key] = true
        push_warning("Loc: нет перевода для '%s'" % key)
