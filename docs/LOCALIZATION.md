# LOCALIZATION — как устроена локализация (P10)

Состояние: **P10 завершён** — полная русская локализация слоем EN/RU с
переключателем в Options. По умолчанию `locale = "ru"`.

## Архитектура — СЛОЙ, не in-place

Решение P10 (зафиксировано в STATUS.md): английский остаётся **каноном** в
коде и `res://data/*.json`; русский живёт в двух JSON-словарях и подключается
на точках отображения. In-place-перевод отвергнут: он уничтожает fallback,
ломает старые тесты с английскими ассертами и откатывается только через git.

- **Ключ UI-строк** — английский литерал: `Loc.t("New Game")` -> «Новая игра».
- **Ключ данных** — `"<table>.<id>.<field>"`: `Loc.d("items", "iron_sword",
  "display_name")` -> «Железный меч» при ru, «Iron sword» при en.
- **Диалоги** — `Loc.dd(dlg, node, text)` / `Loc.do_(dlg, node, i, text)`.
- **Цели квестов** — `Loc.target_name(id)` (enemies -> items -> locations ->
  npcs -> prettify); шаблоны с двоеточием («Убить: %s — 3/5») — без
  согласования падежей.

## Файлы

| Файл | Что содержит |
|---|---|
| `scripts/util/Loc.gd` | class_name Loc: t/d/dd/do_/target_name/npc_instrumental/reload/set_locale/current_locale/missing_keys/reset_missing |
| `locale/strings_ru.json` | UI-литералы EN -> RU (347 ключей) |
| `locale/data_ru.json` | данные "<table>.<id>.<field>" -> RU (297 ключей) |
| `tests/test_p10_loc.gd` | 8 кейсов: t/d/dd/target_name, fallback+missing, полнота, русский UI, переключение, persist |

## Как работает

```gdscript
button.text = Loc.t("New Game")
label.text = Loc.t("Load: %.1f kg / %.1f kg") % [load, limit]
label.text = item.loc_name()   # внутри Loc.d("items", id, "display_name")
Loc.dd(dialogue_id, DialogueManager.current_node_id, node_text)
```

- **Locale** читается из Settings на КАЖДЫЙ вызов: смена языка применяется
  к окнам, открытым ПОСЛЕ смены (решение промпта «применить к новым окнам»).
- **Fallback**: ключа нет -> английский канон + push_warning РАЗ на ключ +
  учёт в missing_keys() (тест полноты требует пустого missing по всем таблицам).
- **Канон не тронут**: data/*.json остались английскими (check_p10); save-формат
  id-based не изменён.

## Переключатель языка

OptionsWindow -> секция «Язык / Language» -> OptionButton «Русский / English».
Названия языков НЕ локализуются (самореференция). Смена -> Loc.set_locale() ->
Settings.set_value("locale", ...) (debounce 250 мс) + Loc.reload().

## Кириллица в шрифте

Дефолтный шрифт Godot 4.7.2 (OpenSans SemiBold) содержит кириллицу —
скриншоты 01/03/08/40/42/52: «квадратиков» и обрезаний нет. Доп. шрифт
не подключался.

## Грамматика русского (решения P10)

- Objectives — шаблоны с двоеточием: «Убить: %s — 3/5», «Собрать: %s — 3/5»,
  «Поговорить: %s — 1/1», «Дойти до: %s — 1/1», «Победить и забрать: %s — %s — 1/1».
- Журнал «Разговор с ...» — творительный падеж из таблицы
  `npcs.<id>.display_name_instrumental` («Разговор с Алхимиком Мирой»),
  Loc.npc_instrumental(id, fallback); при en — номинатив.
- Level-up в журнале — отображаемое имя («Новый уровень: Эрвин достигает
  14 уровня.»); ассерт test_p8_journal обновлён на "Ervin" (был id).
- Единица маны в окнах — «МП» («4 МП»), единообразно с HP/MP шаблонами боя.

## Журнал и смена языка (не ретроактивно)

Записи журнала пишутся на ТЕКУЩЕМ языке в момент события; смена языка НЕ
переводит старые записи (выбран простой вариант промпта; структура
{type, key, params} потребовала бы миграции сейвов). Времена — игровое время
P9: «День 1, 06:19» (en: «Day 1, 06:19»).

## Тесты и локали

- TestRunner / PlaytestRunner выставляют Settings.values["locale"] = "en" в
  setup (до ветки regen-fixtures — фикстуры генерируются в каноне).
- test_p10_loc.gd переключает локаль ВНУТРИ кейсов и в teardown возвращает en.
- ScreenshotRunner выставляет locale = "ru" (скриншоты на русском).
- check_p10.py — 92 статические проверки.

## Как добавить новую строку

1. Обернуть в коде: `Assets.make_label(Loc.t("My new caption"), 15)`.
2. Добавить перевод в gen_locale.py (STRINGS) и выполнить
   `python3 scripts/gen_locale.py` (проверка полноты падает на пропусках).

## Как добавить новый язык

1. Скопировать strings_ru.json -> strings_<xx>.json, перевести.
2. Loc.gd: ветвление `== "en"` расширить (сейчас два языка — сознательное
   упрощение); Settings.DEFAULTS + OptionButton — добавить пункт.
