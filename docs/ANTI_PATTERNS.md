# ANTI_PATTERNS — классические баги RPG и как их не делать здесь

Стартовый список (P4.6): каждый пункт — реальный класс ошибок жанра с примером
«плохо/хорошо» из практики P1–P4.6 проекта. Чек-лист приёмки P5+:
**«проверь по ANTI_PATTERNS.md, отчитайся по каждому пункту»**.

1. **Quest softlock** — порядок действий не даёт завершить квест.
   Плохо: квест «убей 5 крыс» принимает сдачу только у NPC, который деспавнится
   после шага «вернись в замок».
   Хорошо: state machine квеста с явными переходами; тест: из КАЖДОГО состояния
   существует путь к `complete` (минимум — полный прогон сценария в TestRunner).

2. **Item loss** — предмет пропал при переходе/сейве/переполнении.
   Плохо: `remove_item` до проверки weight-гейта; при отказе предмет исчез.
   Хорошо: `Inventory.add_item` возвращает false ДО удаления (наш P4-паттерн:
   pickup при переполнении оставляет GroundItem на земле — мануал p.10);
   тест на переполнение без потерь (test_inventory).

3. **Save corruption / миграция без предупреждения** — новый код читает старый
   сейв и молча подставляет дефолты (или падает).
   Плохо: `int(d["hero_level"])` на старом сейве с ключом `level` — краш.
   Хорошо: `d.get("hero_level", d.get("level", 1))` + `missing`-массив + РОВНО
   одна warning-строка на персонажа (Character.from_dict, P4);
   фикстура `fixture_old_p1_save` (P4.6) закрепляет миграцию тестом.

4. **Signal re-subscription** — после load мира `_ready()` снова подписался на
   Events → двойной вызов (двойное золото, двойной UI-refresh).
   Плохо: `Events.gold_changed.connect(_refresh)` в узле, который пересоздаётся
   load'ом, без отписки в `_exit_tree`.
   Хорошо: правило проекта — либо `_exit_tree` отписывает, либо окно живёт
   create-on-demand (StatsWindow/InventoryWindow); тест: после queue_free мира
   сигналы не дёргают мёртвые обработчики (test_esc_hierarchy: уборка стека).

5. **ModalStack leak** — окно визуально закрыто, но осталось в стеке: мир
   навсегда загейчен `is_any_open()`.
   Плохо: окно прячет себя `visible = false` вместо pop() или удаляется снаружи
   без уведомления стека.
   Хорошо: владелец времени жизни — стек (pop → queue_free); автоочистка через
   `tree_exited` (ModalStack.push, P3); тест «стек пуст после всех кейсов».

6. **Phantom inventory** — предмет добавлен в обход `add_to_inventory`
   (прямо в `inventory.items`) → без weight-гейта, без Events, без BlackBox.
   Плохо: `ch.inventory.items.append({"item_id": "gold_sword", "count": 1})`
   в UI-коде.
   Хорошо: единственная точка — `Character.add_to_inventory` (гейт + сигнал +
   журнал); внутренние обмены equip/unequip — через `inventory.add_item(id, 1,
   null)` с комментарием «предмет уже переносился» (P4-конвенция).

7. **Stale UI** — окно открыто, данные изменились (load/equip/уровень), окно
   не перерисовалось.
   Плохо: StatsWindow читает статы один раз в `_ready`.
   Хорошо: подписка на Events (inventory_changed/active_character_changed/
   level_up) → `_refresh()`; проверка в приёмке: открыть окно → F9 → цифры
   обновились.

8. **RNG рассинхрон** — один `randf()` в геймплее мимо `Game.rng`: воспроизведение
   бага по seed невозможно.
   Плохо: `randi_range(1, 6)` для броска урона в скрипте боя.
   Хорошо: только `Game.rng.*` (правило P4.6); зеркало `check_rand.py` ловит
   `randf/randi/randomize` вне Game.gd и tests/ — зелёный обязателен.

9. **Ошибки типизации Variant** — `pop_back()`/`load().new()` статически
   возвращают Variant; в 4.7.2 INFERENCE_ON_VARIANT — это ОШИБКА компиляции.
   Плохо: `var top := _stack.pop_back()` (ломала autoload ModalStack — найдено
   P4.5), `var menu := (load(...) as GDScript).new()` (поймано P4.6 в
   ScreenshotRunner).
   Хорошо: явный тип `var top: Node = ...` / `var menu: Node = ...`; скан
   компиляции реальным движком в TestRunner (`can_instantiate()`) — зелёный
   обязателен.

