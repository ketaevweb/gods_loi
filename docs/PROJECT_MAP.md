# PROJECT MAP — Gods LoI SE Remake

Слои CanvasLayer: HUD (мир) = 1, PartyHUD = 2, StatsWindow = 3, EscMenu = 30, OptionsWindow = 40, SaveLoadWindow = 45, MainMenu = 10.
Модальные окна (Alt+I/Esc/меню) регистрируются в ModalStack; иерархия перехвата — docs/STATUS.md.

| Путь | Назначение | Этап |
|---|---|---|
| `project.godot` | Конфиг: 1280×720 canvas_items, Forward+ (features-тег), autoload-порядок Events→DB→Settings→Game→**ModalStack**→SaveSystem→Audio, без [input] | P1 (нормализован редактором 4.7.2), +P3 |
| `icon.svg`, `icon.svg.import` | Иконка проекта (шаблонная) | P0 |
| `scenes/Main.tscn` | Единственная сцена: Node Main + Main.gd (uid-версия редактора) | P1 |
| `scripts/Main.gd` | Корень: меню ↔ мир; окна main_menu (Options/Load); **_spawn_world(force)** — единственная точка мира, force=true = пересоздание по загрузке слота | P1, P3-миграция |
| `scripts/autoload/Events.gd` | Шина сигналов: location/time/gold/inventory/quest/battle/dialogue/xp/level_up/active_character_changed/settings/game_loaded | P1, +P2 |
| `scripts/autoload/DB.gd` | Загрузчик `res://data/*.json` → tables; get_table + get_*; не падает без данных | P1 |
| `scripts/autoload/Settings.gd` | DEFAULTS (мануал p.6, mouse_sens 0.02 — правка приёмки P1), Input Map кодом (22 действия: 15 Alt/интерфейс + pause/run + F9/F10/F11), user://settings.json, set_value → Events.settings_changed | P1, +P2 |
| `scripts/autoload/Game.gd` | Состояние: золото/время/день/локация; party: Array[Character] из DB; debug_levelup (F9), set_stats_for_test; serialize/deserialize | P1, P2-миграция |
| `scripts/autoload/ModalStack.gd` | **Менеджер модальных окон**: push/pop/top/is_any_open, modal_changed, автоочистка tree_exited; pop() = queue_free верхнего; иерархия перехвата Esc | P3 |
| `scripts/autoload/SaveSystem.gd` | user://saves, слоты 0–5, save/load/autosave/list_saves/**delete_slot**, защита от битого JSON | P1, +P3 |
| `scripts/autoload/Audio.gd` | Шины Music/SFX/Voice + плееры, play_music/sfx/voice (тихий игнор отсутствующих), apply_volumes по settings_changed | P1 |
| `scripts/core/CharacterData.gd` | class_name CharacterData (Resource): шаблон героя — статы, growth_cycle, job_defs, экипировка, портрет; from_dict/to_dict | P2 |
| `scripts/core/StatsFormula.gd` | class_name StatsFormula: калиброванные формулы (см. docs/BALANCE.md) с примерами Ervin lvl 14 | P2 |
| `scripts/core/Character.gd` | class_name Character (RefCounted): уровни, xp, профессии, food/water, recalc_stats + _equipment_bonuses (точка расширения P4), heal/mana, to_dict/from_dict | P2 |
| `scripts/ui/MainMenu.gd` | Главное меню: New Game / Load / **Options (signal options_pressed)** / Exit | P1, P3-миграция |
| `scripts/ui/EscMenu.gd` | **Esc-меню паузы (layer 30)**: Continue/Load/Save/Options/Exit; Esc = Continue; close_menu через ModalStack.pop | P3 |
| `scripts/ui/OptionsWindow.gd` | **Окно настроек (layer 40)**: все опции p.6 (Gameplay/Audio/Video/Difficulty/Controls), set_value немедленно, set_difficulty_locked, контексты main_menu/in_game | P3 |
| `scripts/ui/SaveLoadWindow.gd` | **Слоты сохранения (layer 45)**: 6 слотов, режимы save/load/both, метаданные list_saves, Delete; slot_loaded(slot) | P3 |
| `scripts/ui/StatsWindow.gd` | Окно статистики (Alt+I, layer 3) по скриншоту стр. 9; с P3 — create-on-demand через ModalStack | P2, P3-миграция |
| `scripts/ui/PartyHUD.gd` | Портреты партии + HP/MP бары (клик = смена активного), «N Gold» внизу справа | P2 |
| `scripts/world/TestBoot.gd` | Тестовый мир: окружение, игрок (мышь+WASD+Shift), HUD времени, PartyHUD; P3: EscMenu по Esc, окна через ModalStack, гейт ModalStack.is_any_open(), **применение опций**: brightness (adjustment), glow (post_process), edge scroll, footsteps (0.45 с); slot_loaded_relayed | P1–P3 |
| `scripts/util/Assets.gd` | class_name Assets: exists/load_tex/color_material/make_label/placeholder_mesh | P1 |
| `data/.gitkeep` | Папка JSON-данных для DB | P1 |
| `data/characters.json` | 4 героя (vivien/ervin/lyra/kael) — шаблоны CharacterData; Ervin откалиброван под стр. 9 мануала | P2 |
| `docs/STATUS.md` | Статус этапа: сделано/не сделано, иерархия Esc, решения, UNVERIFIED_API, план | P1–P3 |
| `docs/PROJECT_MAP.md` | Карта файлов проекта | P1–P3 |
| `docs/ACCEPTANCE.md` | Чеклист ручной приёмки (P1 + P2 + P3) | P1–P3 |
| `docs/CHANGELOG.md` | История этапов (строка на этап) | P1–P3 |
| `docs/BALANCE.md` | **Таблица калибровки формул** (Ervin lvl 14), решения по криту/скорости/росту; основа боя P6 и баланса P9 | P3 (новый) |
| `.gitignore` | `.godot/`, `/android/`, `dist/` | P1 |
| `.gitattributes`, `.editorconfig` | Шаблонные настройки репозитория/редактора | P0 |
| `scripts/*.gd.uid` | uid-файлы скриптов (созданы редактором 4.7.2, коммитятся) | P1 (приёмка) |
