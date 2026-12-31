# TESTING — тестовая инфраструктура на реальном Godot (этапы P4.5 + P4.6)

P4.5 добавил петлю обратной связи: агент проверяет парсинг и рантайм **реальным
движком** в песочнице, а не только gdtoolkit/зеркалами. Зеркала check_p*.py
сохранены (ловят данные) — покрытие двойное: Python = «правильные ли данные»,
GDScript-тесты = «правильно ли работает движок». **P4.6** добавил детерминизм,
скриншоты, BlackBox и golden saves — см. разделы ниже.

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
godot --headless --import                      # раз после структурных правок (и новых class_name)
godot --headless res://tests/TestRunner.tscn   # весь движок-прогон (~2 c)
godot --headless res://tests/TestRunner.tscn -- --seed=777   # CLI-детерминизм (56 + 1 кейс)
python3 checks/check_p1.py ...                 # зеркала: check_p1..check_p13 (~1 c)
python3 checks/check_rand.py                   # детерминизм: randf/randomize вне Game.gd/tests/ запрещены
python3 checks/gen_locale.py --check           # локаль: полнота + drift + код-юзадж Loc.t/Loc.d
godot --headless --quit-after 60 res://scenes/Main.tscn   # smoke: 0 ошибок
```

**Канон зеркал и генератора — `checks/` В РЕПО (P12, BLOCK 0):** `check_p1..p13.py`,
`check_rand.py`, `gen_locale.py` живут в git; копия в `/home/z/my-project/scripts/`
(вне репо) — legacy, может отставать. Пути в скриптах портабельны (от `__file__`,
fallback на старый абсолютный путь). `gen_locale.py` — генератор и валидатор:
- без аргументов: перегенерация `locale/strings_ru.json` + `locale/data_ru.json`
  из словарей-источников + валидация (полнота data/*.json, drift диска,
  статический скан литеральных `Loc.t(...)`/`Loc.d(...)` в `scripts/**`);
- `--check`: только валидация, без записи;
- `--fill-missing`: недостающие ключи кода записываются заглушками `TODO: ...`
  (временная мера — реальные переводы вносить в словари генератора).
- P12: статический скан поймал 2 хвоста P10 (`"Equipment — %s"`,
  `"%s %d/%d"`), добавлены переводы; runtime-тест полноты их не видел.

- Exit code TestRunner: `0` — все зелёные, `1` — есть провалы (для скриптов/CI).
- Формат вывода: `[TEST] <имя>: PASS|FAIL (детали)`, в конце
  `SUMMARY: X/Y passed, Z failed` и список провалов.
- Без `--seed` прогон даёт 56 кейсов; с `-- --seed=N` добавляется кейс CLI-детерминизма (57).

## Determinism (P4.6)

- **Единственный источник случайности в геймплее — `Game.rng`**
  (RandomNumberGenerator). Правило: `randf() / randf_range() / randi() /
  randi_range() / randomize()` в скриптах геймплея ЗАПРЕЩЕНЫ; исключения —
  `scripts/autoload/Game.gd` (точка входа) и `tests/`. Нарушения ловит зеркало
  `check_rand.py` (grep по res://scripts/; на P4.6 — 0 нарушений).
- **Seed**: `Game.new_game(seed)` — seed >= 0 детерминирован; seed < 0 (по
  умолчанию) — сначала CLI `--seed=N` (аргументы ПОСЛЕ `--`:
  `OS.get_cmdline_user_args()`, НЕ `get_cmdline_args()` — частая ошибка), иначе
  randomize. Применённый seed — `Game._seed_applied` (пишется в сейв).
- **Состояние в сейве**: `rng_state` сериализуется СТРОКОЙ (`str(rng.state)`) —
  uint64 в JSON-number теряет точность > 2^53; deserialize восстанавливает
  `rng.state = int(str(...))`. Старый сейв без поля — warning + randomize.
- **Как проверить воспроизводимость**: `godot --headless res://tests/TestRunner.tscn -- --seed=777`
  дважды — строка `[CLI_SEED] first_randf=…` должна совпасть (на P4.6:
  0.154416725039 == 0.154416725039).
- Тесты: test_determinism.gd (4 кейса: одинаковый seed, разные seed, _seed_applied,
  save/load сохраняет состояние — следующий randf == 4-й элемент эталона).

## Screenshots (P4.6)

- Раннер: `tests/ScreenshotRunner.tscn` + `ScreenshotRunner.gd` — ОТДЕЛЬНАЯ
  сцена (не TestRunner): не смешивает ассерты со скриншотами. Кладёт PNG в
  `user://screenshots/` (вне репо; в git не попадает), самопроверка кадра
  `[SHOT-CHK]` печатает число уникальных квантованных цветов (0–2 = одноцветный,
  4+ = осмысленный).
- **Реальный рендер (песочница)**: `xvfb-run -a` требует xauth (в песочнице
  нет) — рабочий способ:
  ```bash
  Xvfb :99 -screen 0 1280x720x24 -nolisten tcp &
  DISPLAY=:99 godot --rendering-method gl_compatibility --rendering-driver opengl3 \
      res://tests/ScreenshotRunner.tscn
  ```
  Mesa llvmpipe (software GL 4.5) даёт настоящие пиксели: на P4.6 все 9 скринов
  осмысленные (см. `download/screenshots_p4.6/`).
- **Headless**: `get_viewport().get_texture().get_image()` возвращает **null**
  (не чёрный PNG — проверено на 4.7.2); runner корректно доходит до конца —
  режим smoke, не визуальной приёмки.
- Сценарии: 01_menu, 02_world, 03_stats (Ervin lvl 14 — визуальное золотое
  доказательство калибровки для P6), 04_inventory (+04_inventory_preview —
  SubViewport), 05_equipment, 06_rmb_menu, 07_esc_menu, 08_options.
- **Добавить новый скриншот**: метод `_shot_<name>()` по образцу
  `_shot_esc_menu()` (открыть окно → `await _frames(N)` → `await shot("NN_name")`
  → закрыть через ModalStack.pop()) и вызов в `_run_all()`.
- Копия для пользователя: `cp user://screenshots/*.png …/download/screenshots_p4.6/`
  (в архив этапа — подпапкой `screenshots/`).

## BlackBox (P4.6) — журнал последних действий

- Autoload BlackBox (`user://blackbox.log`), формат строки
  `[HH:MM:SS.mmm] event_name k1=v1 k2=v2 …` (реальное время). Значения —
  плоские (String/int/float/bool); Vector3 → `x/y/z`.
- **Политика записи**: каждая строка на диск СРАЗУ (журнал выживает краш).
  При бое (P6, >1000 вызовов/с) — переключить на буфер: точка одна (`log()`),
  `flush()` уже вызывается на save/load. Кольцо MAX_LINES=500 — и в памяти,
  И в файле (при переполнении файл перезаписывается из буфера).
- Ротация: при старте, если журнал > 1 МБ → переименовать в `blackbox.log.1`
  (один резервный файл); каждый запуск — свой журнал (старые строки не читаются).
- **Как читать при баге**: открыть `user://blackbox.log` (или
  `BlackBox.dump_tail(100)` в отладке) — последние действия до сбоя:
  `equip … → inv.drop … → save …`. При баг-репорте P5+ прикладывать dump_tail.
- 17 точек интеграции: game.new_game, gold.add, time.day_change (только переход
  суток), party.set_active, save/load/delete, equip/unequip, inv.add/inv.drop,
  item.use, modal.push/modal.pop, escm.open/escm.close, ground.pickup/ground.drop.
- Тесты: test_blackbox.gd (7 кейсов: файл/формат/кольцо/dump_tail/интеграция/
  подбор через реальный input/ротация).

## Golden saves (P4.6) — фикстуры

- `res://tests/fixtures/*.json` — в РОВНО формате save_slot
  `{"version":1,"timestamp":…,"game":Game.serialize()}`: load_fixture ==
  «прочитать JSON и применить Game.deserialize» (консистентно с сейвами).
  Файлы коммитятся в git и попадают в архив (небольшие, стабильные).
- Состав: `fixture_start` (new_game 12345), `fixture_ervin_14` (Ervin lvl 14,
  30/10/18/45/21, Apprentice/Adept, food 65/water 88 — база боя P6),
  `fixture_mid_inventory` (Load 26.0/65 — weight-гейты/стаки),
  `fixture_p4_complete` (все типы + артефакты надеты), `fixture_old_p1_save`
  (миграция: id/level/hp/mp + без rng_state).
- Использование: `FixtureTool.load_fixture("fixture_ervin_14")` (или обёртка
  `TestRunner.load_fixture`), затем обычные ассерты по Game.party.
- Перегенерация после изменения Game/Character:
  `FixtureTool.generate_all()` (перезаписать файлы) — детерминированно
  (seed 12345, без randf()); in-memory вариант `generate_all(false)` — для
  сравнения без мутации репо. Тест test_fixtures проверяет: коммит == генератору.
- ВНИМАНИЕ на warnings прогона: fixture_old_p1_save даёт ОЖИДАЕМЫЕ warning'и
  (1 на игру про rng + 1 на персонажа про поля).

## Архитектура

| Файл | Роль |
|---|---|
| `tests/TestRunner.gd` | Раннер (extends Node, запускается КАК СЦЕНА): скан-компиляция всех .gd (`can_instantiate()`), изоляция `Game.new_game()` перед модулем, CLI-seed кейс при `-- --seed=N`, SUMMARY, exit code; `load_fixture`-обёртка |
| `tests/TestRunner.tscn` | Минимальная сцена-обёртка (единственное разрешённое исключение из «только Main.tscn»; check_p1 обновлён) |
| `tests/ScreenshotRunner.gd` + `.tscn` | **P4.6: визуальные доказательства** — 8 сценариев + SubViewport, shot()/shot_subviewport(), self-check пикселей; реальный рендер — Xvfb+GL, headless — null-кадры |
| `tests/Assert.gd` | `class_name Assert`: assert_eq/true/false/approx/null/not_null + begin_case/end_case; провал = push_error + запись, НЕ прерывание |
| `tests/FixtureTool.gd` | **P4.6: golden saves** — load_fixture/save_fixture/generate_all(write_to_disk); формат save_slot |
| `tests/test_determinism.gd` | **P4.6: seeded RNG** — одинаковый/разный seed, _seed_applied, save/load сохраняет состояние rng |
| `tests/test_blackbox.gd` | **P4.6: журнал** — файл/формат/кольцо 500/dump_tail/интеграция/подбор input'ом/ротация 1 МБ |
| `tests/test_fixtures.gd` | **P4.6: фикстуры** — все грузятся, Ervin-цифры ±10%, Load 25–28, типы/артефакты, миграция P1, детерминизм генерации |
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
3. Если новый `class_name` — прогнать `godot --headless --import` (кэш классов).
4. `gdparse tests/*.gd` → `godot --headless res://tests/TestRunner.tscn`
   → `python3 ../scripts/check_rand.py`.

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

- SubViewport **в headless**: `get_image()` основного viewport возвращает NULL
  (4.7.2) — скриншоты в headless невозможны; **под Xvfb+GL SubViewport рендерит
  настоящую картинку** (04_inventory_preview.png: капсула-плейсхолдер видна).
- `get_mouse_position()` возвращает (0,0): RMB-позиция тестируется на clamp
  в границы экрана (UNVERIFIED #3 закрыт именно этим сценарием).
- `INF` нельзя сравнивать через abs-допуск (NaN): в тестах — прямое `== INF`.
- `add_child` в root недоступен в первый кадр _ready: TestRunner ждёт
  `process_frame` перед модулями.
- Модули — `RefCounted`: `free()` запрещён, ссылки просто отпускаются.
- Push_warning'ы негативных тестов (двойной push, null-push, миграция старого
  сейва — ровно одна строка на персонажа, fixture_old_p1_save) — ОЖИДАЕМЫ и
  сами являются проверкой.
- Сломанный .gd в MODULES: load() возвращает неинстанцируемый ресурс —
  `.new()` на нём рвёт корутину раннера (зависание) — прогон защищён
  `can_instantiate()`-проверкой (P4.6).

## Полный прогон (замер P4.6)

`godot --headless res://tests/TestRunner.tscn` ≈ 2–3 c + check_p1..p4 +
check_rand ≈ 1–2 c. Итог P4.6: **56/56 PASS** (без seed), **57/57** (с
`-- --seed=777`), check_p1 **60/60**, check_p2 81/81, check_p3 38/38,
check_p4 134/134, check_rand 0 нарушений. Скриншоты: 9/9 осмысленные
(Xvfb+GL llvmpipe), прогон ~10 c.


## Playtest (P5/P6/P7) — сценарии полного флоу

    godot --headless res://tests/PlaytestRunner.tscn -- --scenario=p5
    godot --headless res://tests/PlaytestRunner.tscn -- --scenario=p6
    godot --headless res://tests/PlaytestRunner.tscn -- --scenario=p7  # P7: торговля→обучение→крафт→книга→бой→сейв
    godot --headless res://tests/PlaytestRunner.tscn -- --scenario=p13 # P13: inventory QoL→fast travel→F12 auto-consume→rebind→ui scale→сейв/лоад

Отличие от TestRunner: гоняет РЕАЛЬНЫЙ WorldRoot (как после New Game) и шлёт
ввод через `InputEventAction` + `Input.parse_input_event` (доставка в headless
доказана зондом P4.5). 8 кейсов: new_game → замок+autosave → NPC-диалог (E,
Esc) → переход в лес через exit (+autosave) → Alt+M → Alt+W → F12×13 (ночь,
фонари) → животное → save/load roundtrip. Exit code: 0/1. Сценарий —
`tests/playtest_p5.gd` (запуск: PlaytestRunner.gd читает `-- --scenario=<имя>`).

## Перегенерация фикстур (P4.6 → флаг P5)

    godot --headless res://tests/TestRunner.tscn -- --regen-fixtures

Пишет `res://tests/fixtures/*.json` и выходит. ВАЖНО: фикстуры нельзя
перегенерировать в режиме `--script` — там нет автозагрузок, FixtureTool не
скомпилируется (Identifier not found: Game — проверено). После изменения
Game.serialize()/Character перегенерировать и коммитить (тест фикстур
сравнивает коммит с генератором).

## Кэш class_name (P5)

Новые class_name-файлы НЕ видны headless-прогонам до импорта: Godot хранит
глобальный реестр классов в `.godot/global_script_class_cache.cfg`, обновляется
только редактором/`--import`. Симптом: «Parse Error: Identifier not declared»
на классах, которых точно создали. Лечение:

    godot --headless --import --path .

(потом TestRunner/PlaytestRunner/ScreenshotRunner как обычно).


## P6 — бой: что знать при прогоне

- **Кнопки боя в playtest/скриншотах** жмутся через ТЕ ЖЕ обработчики, что и клики (`battle._ui._on_attack_pressed()`, `_on_target_chosen(idx)`, `battle._on_player_action_chosen({...})`) — симуляция мыши в headless ненадёжна (P4.5 probe: клавиши да, мышь нет). Путь ввода один и тот же.
- **mouse_mode в headless не наблюдаем**: DisplayServer-stub всегда возвращает 0 (MOUSE_MODE_VISIBLE) — ассерты «мышь видима/захвачена» невозможны; проверяются наблюдаемые эффекты (HUD/игрок скрыты). Ручная приёмка — UNVERIFIED Р6.
- **Экран конца боя показывается ПОСЛЕ анимации** добивающего удара (`_pending_end` в BattleScene; battle_ended приходит РАНЬШЕ action_resolved) — в тестах ждать `_end_root.visible` опросом (`_wait_end_screen`, до 120 кадров), не мгновенно.
- **defeat-сценарий делается детерминированным**: ослабить героя (str 1, vit 1) И СНЯТЬ ОРУЖИЕ — рукопашная 27 (крит 40) < 70 hp клирика при любых бросках; с мечом крит-ваншот давал VICTORY (BlackBox-диагностика P6).
- **Кадры и анимации при llvmpipe**: 1 кадр ≈ 0.1 c; попап урона создаётся в кадре N и рендерится в N+1 — скриншот «момента» = ровно 1 await-кадр после action_resolved.
- **class_name-кэш**: после добавления новых class_name-файлов (P6: EnemyData/Battle*/EnemyAI/BalanceSimulator/EnemyPlaceholder) нужен прогон `godot --headless --import` — иначе TestRunner виснет на «Identifier not found» (известно с P5, повторилось).
- **BalanceSimulator не мутирует Game**: serialize-снапшот до, deserialize между прогонами и после; rng пересеивается `base_seed + run*7919` — прогоны различаются, но воспроизводимы.