10. **Молчаливый провал ресурса** — `FileAccess.open(WRITE)` не создаёт папки;
    запись в несуществующий каталог возвращает null без исключения.
    Плохо: писать `res://tests/fixtures/x.json` без создания каталога — фикстуры
    «просто не появляются» (поймано P4.6, см. STATUS «Найдено и исправлено»).
    Хорошо: `DirAccess.make_dir_recursive_absolute` перед первой записью +
    проверка кода ошибки; тест обязан проверять, что файл СЧИТАН, а не только
    что записан.


---

## P5 — прогон по 10 пунктам (отчёт этапа)

1. **Quest softlock** — квестов ещё нет (P8). Риск P5 учтён: переходы только через
   exits, но обе локации открыты; story-unlock через диалоги — P8 (тогда — state
   machine + тест «из каждого состояния есть путь к open»).
2. **Item loss** — предметы на земле спавнятся из locations.json при каждом входе
   (не персистентны), НО инвентарь переживает переход: переход не трогает Game.*
   (кроме +10 минут) — test_p5_locations (переход) + test_inventory (переполнение)
   в регрессии. Земля-персистентность — P6/P7 (лут), помечено в техдолге.
3. **Save corruption / миграция** — сейвы P5 содержат новые world_flags
   (unlocked_locations, local_map_notes); старые сейвы P1–P4 читаются: world_flags
   .get() с дефолтами, sync_from_flags восстанавливает список локаций —
   test_save_load (миграция) + фикстура fixture_old_p1_save в регрессии 78/78.
4. **Signal re-subscription** — WorldRoot пересоздаётся только через Main
   (_spawn_world) — окно живёт один цикл мира; LocationScene создается заново на
   каждый enter_location, соединения (exit_triggered → manager) живут на СЦЕНЕ —
   free сцены рвёт их автоматически; Events-подписки окон — как в P3/P4 (окна
   create-on-demand). Playtest 8/8 (два перехода туда-обратно) — двойных
   подключений нет.
5. **ModalStack leak** — три новых окна пушатся WorldRoot и снимаются только
   своим pop(); переход локации при открытом окне невозможен (мир гейтится
   is_any_open() → enter_location не вызовется из мира); queue_free сцены мимо
   стека не затрагивает окна (они дети WorldRoot) — test_p5_maps + playtest
   (Alt+M/Alt+W/диалог открыли-закрыли, стек пуст).
6. **Phantom inventory** — подбор через add_to_inventory с weight-гейтом (P4-логика
   без изменений), переходы не копируют инвентарь; animal.interact/exit.interact
   не трогают сумку — регрессия test_inventory в 78/78.
7. **Stale UI** — при переходе локации: HUD-имя локации обновляется по
   location_changed (WorldRoot._on_location_changed); PartyHUD/Stats читают
   Game.* напрямую (не кэшируют сцену); LocalMap перерисовывается каждый кадр
   open-состояния; Compass читает yaw из WorldRoot каждый кадр. Playtest:
   после перехода в лес Alt+M показывает лес (кейс B5.3 приёмки).
8. **RNG рассинхрон** — Animal и (будущие) бои: только Game.rng; блуждание
   детерминировано при одинаковой последовательности кадров (тест seed 12345 ×2);
   DayNight вообще без RNG. Глобальные randf()/randomize() — check_rand.py
   (lookbehind Game.rng + пропуск комментариев, 0 нарушений).
9. **Variant-типизация** — ловушки 4.7.2 учтены с P4.5: все .new() через
   load() — с явными типами; из new файлов: `(load(...) as GDScript).new()`
   в ScreenshotRunner/PlaytestRunner (typed Node/Variant), class_name-классы —
   прямой вызов. Скан-компиляция TestRunner (63 .gd, 0 сломанных) — контроль.
10. **Молчаливый провал ресурса** — locations.json отсутствует/битый →
   enter_location false + push_warning (test_unknown_location_rejected);
   dialogues.json → fallback-текст (test_dialogue_fallback); music_path отсутствует
   → Audio тихо игнорирует; landmark неизвестного типа → warning + пропуск
   (не краш builder). Ни один путь не молчит. **П5 добавил самый опасный случай
   этого класса: CollisionShape3D под обычным Node3D НЕ создаёт коллизию — физика
   молча отсутствует (игрок падает сквозь пол), ни одной ошибки в консоли;
   поймано только скриншотами (мир «пустой» из глаз игрока). Правило: shape —
   только под StaticBody3D/RigidBody3D/CharacterBody3D; регрессия «игрок
   приземляется на пол» в test_p5_locations (headless-физика детерминирована).
