# STATUS — Gods LoI SE Remake

Этап: **P5 (локации, день/ночь, карты, NPC, животные, автосейв)** · Дата: 2026-12-29 · Движок: Godot 4.7.2, GDScript, Forward+

## Что сделано (P5)

- **BLOCK 0 — бары HP/Mana (из приёмки P4.6)**: пиксельный замер 03_stats.png/02_world.png (scripts/measure_bars.py) показал — заливки БЫЛИ пропорциональны (Health 180px=100% своего бара, Food 135px=65% своего), но (1) бары имели разную ширину: подписи-значения («183/183» vs «65%») сдвигали правый край каждого бара — полный HP выглядел «~70%» при сравнении с XP-баром; (2) дефолтный **ProgressBar.step=0.01 квантовал ratio 100/183=0.5464 → 0.55** (поймано тестом). Фикс: `step=0` в StatsWindow+PartyHUD (непрерывные бары) + фиксированная ширина столбца значений 64px (все бары XP/Health/Mana/Food/Water — одинаковая ширина и правая граница). Семантика ratio (max_value=1.0 всегда) сохранена ВМЕСТО промпт-варианта max_value=max_hp: единая семантика с Food/Water-процентами, без пересчёта max_value на каждом equip (решение задокументировано в test_stats_ui и коде). 5 тестов test_stats_ui: полный HP = 1.0, урон 100/183 → ratio, смена героя, equip plate_armor (+2 vit) → max_hp вырос, геометрия. 03_stats.png переснят.
- **Локации (блок 1–2)**: `LocationData` (Resource, from_dict/to_dict), `data/locations.json` — castle (33 landmarks: стены с воротами, 2 башни, донжон+крыша, 3 знамени, 6 фонарей, 6 деревьев, трава-границы; spawn; exit «Forest ->»; 2 NPC; 2 крысы-врага; курицы/собака/мыши; ground_items = P4-набор) и forest (24 landmarks: 14 деревьев, 2 тропы, ручей, 4 камня; отшельник; 4 волка; змеи/бабочки). `CastleBuilder`/`ForestBuilder` — статические строители из landmarks (стены/пол/донжон с коллизией, фонари → OmniLight3D + группа lamps); `LocationScene` — среда+геометрия+exits (Area3D+Label3D)+NPC+враги-заглушки+животные+предметы, сигналы exit_triggered/npc_interacted/animal_interacted, запросы nearest_*. `LocationManager` — autoload №6 (…ModalStack→**LocationManager**→BlackBox…): enter_location строит сцену в parent, ставит Game.current_location, синхронизирует unlocked, advance_time(10) ТОЛЬКО на реальный переход, Events.location_changed, BlackBox location.enter, автосейв при `not is_from_load`; unlock_location пишет в world_flags.
- **Game.gd (P5)**: world_flags["unlocked_locations"] (обе открыты на P5 — решение для тестирования; story-unlock — P8), `_loading_from_save` (ставится в deserialize, гасится в enter_location — автосейв не срабатывает на load), advance_time уважает time_locked (подземелья будущего), sync_from_flags в new_game/deserialize. **БАГ пойман тестом фикстур**: serialize() вызывал LocationManager.serialize_state() и ЗАТИРАЛ world_flags списком manager'а (в генераторе фикстур список пуст) → serialize_state убран из serialize, unlock_location пишет флаги сам.
- **День/ночь (блок 3)**: `DayNight` — ЧИСТЫЕ функции (is_night_time по аргументу; **первая версия читала Game.is_night() — поймано тестом формул**, формулы зависели от глобального времени): t=минуты/1440; day_p=(t−0.25)/0.5; солнце −10°..−80° по sin(π·day_p); energy 0.6→1.0→0.15; цвета рассвет/полдень/ночь; ambient 0.3..1.0; фонари с 19:00. Тайм-скейл: **TIME_SCALE_SECONDS_PER_GAME_MINUTE=1.0** в WorldRoot (1 игровая минута = 1 реальная секунда; 06:00→19:00 = 13 минут реала), время стоит при открытых модалках; **F12 «+1 час»** (debug_add_hour, не в мануале — QA).
- **Карты (блок 4)**: `Compass` (layer 2, правый верх, N/E/S/W по heading=−yaw; heading()/marker_offset() — тестируемые; yaw=+90° → N справа — тест), `LocalMapWindow` (Alt+M, layer 40, ModalStack) — **2D-схема на Control._draw по landmarks** (решение против SubViewport-ортокамеры: детерминизм, gui_input, риск чёрного кадра под GL — задокументировано), треугольник игрока, точки животных, тумблер Traders/Persons, заметки ЛКМ→LineEdit-попап→`world_flags["local_map_notes"][location_id]` (едут с сейвом — тест roundtrip), Esc/Alt+M закрывает (гейт top()==self), `WorldMapWindow` (Alt+W, layer 40) — обе локации по map_position, жёлтая руна-звезда текущей, серые закрытые, tooltip при наведении, **клик — информация без телепорта** (переход только через exit — решение P5, как в оригинале).
- **NPC/животные (блок 5)**: `NPC.gd` — статичные (решение P5), капсула+Label3D, interact_radius 2.5, группа npcs; `DialogueWindow` (layer 41, ModalStack) — имя + текст из `data/dialogues.json` (greeting_guard/trader/hermit; fallback при неизвестном id), Esc/Close; `Animal.gd` — 6 типов SE (мануал p.4): курица/собака/мышь/крыса/змея/бабочка, блуждание вокруг home: решение раз в 1–3 сек через **Game.rng** (два прогона seed 12345 → совпадают — тест), разворот к дому на границе радиуса, бабочка — круговой полёт (без RNG в _process); interact с животным — подсказка + BlackBox, БЕЗ UI (атмосфера). Интеракция E (WorldRoot._try_interact): NPC → диалог → выход → GroundItem (P4) → животное.
- **WorldRoot (блок 2.3)** — преемник **TestBoot (удалён)**: игрок+камера+движение+edge scroll+footsteps и ВСЕ окна остаются в WorldRoot (ЕДИНАЯ точка _unhandled_input — дисциплина Esc-иерархии P3/P4 не тронута: гейт is_any_open() до pause), геометрия/интерактаблы — в LocationScene (scene.player назначает WorldRoot, спавн по location_changed); LocalMap/WorldMap/Dialogue открываются как модалки; F10/F11 → **слот 2** (промпт P5) + перестройка мира enter_location(current, true); Minors: RMB-меню инвентаря привязано к ЯЧЕЙКЕ (anchor = global rect кнопки — фикс «offset ~100px» приёмки P4.6), «Sword, rusty»→«Rusty sword», Split half x3 = **1+2** (floor(n/2) откладывается — задокументировано).
- **PlaytestRunner (блок 7.2)**: `tests/PlaytestRunner.tscn + --scenario=p5` — полный флоу на РЕАЛЬНОМ WorldRoot с вводом InputEventAction через `Input.parse_input_event` (путь доказан P4.5): new_game → замок+autosave → E у стражника → диалог → Esc → E у выхода → лес (+autosave) → Alt+M → Esc → Alt+W → Esc → F12×13 → ночь+фонари (возврат в замок) → животное → save/load roundtrip. **8/8 GREEN**.
- **Скриншоты (блок 7.3)**: ScreenshotRunner расширен до 17 сценариев (01_menu…08_options прежние + 10_castle_day, 11_castle_night — фонари горят, 12_forest, 13_compass — N смещён поворотом, 14_local_map с заметкой, 15_world_map с руной, 16_npc_dialogue, 17_animals); 06_rmb_menu переснят у ячейки (verify-фикс приёмки).
- **Документация**: `docs/TRACEABILITY.md` (новый) — матрица мануал→реализация→тест по стр. 4/6/7/8/9/10–11/12–13 (done/partial/deferred/TODO); STATUS/PROJECT_MAP/ACCEPTANCE/CHANGELOG/ANTI_PATTERNS обновлены; TESTING.md + PlaytestRunner/regen-fixtures.
- **check_p5.py (блок 9.2)** — 93 проверки: gdparse 63 файла; locations.json (exits/dialogues/items/animals SE/map_position/builders/time_locked/фонари 6-8/деревья 10-15); autoload-порядок; ModalStack-дисциплина трёх новых окон (push/top-гейт/set_input_as_handled); WorldRoot (гейт до pause, F10/F11 слот 2, F12, цепочка интеракции, TestBoot удалён); зеркальные формулы DayNight (4 точки времени); Animal через Game.rng; автосейв-гейт + _loading_from_save; BLOCK 0 (step=0, 64px, тест есть); Rusty sword; RMB-anchor; TRACEABILITY/docs.
- **check_rand.py обновлён**: lookbehind `(?<![.\w])` — методы Game.rng.* (Animal) не считаются нарушением; строки-комментарии пропускаются.

