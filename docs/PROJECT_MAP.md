# PROJECT MAP — Gods LoI SE Remake

Слои CanvasLayer: HUD (мир) = 1, PartyHUD = 2, StatsWindow = 3, EscMenu = 30, OptionsWindow = 40, **InventoryWindow = 42, EquipmentWindow = 43, PreviewWindow = 44**, SaveLoadWindow = 45, MainMenu = 10.
Модальные окна (Alt+I/Esc/меню/I-Tab) регистрируются в ModalStack (подокна Equipment/Preview пушат их РОДИТЕЛИ); иерархия перехвата — docs/STATUS.md.

| Путь | Назначение | Этап |
|---|---|---|
| `project.godot` | Конфиг: 1280×720 canvas_items, Forward+ (features-тег), autoload-порядок Events→DB→Settings→Game→**ModalStack→BlackBox**→SaveSystem→Audio (P4.6), без [input] | P1 (нормализован редактором 4.7.2), +P3 |
| `icon.svg`, `icon.svg.import` | Иконка проекта (шаблонная) | P0 |
| `scenes/Main.tscn` | Единственная сцена: Node Main + Main.gd (uid-версия редактора) | P1 |
| `scripts/Main.gd` | Корень: меню ↔ мир; окна main_menu (Options/Load); **_spawn_world(force)** — единственная точка мира, force=true = пересоздание по загрузке слота | P1, P3-миграция |
| `scripts/autoload/Events.gd` | Шина сигналов: location/time/gold/inventory/quest/battle/dialogue/xp/level_up/active_character_changed/settings/game_loaded | P1, +P2 |
| `scripts/autoload/DB.gd` | Загрузчик `res://data/*.json` → tables; get_table + get_*; **+P4: get_item_data(id) → ItemData с кэшем**; не падает без данных | P1, +P4 |
| `scripts/autoload/Settings.gd` | DEFAULTS (мануал p.6, mouse_sens 0.02 — правка приёмки P1), Input Map кодом (22 действия: 15 Alt/интерфейс + pause/run + F9/F10/F11), user://settings.json, set_value → Events.settings_changed | P1, +P2 |
| `scripts/autoload/Game.gd` | Состояние: золото/время/день/локация; party: Array[Character] из DB; debug_levelup (F9), set_stats_for_test; serialize/deserialize; **P4.6: rng (единственный источник случайности), new_game(seed) + CLI --seed=N, rng_state/seed_applied в сейве** | P1, P2-миграция, +P4.6 |
| `scripts/autoload/ModalStack.gd` | **Менеджер модальных окон**: push/pop/top/is_any_open, modal_changed, автоочистка tree_exited; pop() = queue_free верхнего; иерархия перехвата Esc; **P4.5: фиксы INFERENCE_ON_VARIANT (поймано реальным движком)**; **P4.6: modal.push/pop в BlackBox** | P3, +P4.5 |
| `scripts/autoload/BlackBox.gd` | **P4.6: чёрный ящик** — журнал действий `user://blackbox.log` (кольцо 500 строк и в памяти, и в файле; append сразу — выживает краш; flush на save/load; ротация .1 при >1 МБ); dump_tail для баг-репортов; 17 точек интеграции (Game/Character/SaveSystem/ModalStack/EscMenu/TestBoot) | P4.6 |
| `scripts/autoload/SaveSystem.gd` | user://saves, слоты 0–5, save/load/autosave/list_saves/**delete_slot**, защита от битого JSON; **P4.6: лог save/load/delete в BlackBox + flush** | P1, +P3 |
| `scripts/autoload/Audio.gd` | Шины Music/SFX/Voice + плееры, play_music/sfx/voice (тихий игнор отсутствующих), apply_volumes по settings_changed | P1 |
| `scripts/core/CharacterData.gd` | class_name CharacterData (Resource): шаблон героя — статы, growth_cycle, job_defs, экипировка, **starting_inventory (P4)**, портрет; from_dict/to_dict | P2, +P4 |
| `scripts/core/StatsFormula.gd` | class_name StatsFormula: калиброванные формулы (см. docs/BALANCE.md) с примерами Ervin lvl 14 | P2 |
| `scripts/core/Character.gd` | class_name Character (RefCounted): уровни, xp, профессии, food/water, recalc_stats с бонусами экипировки (eff-статы), **Inventory/Equipment (P4): add/drop/equip/unequip/use_item, get_total_load/get_weight_limit/get_effective_str**, to_dict/from_dict (миграция P1–P3) | P2, P4 |
| `scripts/core/ItemData.gd` | **class_name ItemData (Resource)**: предмет — тип/подтип/вес/стаки/цена/soulbound/слот/бонусы/урон/эффекты/теги; color_for_type (плейсхолдеры), properties_text, from_dict/to_dict | P4 |
| `scripts/core/Inventory.gd` | **class_name Inventory**: стаки {item_id,count}, max_stack-раскладка, can_add (weight-гейт от Load), split_stack, get_weight_limit (20 + str×1.5); сериализация | P4 |
| `scripts/core/Equipment.gd` | **class_name Equipment**: 8 слотов, can_equip (двуручное/щит, soulbound), preferred_slot (artifact→artifact1/2), get_all_bonuses, get_total_weight; формат слотов совместим с сейвами P2/P3 | P4 |
| `scripts/ui/CharacterPreviewModel.gd` | **class_name CharacterPreviewModel**: плейсхолдер-модель героя (капсула + цветные боксы слотов), rebuild(ch); общая для Inventory/Preview | P4 |
| `scripts/ui/InventoryWindow.gd` | **Инвентарь (layer 42)** по стр. 11: 3D-preview слева (SubViewport own_world_3d, drag-вращение), сетка 10×8, «Load: X.X / Y.Y kg», портрет, Journal/Equipment/Preview; ЛКМ-выбор, ПКМ-меню (Equip/Use/Split/Drop/Properties собственной панелью), drop_requested | P4 |
| `scripts/ui/EquipmentWindow.gd` | **Снаряжение (layer 43)**: 8 слотов, Unequip (soul-bound disabled), Properties; открывается из Stats/Inventory поверх (push родителем) | P4 |
| `scripts/ui/PreviewWindow.gd` | **3D-просмотр героя (layer 44)**: орбитальная камера (drag — вращение, колесо — зум 1.6–6.0), модель-плейсхолдер; Back/Esc | P4 |
| `scripts/ui/MainMenu.gd` | Главное меню: New Game / Load / **Options (signal options_pressed)** / Exit | P1, P3-миграция |
| `scripts/ui/EscMenu.gd` | **Esc-меню паузы (layer 30)**: Continue/Load/Save/Options/Exit; Esc = Continue; close_menu через ModalStack.pop | P3 |
| `scripts/ui/OptionsWindow.gd` | **Окно настроек (layer 40)**: все опции p.6 (Gameplay/Audio/Video/Difficulty/Controls), set_value немедленно, set_difficulty_locked, контексты main_menu/in_game | P3 |
| `scripts/ui/SaveLoadWindow.gd` | **Слоты сохранения (layer 45)**: 6 слотов, режимы save/load/both, метаданные list_saves, Delete; slot_loaded(slot) | P3 |
| `scripts/ui/StatsWindow.gd` | Окно статистики (Alt+I, layer 3) по скриншоту стр. 9; create-on-demand через ModalStack; **P4: кнопки Equipment/Preview открывают окна поверх** | P2, P3, P4 |
| `scripts/ui/PartyHUD.gd` | Портреты партии + HP/MP бары (клик = смена активного), «N Gold» внизу справа | P2 |
| `scripts/world/TestBoot.gd` | Тестовый мир: окружение, игрок, HUD времени, PartyHUD; P3: EscMenu/окна/опции к миру; **P4: I/Tab — инвентарь (гейт ModalStack), E — подбор GroundItem (pickup_radius 2.0, переполнение → warning и предмет остаётся), _spawn_test_items (iron_dagger/potion/bread×3), drop перед игроком**; slot_loaded_relayed; **P4.5: фиксы INFERENCE_ON_VARIANT** | P1–P4.5 |
| `scripts/world/GroundItem.gd` | **class_name GroundItem**: предмет на земле — бокс цвета типа + Label3D «Имя xN» + Area3D; spawn_at, pickup_radius; группа ground_items | P4 |
| `scripts/util/Assets.gd` | class_name Assets: exists/load_tex/color_material/make_label/placeholder_mesh | P1 |
| `data/.gitkeep` | Папка JSON-данных для DB | P1 |
| `data/characters.json` | 4 героя (vivien/ervin/lyra/kael) — шаблоны CharacterData; Ervin откалиброван под стр. 9 мануала; **P4: стартовые наборы (starting_equipment 6 слотов у Ervin, starting_inventory всем)** | P2, +P4 |
| `data/items.json` | **47 предметов (P4)**: 13 оружий, 2 щита, 10 брони, 2 артефакта, 5 зелий, 8 ингредиентов, 4 еда/вода, 3 misc; калибровка веса под Load 39.9 kg (см. BALANCE.md) | P4 |
| `docs/STATUS.md` | Статус этапа: сделано/не сделано, иерархия Esc, решения, техдолг, UNVERIFIED_API, план | P1–P4 |
| `docs/PROJECT_MAP.md` | Карта файлов проекта | P1–P4 |
| `docs/ACCEPTANCE.md` | Чеклист ручной приёмки (P1 + P2 + P3 + P4) | P1–P4 |
| `docs/CHANGELOG.md` | История этапов (строка на этап) | P1–P4 |
| `docs/BALANCE.md` | **Таблица калибровки формул** (Ervin lvl 14) + **вес/лимит Str, расчёт 39.9 kg (P4)**; основа боя P6 и баланса P9 | P3, +P4 |
| `docs/TESTING.md` | **P4.5: как запустить тесты на реальном Godot, архитектура TestRunner/Assert, ограничения headless; P4.6: Determinism (правило randf-запрета, CLI --seed), Screenshots (Xvfb+GL), BlackBox (чтение при баге), Fixtures** | P4.5, +P4.6 |
| `docs/ANTI_PATTERNS.md` | **P4.6: 10 классических багов RPG «плохо/хорошо» из практики P1–P4.6** — чек-лист приёмки P5+ | P4.6 |
| `tests/TestRunner.gd` + `tests/TestRunner.tscn` | **P4.5: раннер тестов на реальном движке** — запуск `godot --headless res://tests/TestRunner.tscn` (сцена — решение этапа: в `--script`-режиме нет автозагрузок); скан-компиляция всех .gd с `can_instantiate()`, изоляция Game.new_game(), SUMMARY + exit code | P4.5 |
| `tests/Assert.gd` | **P4.5: статические ассерты** (begin_case/end_case, провал не прерывает — push_error + счётчик) | P4.5 |
| `tests/test_*.gd` (12 модулей) | **P4.5: 39 кейсов + P4.6: 17 кейсов = 56** — +determinism (seed/CLI/save-load rng), +blackbox (7), +fixtures (6) | P4.5, +P4.6 |
| `tests/fixtures/*.json` | **P4.6: golden saves** (5 шт., формат save_slot): start / ervin_14 / mid_inventory / p4_complete / old_p1_save; перегенерация `FixtureTool.generate_all()` детерминирована (seed 12345) | P4.6 |
| `tests/ScreenshotRunner.gd` + `.tscn` | **P4.6: визуальные скриншоты этапа** — 8 сценариев + SubViewport; реальный рендер Xvfb+gl_compatibility (llvmpipe), headless → null-кадры; PNG в user://screenshots/ (не в git) | P4.6 |
| `vendor/` (вне репо) | **P4.5: Godot 4.7.2-stable binary** — живёт в песочнице ВНЕ проекта (не res://, не git, не архив); в .gitignore добавлен `vendor/` на случай релокации | P4.5 |
| `.gitignore` | `.godot/`, `/android/`, `dist/`, **`vendor/` (P4.5)** | P1, +P4.5 |
| `.gitattributes`, `.editorconfig` | Шаблонные настройки репозитория/редактора | P0 |
| `scripts/*.gd.uid` | uid-файлы скриптов (созданы редактором 4.7.2, коммитятся) | P1 (приёмка) |