## Git workflow — GitHub как источник правды (2026-12-31)

Песочница трижды откатывалась (P9→P8, P10, P11). С 2026-12-31 код живёт на
GitHub; песочница — только рабочая среда.

- **Репозиторий**: `ketaevweb/gods_loi` (бывший `gods_loi_p9`, переименован
  пользователем; приватный `gods-loi2` — неактуальный архив P1–P2).
- **Цикл этапа**: правки → `git add -A && git commit` → `git push` →
  `git ls-remote origin refs/heads/main` == локальный HEAD. Следующий этап не
  начинается без совпадения SHA. Большие этапы — промежуточные push каждые
  30–60 минут.
- **Откат песочницы**: НЕ восстанавливать код из транскрипта чата. Порядок:
  1) `git fetch origin && git reset --hard origin/main` — если потерянные
  коммиты были запушены; 2) иначе локальные чекпоинты
  `/home/z/my-project/project_ckpt*.tar.gz` — брать самый свежий НОВЕЕ
  origin/main (сработало 2026-12-31: ckpt10 вернул P9–P11); 3) транскрипт —
  только для контекста, не для кода.
- **Секреты**: PAT используется ТОЛЬКО в URL origin внутри `.git/config`
  (в репо не попадает никогда). Контроль: `git grep -E "github_pat_[A-Za-z0-9]{20,}"` обязан быть
  пустым (сам паттерн в доке — не секрет; ищем ЗНАЧЕНИЕ токена). Утечка → пользователь ревокает PAT в GitHub Settings, новый PAT →
  `git remote set-url`.
- **Инструменты, переживающие откат** (в my-project): бинарник движка
  `vendor/godot/Godot_v4.7.2-stable_linux.x86_64` (симлинк
  `/usr/local/bin/godot` после отката НЕ выживает — использовать полный
  путь) и шаблоны экспорта `vendor/godot/export_templates/4.7.2.stable`
  (после отката пересоздать симлинк:
  `ln -sfn /home/z/my-project/vendor/godot/export_templates/4.7.2.stable
  ~/.local/share/godot/export_templates/4.7.2.stable`).
  gdtoolkit после отката: `pip install gdtoolkit`.