## Найдено и исправлено в P5 (реальный Godot)

1. **`npc.rotation_y` не существует** (unsafe property access — warning при компиляции, runtime-крах «Invalid assignment»): Node3D не имеет сокращения rotation_y → `npc.rotation = Vector3(0, yaw, 0)`. NPC не спавнились — playtest поймал.
2. **ProgressBar.step=0.01 квантовал ratio**: 100/183 → 0.55 (не 0.5464) — тест BLOCK 0. Фикс step=0.
3. **LocationManager.serialize_state() затирал world_flags**: список manager'а (пустой в контексте генератора) записывался поверх флагов new_game → фикстуры потеряли unlocked_locations. Тест фикстур 78/78 не пропустил. Фикс: sync_from_flags() в new_game/deserialize; serialize() НЕ трогает флаги.
4. **DayNight читал Game.is_night()**: формулы зависели от глобального времени (тест «23:00 → 0.15» падал при времени игры 06:00). Фикс: is_night_time(minutes) — чистая функция.
5. **Кэш class_name без --import**: новые class_name (LocationData/LocationScene/…) не видны движку до `--import` (Parse Error «Identifier not declared») — прогон TestRunner зависал. Зафиксировано: после добавления class_name-файлов — `godot --headless --import --path .`.
6. **enter_location двигал время и на load**: время сейва + 10 минут — playtest «время восстановлено» поймал. Фикс: advance_time(10) только при not is_from_load.
7. **CollisionShape3D под обычным Node3D — коллизия НЕ работает** (главный баг P5): строители клали shape в Node3D-holder, у пола/стен не было тела — игрок проваливался под карту (y=-48), мир из глаз игрока «пустой». Headless-тесты это НЕ видят (нет требования стоять на полу) — поймано ТОЛЬКО скриншотной петлёй (главный аргумент за визуальные доказательства). Фикс: StaticBody3D в _add_box/_add_cylinder/_add_flat + РЕГРЕССИЯ-тест «игрок приземляется на пол» в test_p5_locations (физика работает и в headless).
8. **Рассвет был «почти чёрным»**: солнце -10° над горизонтом — скользящий свет (N·L≈0) + ambient 0.33 → замок неразличим (скриншоты 02/10/11 первого прогона). Фикс: рассвет -20°, energy 0.8, ambient-кривая 0.35+0.65·sin (рассвет ~0.545). Формулы/тесты/check_p5-зеркало синхронизированы.

