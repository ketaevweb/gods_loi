# TESTING — тестовая инфраструктура на реальном Godot (этап P4.5)

P4.5 добавил петлю обратной связи: агент проверяет парсинг и рантайм **реальным
движком** в песочнице, а не только gdtoolkit/зеркалами. Зеркала check_p*.py
сохранены (ловят данные) — покрытие двойное: Python = «правильные ли данные»,
GDScript-тесты = «правильно ли работает движок».

## Движок для тестов

- **Godot 4.7.2-stable.official.ed1daf0bf** — точная версия пользователя,
  официальный релиз существует в публичном репозитории.
- Бинарник лежит в **`vendor/godot/`** ВНЕ проекта (`/home/z/my-project/vendor/godot/`,
  на уровень выше `gods-loi-remake/`) — не попадает в `res://`, в git и в архивы.
  Символическая ссылка `/usr/local/bin/godot`. В `.gitignore` проекта добавлен
  `vendor/` на случай будущей релокации.
- Первая настройка: `godot --headless --import` в корне проекта (создаёт `.godot/`,
  не коммитится; при смене структуры данных повторять).

## Запуск тестов

```bash
cd gods-loi-remake
godot --headless --import                      # раз после структурных правок
godot --headless res://tests/TestRunner.tscn   # весь движок-прогон: ~0.6 c
python3 ../scripts/check_p1.py ...             # зеркала: check_p1..check_p4 (~1 c)
godot --headless --quit-after 60 res://scenes/Main.tscn   # smoke: 0 ошибок
```

- Exit code TestRunner: `0` — все зелёные, `1` — есть провалы (для скриптов/CI).
- Формат вывода: `[TEST] <имя>: PASS|FAIL (детали)`, в конце
  `SUMMARY: X/Y passed, Z failed` и список провалов.

## Архитектура

| Файл | Роль |
|---|---|
| `tests/TestRunner.gd` | Раннер (extends Node, запускается КАК СЦЕНА): скан-компиляция всех .gd, изоляция `Game.new_game()` перед модулем, SUMMARY, exit code |
| `tests/TestRunner.tscn` | Минимальная сцена-обёртка (единственное разрешённое исключение из «только Main.tscn»; check_p1 обновлён) |
| `tests/Assert.gd` | `class_name Assert`: assert_eq/true/false/approx/null/not_null + begin_case/end_case; провал = push_error + запись, НЕ прерывание |
| `tests/test_modal_stack.gd` | push/top/pop, вложенность, queue_free, автоочистка tree_exited |
| `tests/test_stats_formula.gd` | Ervin lvl 14 полным конвейером DB→Character→StatsFormula (±1%) + границы формул |
| `tests/test_items_data.gd` | items.json: 47 записей, типы/вес/урон/стаки/слоты; ItemData-парсинг; ссылки characters.json |
| `tests/test_inventory.gd` | add/remove/count, стаки, split 5→3+2, лимиты 35/65/95 kg, переполнение без потерь |
| `tests/test_equipment.gd` | двуручное↔щит, soul-bound, artifact1/2, iron_sword→melee+5 |
| `tests/test_save_load.gd` | save→мусор→load roundtrip; миграция старого сейва (поля вырезаны) |
| `tests/test_time.gd` | 06:00 старт, advance_time, rollover 23:59→00:00, границы ночи 5:59/6:00/18:59/19:00 |
| `tests/test_settings.gd` | set_value→файл→load_settings (с восстановлением исходных значений) |
| `tests/test_esc_hierarchy.gd` | ГЛАВНЫЙ: реальный TestBoot+окна, иерархия Esc, pickup/drop, RMB-clamp, SubViewport API, rebuild без задвоения, probe реального dispatch |

## Как добавить новый тест

1. Создать `tests/test_<тема>.gd` — `extends RefCounted`, метод `run_all()`
   (может быть `await`-корутиной), кейсы через `Assert.begin_case`/`end_case`.
2. Добавить путь в `MODULES` в `tests/TestRunner.gd`.
3. `gdparse tests/*.gd` → `godot --headless res://tests/TestRunner.tscn`.

## Симуляция ввода в headless

- **Реальный dispatch РАБОТАЕТ**: `Input.parse_input_event(InputEventAction)`
  доставляется в `_unhandled_input` окон/мира (probe в test_esc_hierarchy
  закрыл EscMenu настоящей доставкой события).
- Основной метод кейсов — прямые вызовы обработчиков
  (`window._unhandled_input(ev)`, `window.close()`, кнопочные колбэки) —
  детерминированно и без ожидания кадра; probe реального dispatch остаётся
  в наборе как контроль регрессии доставки ввода.
- НЕ работает осмысленно: LMB-drag-вращение, зум колесом, читаемость Label3D
  на фоне мира — только ручная приёмка.

## Известные ограничения headless

- SubViewport **рендерит чёрную картинку** (нет GPU-рендера): превью-текстуры
  проверяются на уровне API (`get_texture() != null`, `own_world_3d`,
  камера на месте), видимость модели — ручная приёмка.
- `get_mouse_position()` возвращает (0,0): RMB-позиция тестируется на clamp
  в границы экрана (UNVERIFIED #3 закрыт именно этим сценарием).
- `INF` нельзя сравнивать через abs-допуск (NaN): в тестах — прямое `== INF`.
- `add_child` в root недоступен в первый кадр _ready: TestRunner ждёт
  `process_frame` перед модулями.
- Модули — `RefCounted`: `free()` запрещён, ссылки просто отпускаются.
- Push_warning'ы негативных тестов (двойной push, null-push, миграция старого
  сейва — ровно одна строка на персонажа) — ОЖИДАЕМЫ и сами являются проверкой.

## Полный прогон (замер P4.5)

`godot --headless res://tests/TestRunner.tscn` ≈ 0.6 c (тёплый кэш) +
`check_p1..check_p4` ≈ 1 c. Итог P4.5: **39/39 PASS** (движок) +
check_p1 53/53, check_p2 81/81, check_p3 38/38, check_p4 134/134 (зеркала).
