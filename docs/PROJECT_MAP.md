# PROJECT MAP — Gods LoI SE Remake

Слои CanvasLayer: HUD (мир) = 1, PartyHUD = 2, StatsWindow = 3, MainMenu = 10.

| Путь | Назначение | Этап |
|---|---|---|
| `project.godot` | Конфиг: 1280×720 canvas_items, Forward+ (features-тег), autoload-порядок Events→DB→Settings→Game→SaveSystem→Audio, без [input] | P1 (нормализован редактором 4.7.2) |
| `icon.svg`, `icon.svg.import` | Иконка проекта (шаблонная) | P0 |
| `scenes/Main.tscn` | Единственная сцена: Node Main + Main.gd (uid-версия редактора) | P1 |
| `scripts/Main.gd` | Корень: меню → мир, загрузка слота 1, выход | P1 |
| `scripts/autoload/Events.gd` | Шина сигналов: location/time/gold/inventory/quest/battle/dialogue/xp/level_up/**active_character_changed**/settings/game_loaded | P1, +P2 |
| `scripts/autoload/DB.gd` | Загрузчик `res://data/*.json` → `tables`; get_table + get_* по id; не падает без данных | P1 |
| `scripts/autoload/Settings.gd` | DEFAULTS (мануал p.6, mouse_sens 0.02 — правка приёмки P1), Input Map кодом (20 действий: +debug_save F10/debug_load F11), user://settings.json, громкости | P1, +P2 |
| `scripts/autoload/Game.gd` | Состояние: золото/время/день/локация; **party: Array[Character]** из DB; debug_levelup (F9), set_stats_for_test; serialize/deserialize | P1, P2-миграция |
| `scripts/autoload/SaveSystem.gd` | user://saves, слоты 0–5, save/load/autosave/list_saves, защита от битого JSON | P1 |
| `scripts/autoload/Audio.gd` | Шины Music/SFX/Voice + плееры, play_music/sfx/voice, тихий игнор отсутствующих файлов | P1 |
| `scripts/core/CharacterData.gd` | class_name CharacterData (Resource): шаблон героя — статы, growth_cycle, job_defs, экипировка, портрет; from_dict/to_dict | P2 |
| `scripts/core/StatsFormula.gd` | class_name StatsFormula: калиброванные формулы HP/MP/melee/magic/crit/defences/walk с примерами Ervin lvl 14 | P2 |
| `scripts/core/Character.gd` | class_name Character (RefCounted): живой герой — уровни, xp, профессии, food/water, recalc_stats, heal/mana, to_dict/from_dict | P2 |
| `scripts/ui/MainMenu.gd` | Главное меню: New Game / Load / Options(print) / Exit | P1 |
| `scripts/ui/StatsWindow.gd` | Окно статистики (Alt+I) по скриншоту стр. 9: бары, мощь, криты, food/water, jobs, статы, защиты (нули «—»), кнопки-заглушки | P2 |
| `scripts/ui/PartyHUD.gd` | Портреты партии + HP/MP бары (клик = смена активного), «N Gold» внизу справа | P2 |
| `scripts/world/TestBoot.gd` | Тестовый мир: окружение, пол, игрок (мышь+WASD+Shift), HUD времени, пауза Esc, PartyHUD/StatsWindow, F9/F10/F11 debug | P1, +P2 |
| `scripts/util/Assets.gd` | class_name Assets: exists/load_tex/color_material/make_label/placeholder_mesh | P1 |
| `data/.gitkeep` | Папка JSON-данных для DB | P1 |
| `data/characters.json` | 4 героя (vivien/ervin/lyra/kael) — шаблоны CharacterData; Ervin откалиброван под стр. 9 мануала | P2 |
| `docs/STATUS.md` | Статус этапа: сделано/не сделано, калибровка, решения, UNVERIFIED_API, план | P1, P2 |
| `docs/PROJECT_MAP.md` | Карта файлов проекта | P1, P2 |
| `docs/ACCEPTANCE.md` | Чеклист ручной приёмки (P1 + P2) | P1, P2 |
| `docs/CHANGELOG.md` | История этапов (строка на этап) | P1, P2 |
| `.gitignore` | `.godot/`, `/android/`, `dist/` | P1 |
| `.gitattributes`, `.editorconfig` | Шаблонные настройки репозитория/редактора | P0 |
| `scripts/*.gd.uid` | uid-файлы скриптов (созданы редактором 4.7.2, коммитятся) | P1 (приёмка) |