## UNVERIFIED_API (изменения P5)

- **Новые знания 4.7.2**: (а) `rotation_y` — не свойство Node3D (только через rotation.y/rotation=Vector3) — небезопасный доступ = warning компиляции + runtime-крах; (б) `Range.step` по умолчанию 0.01 квантует value (неожиданно для ratio-баров); (в) кэш глобальных class_name обновляется только `--import` — headless-прогоны после добавления классов требуют импорта; (г) `Input.parse_input_event` с `InputEventAction` надёжно доставляется в headless (повторение вывода P4.5 на playtest-масштабе).
- **Р1/Р3** — расширена аргументация: LocalMap нарисован 2D (без SubViewport), castle/forest/NPC/животные — реальные пиксели в скриншотах 10–17 (Label3D читаем: имена NPC, «Forest ->», «Battle in P6»). Финальное слово — Forward+ приёмка пользователя.
- **Р5 (edge scroll)** — план остался: видимый курсор в мире; при CAPTURED позиция мыши «застывает» (UNVERIFIED с P3).
- **Р2 (drag-вращение превью), Р4 (шапка инвентаря)** — без изменений, ручная приёмка.

## Решения P5 (по требованию промпта «зафиксировать»)

1. **Тайм-скейл**: K = 1.0 сек реала на 1 игровую минуту (06:00→19:00 за 13 реальных минут); константа TIME_SCALE_SECONDS_PER_GAME_MINUTE в WorldRoot; пауза времени при ModalStack.is_any_open(); F12 = +60 минут (QA-кнопка).
2. **Player/UI/Esc** — в WorldRoot; геометрия/interactables — в LocationScene; ввод ОДИН (WorldRoot._unhandled_input), LocationScene даёт запросы nearest_* и сигналы. LocationManager.connect(exit_triggered) — переходы.
3. **Автосейв** — на КАЖДЫЙ enter_location с is_from_load=false (включая возврат: «every time you appear in a new location» — мануал p.7); при загрузке — никогда (анти-цикл); +10 минут — только на реальный переход.
4. **Local Map** — 2D-схема Control._draw (не SubViewport-ortho): без пересборки 3D, обычный gui_input для заметок, меньше риска под GL/Xvfb; 3D-миникарта — полировка P9 при необходимости.
5. **World Map** — клик по локации = информация (tooltip), БЕЗ телепорта; переходы только через выходы в мире (как в оригинале); жёлтая руна = текущая локация.
6. **Split half x3 = 1+2** (floor(n/2) откладывается в новый стак) — задокументировано в TRACEABILITY.
7. **RMB-меню** — привязка к ячейке (global rect + центр ширины), не к «застывшему» курсору; verify — переснятый 06_rmb_menu.png.
8. **«Sword, rusty» → «Rusty sword»** в items.json.
9. **TestBoot.gd удалён** (не переименован): WorldRoot.gd написан заново с той же механикой (гейты/окна/слоты сохранены); check_p1/p3/p4 и тесты обновлены на новый путь; MODE-ссылки в PROJECT_MAP/TESTING обновлены.
10. **Enemies на P5** — заглушки по locations.json (id/count/positions, бокс + Label3D «Battle in P6»); таблицы enemies.json нет до P6; крысы в замке и волки в лесу — «враги», змеи/бабочки — животные-атмосфера.

## Технический долг (учёт, P5)

- Settings.set_value debounce — P9 (переносится).
- edge scroll при CAPTURED — Р5, видимый курсор — P9-полировка управления.
- Деревья/камни леса без коллизии (проходимые плейсхолдеры) — пересмотреть при P6 (враги-волки в лесу).
- Items на земле не персистентны между входами (спавн из locations.json каждый вход) — персистентность земли: P6/P7 при луте.
- Пересмотрить шаг ProgressBar в боевых барах P6 (там step уместен — целые значения).
- LocalMap: tooltip заметок при наведении — упрощён до подписи рядом с точкой (полировка P9).

## Что НЕ сделано (план)

- P6: бой (BattleScene, очередь ходов, ИИ, 7 защит, крит 15%×1.50, формация 2 ряда, Easy/Normal/Hard, balance_sim), враги из заглушек, стрелковое.
- P7: магия/алхимия/торговля/мастера; P8: квесты/диалоги-ветвления/Journal/Quests UI, story-unlock локаций; P9: интро/полировка/debounce/edge-scroll-полировка/ввод числа Split.

## Что сделано (P4.6)

