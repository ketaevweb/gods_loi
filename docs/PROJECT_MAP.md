# PROJECT MAP — Gods LoI SE Remake

| Путь | Назначение | Этап |
|---|---|---|
| `project.godot` | Конфиг: 1280×720 canvas_items, forward_plus, autoload-порядок Events→DB→Settings→Game→SaveSystem→Audio, без [input] | P1 |
| `icon.svg`, `icon.svg.import` | Иконка проекта (шаблонная) | P0 |
| `scenes/Main.tscn` | Единственная сцена: Node Main + Main.gd | P1 |
| `scripts/Main.gd` | Корень: меню → мир, загрузка слота 1, выход | P1 |
| `scripts/autoload/Events.gd` | Шина сигналов: location/time/gold/inventory/quest/battle/dialogue/xp/level_up/settings/game_loaded | P1 |
| `scripts/autoload/DB.gd` | Загрузчик `res://data/*.json` → `tables`; get_table + get_* по id; не падает без данных | P1 |
| `scripts/autoload/Settings.gd` | DEFAULTS (мануал p.6), Input Map кодом (17 действий), user://settings.json, громкости | P1 |
| `scripts/autoload/Game.gd` | Состояние: золото/время/день/локация/партия (4 героя), new_game, время (06:00/19:00 — мануал p.8), serialize/deserialize, заглушки боя | P1 |
| `scripts/autoload/SaveSystem.gd` | user://saves, слоты 0–5, save/load/autosave/list_saves, защита от битого JSON | P1 |
| `scripts/autoload/Audio.gd` | Шины Music/SFX/Voice + плееры, play_music/sfx/voice, тихий игнор отсутствующих файлов | P1 |
| `scripts/util/Assets.gd` | class_name Assets: exists/load_tex/color_material/make_label/placeholder_mesh | P1 |
| `scripts/ui/MainMenu.gd` | Главное меню: New Game / Load / Options(print) / Exit | P1 |
| `scripts/world/TestBoot.gd` | Тестовый мир: окружение, пол, игрок (мышь+WASD+Shift), HUD времени/золота, пауза по Esc | P1 |
| `data/.gitkeep` | Папка JSON-данных для DB (пустая до этапа данных) | P1 |
| `docs/STATUS.md` | Статус этапа: сделано/не сделано, проблемы, UNVERIFIED_API, план | P1 |
| `docs/PROJECT_MAP.md` | Карта файлов проекта | P1 |
| `docs/ACCEPTANCE.md` | Чеклист ручной приёмки в Godot 4.7.2 | P1 |
| `docs/CHANGELOG.md` | История этапов (строка на этап) | P1 |
| `.gitignore` | `.godot/`, `/android/`, `dist/` | P1 |
| `.gitattributes`, `.editorconfig` | Шаблонные настройки репозитория/редактора | P0 |