- **Блок 1 — Детерминизм**: `Game.rng` (единственный источник случайности в геймплее), `new_game(seed: int = -1)` — seed >= 0 детерминирован, seed < 0 — CLI `--seed=N` (после `--`, `OS.get_cmdline_user_args()`), иначе randomize; `_seed_applied` пишется в сейв. **rng_state сериализуется СТРОКОЙ** (`str(rng.state)` — uint64 в JSON-number теряет точность > 2^53), deserialize восстанавливает состояние; старый сейв без rng_state — warning + randomize (не падает). Правило «никаких randf()/randomize() вне Game.gd и tests/» закреплено зеркалом **check_rand.py** (сейчас 0 нарушений). Тесты: одинаковый seed → одинаковая последовательность, разные seed → разные, save→load → следующий randf == 4-й элемент эталона (состояние, а не пересев), CLI `--seed=777` два прогона → **first_randf = 0.154416725039 в обоих**.
- **Блок 2 — Скриншоты**: `tests/ScreenshotRunner.tscn` + `ScreenshotRunner.gd` (отдельная сцена — не смешивает ассерты со скриншотами). **Реальный рендер работает в песочнице**: Xvfb + `--rendering-method gl_compatibility` → Mesa llvmpipe (OpenGL 4.5) даёт настоящие пиксели. **9 скриншотов** (8 сценариев + SubViewport-превью), самопроверка кадра `_report_pixels` (уникальные квантованные цвета): все 9 «осмысленные» (10–43 цвета); скопированы в `download/screenshots_p4.6/`. 03_stats — **визуальное золотое доказательство калибровки**: Ervin lvl 14 с цифрами мануала (HP 183/183, Melee 256, Crit 15%×1.50, Pierce/Crush 298, Food 65/Water 88, Apprentice/Adept) — база приёмки P6. Label3D «Iron dagger» читается на фоне мира (аргумент для Р3). SubViewport-превью НЕ чёрное: видна капсула-плейсхолдер с боксами снаряжения (аргумент для Р1).
- **Блок 3 — BlackBox**: новый autoload (порядок …ModalStack→**BlackBox**→SaveSystem…), `user://blackbox.log`, формат `[HH:MM:SS.mmm] event k1=v1 …` (реальное время, мс из unix-времени), кольцевой буфер MAX_LINES=500 (память И файл: при переполнении файл перезаписывается из буфера), append на каждый вызов (журнал выживает краш; при бое >1000 вызовов/с — перевести на буфер, точка одна — flush(), решение задокументировано), flush() принудительно на save/load, ротация blackbox.log → blackbox.log.1 при >1 МБ на старте (один резервный файл), Vector3 → "x/y/z" без пробелов. **17 точек интеграции**: game.new_game/gold.add/time.day_change/party.set_active, save/load/delete, equip/unequip/inv.add/inv.drop/item.use, modal.push/modal.pop, escm.open/escm.close, ground.pickup/ground.drop. Никаких Events-сигналов (без циклов/нагрузки). dump_tail(n) для баг-репортов P5+.
- **Блок 4 — Golden saves**: `tests/FixtureTool.gd` — фикстуры в РОВНО формате save_slot (решение задокументировано): `fixture_start` (new_game 12345), `fixture_ervin_14` (lvl 14, 30/10/18/45/21, Apprentice/Adept, food 65/water 88), `fixture_mid_inventory` (Load 26.0/65), `fixture_p4_complete` (все типы предметов + артефакты в обоих слотах), `fixture_old_p1_save` (id/level/hp/mp + без rng_state — тест обеих ветвей миграции). `load_fixture` == «JSON → Game.deserialize без FileAccess на user://» (консистентно с реальными сейвами); `generate_all(write_to_disk)` — детерминированная перегенерация (seed 12345, без randf()), in-memory режим для теста (не мутирует репо); тест: две генерации идентичны, коммит == генератору, Ervin-цифры ±10%, Load 26.0 в [25;28], миграция P1 без падения.
- **docs/ANTI_PATTERNS.md** (новый): 10 классических багов RPG с «плохо/хорошо» из практики P1–P4.6 (quest softlock, item loss, миграция, re-subscription, ModalStack leak, phantom inventory, stale UI, RNG рассинхрон, Variant-типизация, молчаливый провал ресурса). Чек-лист приёмки P5+.
- Документация: TESTING.md (+Determinism/Screenshots/BlackBox/Fixtures), PROJECT_MAP.md, ACCEPTANCE.md (раздел P4.6), CHANGELOG.md. check_p1: autoload-список + BlackBox → **60/60**.

## Найдено и исправлено в P4.6 (реальный Godot)

1. **`String(int)` не существует в 4.7.2**: `String(rng.state)` в Game.serialize — Parse Error «No constructor of String matches String(int)» → autoload Game не загружался. Фикс: `str(rng.state)` (глобальная функция; внутри Game нет затенения). gdtoolkit молчал.
2. **`FileAccess.open(WRITE)` не создаёт каталог**: фикстуры писались в несуществующий `res://tests/fixtures/` — записи молча проваливались (open → null), тесты грузили пустоту. Фикс: `DirAccess.make_dir_recursive_absolute` в `_write_fixture` + .gitkeep. Занесено в ANTI_PATTERNS #10.
3. **Файл BlackBox рос без ограничения**: кольцо 500 было только в памяти, append на диске писал все 600 строк. Фикс: на переполнении кольца файл перезаписывается из буфера (≤ MAX_LINES строк).
4. **`\s` в GDScript-строке — невалидный escape** (Parse Error): RegEx-паттерн с `\s` в обычной строке — нужен `"\\s"`. Поймано скан-компиляцией.
5. **Сломанный тестовый модуль зависал прогон**: `script.new()` на GDScript с parse error бросает runtime-ошибку и рвёт корутину раннера → quit не вызывался, timeout. Фикс: проверка `can_instantiate()` перед `.new()` в цикле MODULES (тот же приём, что в скан-компиляции).
6. **JSON-сравнение фикстур**: `JSON.parse_string` превращает все числа в float (100 → 100.0), повторный stringify разошёлся с in-memory генерацией. Фикс: сравнение на уровне текста с regex-нормализацией timestamp.
7. **`GDScript.new()` снова**: `var menu := (...).new()` в ScreenshotRunner — INFERENCE_ON_VARIANT (warning-as-error). Фикс: `var menu: Node = ...` (тот же класс ловушки, что P4.5).

## UNVERIFIED_API (изменения P4.6)

- **Новое знание headless 4.7.2**: `get_viewport().get_texture().get_image()` в `--headless` возвращает **null** (не чёрный PNG) — задокументировано в ScreenshotRunner/TESTING; не влияет на игру (headless — только тестовый режим).
- **Р1 (картинка превью)** — появилась АВТОМАТИЧЕСКАЯ аргументация: под Xvfb+GL SubViewport рендерит не чёрный кадр, на `04_inventory_preview.png` видна капсула-плейсхолдер с боксами снаряжения (модель, а не тестовый мир). Финальное слово остаётся за ручной приёмкой на движке пользователя ( Forward+ vs gl_compatibility).
- **Р3 (Label3D)** — аргумент: «Iron dagger» читаем на 02_world.png. Приёмка не меняется.
- **Р5 (edge scroll)** — без изменений: план P5 (видимый курсор).
- Р2 (drag-вращение), Р4 (прыжок шапки) — без изменений, ручная приёмка.
- `xvfb-run -a` в песочнице требует xauth (отсутствует) — рабочая альтернатива: ручной `Xvfb :99` + DISPLAY (зафиксировано в TESTING.md).

## Что сделано (P4.5)

- **Движок в песочнице**: скачан официальный **Godot 4.7.2-stable (official.ed1daf0bf)** — точное совпадение с движком пользователя; бинарник в `vendor/godot/` ВНЕ проекта (не в res://, не в git, не в архиве), symlink `godot`; `vendor/` добавлен в .gitignore. Подробности и команды — **docs/TESTING.md**.
- **Smoke**: `godot --headless --import` и `godot --headless --quit-after 60 res://scenes/Main.tscn` — **0 errors, 0 warnings**.
- **Скан-компиляция всех 38 .gd реальным движком** (scripts + tests) — 0 сломанных; ResourceLoader-скан дополнен `can_instantiate()` (load() может вернуть ресурс даже при parse error — поймано на собственном тесте).
- **Тестовый фреймворк без плагинов** (GUT запрещён правилом): `tests/TestRunner.gd` + `tests/TestRunner.tscn` (единственная тестовая сцена — решение этапа: в режиме `--script` автозагрузки НЕ создаются, проверено зондом) + `tests/Assert.gd` + 9 модулей. **Итог: 39/39 PASS, exit 0, полный прогон ~0.6 c.**
- Замены зеркал реальными тестами: калибровка Ervin lvl 14 полным конвейером (test_stats_formula, ±1%), Inventory/Equipment (test_inventory/test_equipment — те же числа, что в check_p4, но через настоящие классы), save/load roundtrip + миграция (test_save_load), время/ночь (test_time), settings-файл (test_settings), ModalStack (test_modal_stack), items.json/characters.json (test_items_data).
- **Иерархия Esc проверена на РЕАЛЬНЫХ окнах** (test_esc_hierarchy): EscMenu→Options→EscMenu, Stats→Equipment/Preview→Esc→возврат, инвентарь+гейт мира; синтетический ввод через `InputEventAction`; **probe доказал: реальный `Input.parse_input_event` доставляется в headless** — Esc из движка закрыл EscMenu.
- Pickup/drop на живом мире: teleport игрока к iron_dagger → подбор (GroundItem исчез, в сумке +1), drop → GroundItem перед игроком с Label3D и item_id/count.
- check_p1 обновлён: разрешены тестовые сцены `tests/*.tscn` (исключение P4.5, коммент в зеркале). Регрессия: **check_p1 53/53, check_p2 81/81, check_p3 38/38, check_p4 134/134**.

## Найдено и исправлено в P4.5 (реальный Godot, не gdtoolkit)

1. **`ModalStack.gd:45` — INFERENCE_ON_VARIANT как ОШИБКА**: `var top := _stack.pop_back()` — `pop_back()` статически возвращает Variant; в 4.7.2 этот warning по умолчанию трактуется как error → **autoload ModalStack не компилировался** («Failed to create an autoload»). Фикс: явный тип `var top: Node = _stack.pop_back()`. gdtoolkit это молчал — главный аргумент за движок-прогон.
2. **`TestBoot.gd:216` — то же**: `var party_hud := (load(...) as GDScript).new()` → `GDScript.new()` возвращает Variant. Фикс: `var party_hud: Node = ...`.
3. **`TestBoot.gd:339` — то же**: `var ground_item := (...).new()` → фикс через явное приведение `as GroundItem` (статическая типизация + контроль spawn_at).
4. **Вывод**: после фиксов 27/27 скриптов проекта компилируются движком без единого warning-as-error; все 5 уникальных срабатываний (3 места) закрыты.

## UNVERIFIED_API (состояние после P4.5)

### Закрыто автотестами в P4.5

| Бывший # | Что проверено | Тест |
|---|---|---|
| P4-1 (API-часть) | SubViewport превью: `own_world_3d=true`, `get_texture() != null`, камера на месте — API работает в headless | test_esc_hierarchy: «inventory: … SubViewport API (#1)» |
| P4-3 | RMB-панель при `get_mouse_position()==(0,0)` clamp-ится в экран (≥4,4 и внутри 1280×720) — не уезжает | test_esc_hierarchy: «RMB-панель у курсора с clamp (#3)» |
| P4-5 | Порядок Esc на CanvasLayer-ребёнке: Stats→Equipment поверх→Esc→Stats→Esc; + РЕАЛЬНЫЙ dispatch Esc закрыл EscMenu | test_esc_hierarchy: nesting-кейсы + probe |
| P4-6 | `rebuild` ×2 не задваивает геометрию (капсула + боксы надетого; после повторного и rebuild(null) — стабильно) | test_esc_hierarchy: «rebuild x2 не задвоивает (#6)» |
| P4-7 | Старый сейв без inventory/equipment: не падает, дефолты (пустая сумка + стартовое); в логе РОВНО одна warning-строка на персонажа | test_save_load: миграция PASS; лог прогона: 4 строки на 4 героев |
| P4-4 (наличие) | У GroundItem есть Label3D с непустым текстом; spawn_at/item_id/count корректны при drop | test_esc_hierarchy: ground_item/drop кейсы |

### Требует ручной приёмки (headless не может — визуал/UX)

| # | Что проверить | Почему не headless |
|---|---|---|
| Р1 | P4-1 (картинка): в превью виден персонаж-плейсхолдер, а не тестовый мир | headless рендерит чёрную текстуру SubViewport |
| Р2 | P4-2: LMB-drag вращение модели в превью/PreviewWindow (зум колесом) | drag-жесты осмысленно не симулируются |
| Р3 | P4-4 (читаемость): Label3D различим на фоне мира из CAPTURED-обзора | визуальная читаемость |
| Р4 | P4-8: шапка инвентаря не «прыгает» при refresh-замене портрета | layout-визуал |
| Р5 | P3 edge scroll в MOUSE_MODE_CAPTURED (перенос из P3, план — видимый курсор P5) | позиция мыши в headless фиксирована (0,0) |

## Зафиксировано из приёмки P1–P3 (база)

- Редактор 4.7.2 нормализовал `project.godot`/`Main.tscn` — приняты как канонические; нормализация отступов (табы↔пробелы) после правок — то же правило (gdparse — судья).
- `mouse_sens` 0.02 (правка пользователя); P2-калибровка Ervin lvl 14 в допуске (макс. +2.7%).
- P3 приёмка зелено (D3/C3 включительно) — коммит `P3 verified`, бэкап `dist/gods_loi_p3.zip`. Иерархия Esc тремя независимыми механизмами признана эталонной — P4-окна встали через `ModalStack.push` без единой правки механики.

## Что сделано (P4)

- **scripts/core/ItemData.gd** — class_name ItemData (Resource): 25 полей (тип, подтип оружия, двуручность, вес, стаки, цена, пути иконки/модели, soulbound, слот, бонусы статов/защит, урон, melee/magic-бонусы, food/water/heal/cure, рецепты, теги). Статические: `from_dict` (дефолты + конвенция путей `res://assets/icons/items/{id}.png`), `to_dict`, `color_for_type`, `properties_text` (текст окна Properties), `is_usable`/`is_equippable`.
- **data/items.json** — **47 предметов**: 13 оружий (в т.ч. `bow_short` — стартовый лук Lyra/Kael; `iron_sword` weapon_bonus_melee=5 для приёмочного теста), 2 щита, 10 брони/шлемов/сапог/перчаток, 2 артефакта, 5 зелий, 8 ингредиентов, 4 еда/вода, 3 misc. Стаки 20–50 у расходуемого/ингредиентов; оружие/броня max 1. Иконки/модели отсутствуют — плейсхолдеры по `ItemData.TYPE_COLORS` (weapon=красный, armor=синий, potion=зелёный, ingredient=жёлтый, food=оранжевый, misc=серый и т.д.).
- **scripts/core/Inventory.gd** — class_name Inventory (RefCounted): плоские стаки `{item_id, count}`, `get_total_weight`, `get_weight_limit` (**limit = 20 + eff_str×1.5**, мануал p.12), `can_add`/`add_item` (раскладка по стакам до max_stack, weight-гейт от `Character.get_total_load()`), `remove_item`, `count_item`, `split_stack` (стак 5 → 3+2), `get_all_stacks`, `clear`, `to_dict`/`from_dict`.
- **scripts/core/Equipment.gd** — class_name Equipment (RefCounted): 8 слотов (weapon/shield/armor/helmet/boots/gloves/artifact1/artifact2), `can_equip` (тип+слот, щит поверх двуручного запрещён), `equip`/`unequip` (soul-bound снять нельзя), `preferred_slot` (artifact → первый свободный из artifact1/2), `get_all_bonuses` (агрегат stats/defences/melee/magic), `get_total_weight`, `is_slot_soulbound` (ItemData.soulbound **или** CharacterData.soulbound_items), `to_dict`/`from_dict` (формат совпадает с сейвами P2/P3).
- **scripts/core/Character.gd** — `inventory: Inventory` + `equipment: Equipment` (вместо Dictionary-заглушки); стартовые из `CharacterData.starting_equipment` + `starting_inventory`. `recalc_stats()`: эффективные статы = базовые + бонусы надетого, идут в формулы P2 (weapon_bonus/focus/защиты по типам); при нулевых бонусах итог идентичен P2 — **калибровка Ervin lvl 14 не сместилась (check_p2 67/67)**. Новое API: `add_to_inventory` (weight-гейт), `drop_from_inventory`, `equip_from_inventory` (двуручное снимает щит автоматически; soul-bound из инвентаря нельзя), `unequip_to_inventory`, `use_item` (зелья/еда/вода: heal/heal_mp/food/water/cure, предмет без эффекта не тратится), `get_total_load` (надетое + сумка), `get_effective_str`, `get_weight_limit`. Сериализация: `inventory`/`equipment` в to_dict; from_dict читает старые форматы (P1/P2/P3) — при отсутствии полей **одна строка warning на персонажа** (`missing`-механизм) с дефолтами: пустая сумка + стартовое снаряжение.
- **scripts/core/CharacterData.gd** — новое поле `starting_inventory` (парсинг + to_dict).
- **scripts/autoload/DB.gd** — `get_item_data(id) -> ItemData` с кэшем `_item_data_cache` (чистится в `reload()`); неизвестный id → null (вызывающие обязаны плейсхолдерить, правило 5).
- **scripts/ui/InventoryWindow.gd** (layer 42) — по скриншоту стр. 11: слева 3D-preview (SubViewport, `own_world_3d`, камера, CharacterPreviewModel, вращение модели LMB-drag), справа сетка 10×8+ (кнопки-ячейки: иконка через `Assets.load_tex` или цветной квадрат типа, подпись «xN» для стаков, tooltip, пустые — тёмные), шапка: портрет + имя/уровень + **«Load: X.X kg / Y.Y kg»** (краснеет при перегрузе) + X; низ: Journal (print TODO P8) / Equipment / Preview. ЛКМ — подсветка; **ПКМ — меню действий собственной панелью**: Equip / Use / Split half / Drop / Properties (Properties — встроенная панель поверх сетки). Обновление по `Events.inventory_changed` и `active_character_changed`.
- **scripts/ui/EquipmentWindow.gd** (layer 43) — 8 строк слотов: имя надетого или «—», «(soul-bound)» подсветка, Unequip (disabled для soul-bound) → `Character.unequip_to_inventory`, Properties → панель. Открывается кнопкой Equipment из StatsWindow/InventoryWindow.
- **scripts/ui/PreviewWindow.gd** (layer 44) — полноэкранный 3D-просмотр активного героя: орбитальная камера (LMB-drag — вращение, колесо — зум 1.6–6.0), WorldEnvironment+свет, модель-плейсхолдер крупнее, Back/Esc. Обновляется по inventory_changed (экипировка меняется «под окном»).
- **scripts/ui/CharacterPreviewModel.gd** — общая плейсхолдер-модель (капсула цвета портрета + боксы на местах надетых слотов по карте SLOT_BOXES); `rebuild(character)`; реальные GLB — P5+.
- **scripts/world/GroundItem.gd** — class_name GroundItem (Node3D): бокс-плейсхолдер цвета типа на 0.5 м над землёй + Label3D «Имя xN» (billboard) + Area3D (сфера 0.5) под будущий клик-подбор; группа `ground_items`; `spawn_at(pos, item_id, count)`; `pickup_radius = 2.0`.
- **scripts/world/TestBoot.gd** — действие `inventory` (I/Tab) открывает InventoryWindow **только при пустом ModalStack** (гейт уже стоял — правок механики не потребовалось); `interact` (E) — подбор ближайшего GroundItem в `pickup_radius` в инвентарь активного героя, при переполнении **push_warning «Inventory full» и предмет ОСТАЁТСЯ на земле** (мануал p.10); `_spawn_test_items()`: iron_dagger (5,0,-5), minor_heal_potion (-3,0,4), bread x3 (2,0,7); дроп из инвентаря спавнится перед игроком (1 м по взгляду, y=0) через сигнал `drop_requested` (Character не спавнит ноды — мир владеет GroundItem); `Events.inventory_changed → _update_speed_from_active` (экипировка могла сменить dex).
- **scripts/ui/StatsWindow.gd** — кнопки Equipment/Preview больше не print-заглушки: открывают окна **поверх статистики** (push в ModalStack, Esc возвращает статистику); Journal — print «P8».
- Проверки: **gdparse 27/27, check_p1 40/40, check_p2 67/67, check_p3 38/38, check_p4 134/134** (новый: валидация items.json, калибровка веса 39.9, зеркала Inventory/Equipment, слои/guards/миграция). gdparse поймал 0 ошибок; check_p4 при первом прогоне поймал реальный баг — отсутствующий `bow_short` в items.json (исправлен).

## Иерархия перехвата Esc/Alt+I (P4, расширение P3 — механика не менялась)

```
Alt+I / Esc / I-Tab (in_game)
   │
   ├─ 1) Модальные окна (дети TestBoot/окон, добавлены позже → _unhandled_input первыми):
   │     PreviewWindow (44) > EquipmentWindow (43) > InventoryWindow (42) >
   │     SaveLoadWindow (45 — всегда верхнее среди окон) > OptionsWindow (40) > StatsWindow (3)
   │     — каждое обрабатывает Esc/I/Tab ТОЛЬКО если ModalStack.top() == self,
   │       закрывается через ModalStack.pop() + set_input_as_handled();
   │       встроенные панели Properties/RMB-меню закрываются ДО проверки top()
   │
   ├─ 2) EscMenu (layer 30): Esc = Continue, guard top() == self
   │
   └─ 3) TestBoot (мир): гейтит ВСЁ через ModalStack.is_any_open() —
								 при открытом окне игнорирует pause/stats/inventory/interact/debug;
								 движение/камера в _physics_process тоже остановлены.
```
Порядок обеспечен слоями (3 < 30 < 40 < 42 < 43 < 44 < 45), стеком (`top()`) и гейтом `is_any_open()`. Подокна (Equipment/Preview) пушат их РОДИТЕЛИ (StatsWindow/InventoryWindow) — у самих окон только `pop()`; схема идентична «Options поверх EscMenu» из P3.

## Проектные решения P4 (по требованию промпта)

1. **Слои окон**: InventoryWindow **42** (между Options 40 и SaveLoad 45: игровое окно уровня Options, SaveLoad из EscMenu всегда выше), EquipmentWindow **43** и PreviewWindow **44** — подокна поверх инвентаря/статистики, но под SaveLoad 45. Обоснование и порядок — раздел «Иерархия».
2. **Артефактные слоты**: artifact → любой свободный из artifact1/artifact2 (`preferred_slot`); две копии могут сидеть в обоих; оба заняты → замещается artifact1 (старый предмет в сумку). Зафиксировано в Equipment.gd и здесь.
3. **Двуручное + щит**: щит снимается АВТОМАТИЧЕСКИ с возвратом в сумку; надеть щит поверх двуручного нельзя (`can_equip` false). Оба направления покрыты зеркалом check_p4.
4. **Стартовые предметы в сумке**: есть — `starting_inventory` в characters.json (Ervin: bread×3 + waterskin_full + minor_heal_potion×3 = 3.5 kg; Vivien/Lyra/Kael — свои наборы). Миграция старых сейвов: сумка ПУСТАЯ + стартовое снаряжение (по промпту P4 п.12).
5. **PreviewWindow** показывает активного героя; переключение героя (клик по портрету) перестраивает модель по `active_character_changed`. Выбор героя внутри окна не делается (минимум по промпту).
6. **RMB-меню — собственная панель, а не PopupMenu**: детерминированная позиция у курсора, явный порядок закрытия (Properties/RMB-панель → окно → мир), никаких оконных popup-координат. Drag&drop не делаем (по промпту). Split = половина стека (ввод числа — P9).
7. **Drop при открытом инвентаре и N предметов на земле**: просто спавн ещё одного GroundItem перед игроком, лимитов нет (P9-полировка, по промпту).
8. **Drop реализован через RMB-меню** (мануал описывает «вытаскивание за пределы окна» — это drag&drop, не делаем по промпту; поведение «предмет на земле перед игроком» сохранено).
9. **Weight-гейт только на внешнем добавлении** (pickup). Equip/unequip-обмены не проверяются лимитом: предмет уже переносился, Load меняется на разницу весов двух вещей.
10. **armor_penalty = 0.0** (влияние веса брони на walk_speed отложено до P5/P6): стартовое снаряжение тогда не сместит walk-units=68 приёмки P2. Формула `calc_walk_speed` готова принимать penalty.
11. **Bows** (`bow_short`, `hunting_bow`) — урон задан, `weapon_bonus_melee` = 0 (стрелковая механика — P6; тег `ranged`).
12. **fire_resist_potion** не расходуется через `use_item` (нет мгновенного эффекта до P6-статусов) — помечен тегом `p6_buff`, проверено check_p4.

## Технический долг (учёт)

- **Settings.set_value пишет `user://settings.json` при каждом движении слайдера** (помечено пользователем при приёмке P3): не фиксить в P4; при следующей правке Settings (план — P9) добавить **debounce 200–300 мс** перед `save_settings()`.
- `armor_penalty` — константа 0.0 (решение 10 выше) — подключить при появлении бега/штрафов (P5/P6).
- Миграция сейвов P1–P3: push_warning на персонажа при отсутствии полей — после P5-сезона сохранений станет нерелевантным, убрать не требуется (информативен).
- Отступы файлов смешаны (часть — табы, часть — пробелы после правок); в пределах файла консистентно, gdparse зелёный; редактор при сохранении приведёт к своему стилю — принимаем (устоявшееся правило нормализации).

## Что НЕ сделано (план)

- P5: исследование от 1-го лица, день/ночь, компас, локальная карта с заметками, NPC, животные SE, тестовая локация «castle», автосейв при входе в локацию; полноценный edge scroll при видимом курсоре; реальные модели/иконки вместо плейсхолдеров; персистентность предметов на земле.
- P6: бой (BattleScene), использование предметов в бою, применение battle_cam_anim, временные баффы зелий (fire_resist_potion), стрелковое оружие.
- P7: магия/алхимия (recipe_ingredient_of уже записаны в items.json)/торговля; P8: квесты/диалоги/карта мира (Journal); P9: интро/полировка/debounce Settings/ввод числа для Split/подтверждения.

## Известные проблемы / ограничения

- `Character.str` затеняет глобальный `str()` — ожидаемый warning (решение P2 оставлено).
- Иконки/модели предметов и героев — плейсхолдеры (цветные квадраты/боксы, правило 5): PNG в `res://assets/icons/items/{id}.png` подхватится без правок кода.
- Сетка инвентаря при >80 стаках скроллится (GridContainer в ScrollContainer) — не ожидается на P4, поддержано.
- Пикап/Drop не проверяют дистанцию по вертикали (предметы лежат на y≈0) — бессмысленно до локаций P5.

## UNVERIFIED_API (архив: список на момент сдачи P4)

Исходная таблица 8 пунктов P4 разобрана в секции «UNVERIFIED_API (состояние после P4.5)» в начале файла: 6 закрыты автотестами (ссылки на тесты), 2+3 переведены в «требует ручной приёмки» (Р1–Р5). Пункты старых этапов P1–P3 закрывались на соответствующих приёмках.
## Следующее по плану (P5)

- Исследование от 1-го лица (видимый курсор в мире — заработает edge scroll), день/ночь, компас, локальная карта с заметками, NPC, животные SE, тестовая локация «castle» + автосейв при входе в локацию. Лут с врагов/сундуков ляжет в готовый Inventory без правок.
