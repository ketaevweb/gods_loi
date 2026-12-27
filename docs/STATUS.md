# STATUS — Gods LoI SE Remake

Этап: **P1 (каркас проекта)** · Дата: 2026-12-27 · Движок: Godot 4.7.2, GDScript, Forward+

## Что сделано (P1)

- **project.godot** — config_version=5; имя проекта; main_scene `res://scenes/Main.tscn`; окно 1280×720, stretch `canvas_items`; `forward_plus`; autoload в порядке Events → DB → Settings → Game → SaveSystem → Audio; секции `[input]` нет (правило 6). Сохранены уже существовавшие в шаблоне настройки.
- **scenes/Main.tscn** — единственная сцена: корневой Node `Main` + скрипт `scripts/Main.gd` (лево от правила 1: всё остальное строится кодом).
- **Events** — шина из 12 сигналов (location/time/gold/inventory/quest/battle/dialogue/xp/level_up/settings/game_loaded), без логики.
- **DB** — сканирует `res://data/*.json` через DirAccess; поддерживает формат `{id: запись}` и `[ {id: …} ]`; пустая папка/битый JSON → `push_warning`, не падает; `get_table`, `get_item/get_character/get_enemy/get_spell/get_recipe/get_quest/get_dialogue/get_location`, `reload()`, публичное `tables`.
- **Settings** — DEFAULTS по мануалу p.6 (autosave, post_process, battle_cam_anim, edge_scroll, footsteps, vol_music/sfx/voice, brightness, difficulty 0/1/2, mouse_sens); Input Map **кодом** — 17 действий (move_* WASD+стрелки по physical_keycode, interact E+ЛКМ, inventory I+Tab, stats/formation/quests/journal/world_map/local_map/camp Alt+…, pause Esc, rotate_camera ПКМ, run Shift, debug_levelup F9); `user://settings.json`; `apply_all()` применяет громкости (шины ещё не созданы → bus_index −1 безопасно пропускается, Audio доделает).
- **Game** — gold=100, время 360 мин (06:00), день 1, difficulty из Settings, локация "castle"; `new_game()` создаёт партию из 4 персонажей-словарей (vivien гибрид walk_speed 5.0, ervin воин, lyra маг/лучник, kael лучник); `advance_time`/`get_hour`/`get_minute`/`is_night()` (ночь: час <6 или ≥19 — мануал p.8); `serialize`/`deserialize` с эмитом синхронизирующих сигналов; заглушки `start_battle`/`end_battle` через Events.
- **SaveSystem** — `user://saves`, слоты 0 (автосейв) + 1..5; `save_slot`/`load_slot`/`autosave`/`list_saves`/`slot_exists`; битый JSON → `push_warning` и `false`.
- **Audio** — создаёт шины Music/SFX/Voice, три AudioStreamPlayer в дереве, `play_music(path_or_stream)`/`stop_music`/`play_sfx`/`play_voice`; путь проверяется `Assets.exists()`, отсутствующий файл игнорируется тихо; громкости применяются и по `Events.settings_changed`.
- **Assets** (class_name, утилита) — `exists/load_tex/color_material/make_label/placeholder_mesh`.
- **Main.gd** — ставит MainMenu, соединяет сигналы; `on_new_game()` → Game.new_game() + TestBoot; `on_load()` → SaveSystem.load_slot(1) без сброса; `on_exit()` → quit.
- **MainMenu.gd** — тёмный фон, заголовок «GODS: Lands of Infinity SE — Remake», VBox по центру (New Game / Load / Options- print / Exit), подпись «Fan remake prototype».
- **TestBoot.gd** — WorldEnvironment (ProceduralSkyMaterial, ambient от неба, filmic tonemap), DirectionalLight3D (−50°,−30°) с тенями, пол 50×0.2×50 (верх на y=0), 3 куба-ориентира; игрок CharacterBody3D (капсула r=0.4/h=1.8, камера y=1.7 current), мышь → yaw/pitch c `mouse_sens`, WASD/стрелки относительно yaw, Shift — ×2, гравитация, `move_and_slide()`; HUD-время в левом верхнем углу (мануал p.8) с днём/ночью и золотом; Esc — собственная `_paused` (не `get_tree().paused`): оверлей PAUSED + переключение mouse VISIBLE/CAPTURED; захват мыши в `_ready`; диагностический print в консоль.

## Что НЕ сделано (план следующих этапов)

- Экран **Options** (опция пока только печатает в консоль; сами значения уже хранятся и сохраняются).
- Экран **Esc-меню по мануалу p.7** (continue / load / save / options / exit) — сейчас Esc лишь ставит/снимает паузу.
- Экранные элементы интерфейса мануала p.8: компас, кнопки Formation (ALT+F), Quests (ALT+Q), Journal (ALT+J), World Map (ALT+W), Local Map (ALT+M), Camp (ALT+C) — действия в Input Map зарегистрированы, обработчиков нет.
- Edge scroll (курсор у края экрана вращает камеру) — опция сохранена, логика не написана.
- Footsteps, post process effect, battle camera animation — опции сохранены, не применяются.
- Автосейв при появлении в новой локации: `SaveSystem.autosave()` готов, триггер появится на этапе локаций.
- Загрузка/выбор слотов в UI: Main.gd грузит только слот 1 (по спеке этапа).
- Данные: `data/` пустая (заготовка `.gitkeep`), DB готова к JSON любого из 8 типов таблиц.
- Боевая система, инвентарь, квесты, диалоги, NPC, локации, debug_levelup (F9) — будущие этапы.

## Известные проблемы / ограничения

- Числа hp/mp/walk_speed персонажей — прототипные (в мануале их нет), вынесены в `Game._make_character`, будут балансироваться.
- В Project Settings → Input Map список действий в редакторе **пустой и это ожидаемо**: действия создаются кодом при запуске (правило 6).
- После входа в мир вернуться в меню нельзя (Esc = пауза мира, не меню) — выход только закрытием окна/Stop в редакторе; полноценное Esc-меню — следующий этап.

## UNVERIFIED_API (проверить в Godot 4.7.2 при первом открытии)

Все использованные API существуют с 4.0–4.3 и не менялись в 4.x; специфики именно 4.4+/4.7 не использовано. Пункты ниже — то, что нельзя проверить без самого редактора:

| # | Файл:место | Сомнение | Что проверить / альтернатива |
|---|---|---|---|
| 1 | `project.godot`: `config/features=PackedStringArray("4.7", "Forward Plus")` | Редактор 4.7.2 может ожидать другой тег версии и перезаписать/предупредить | Открыть проект: если редактор предложит «convert/rewrite» — согласиться; значение должно совпасть с Project Settings → Configuration Features. Фолбэк: скопировать то, что показывает редактор |
| 2 | `scenes/Main.tscn`: `ext_resource` без `uid` | В свежих 4.x редактор при первом сохранении добавляет `uid` и может создать `*.uid`-файлы для скриптов | Открыть Main.tscn и пересохранить в редакторе; загрузка по `path` работает и без uid, ошибки быть не должно |
| 3 | `Settings.gd` `_define_action()` | Дефолтный deadzone `InputMap.add_action` не задан явно | Для клавиатурных действий deadzone не важен; если движение WASD через `Input.get_vector` окажется «не ступенчатым» — задать явно: `InputMap.add_action(action_name, 0.5)` |
| 4 | `TestBoot.gd` `_set_paused()` | `Input.mouse_mode` через тернарник — ок в 4.x, но если анализатор ругнётся на тип enum | Заменить на явный `if paused: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE else: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED` |
| 5 | `Audio.gd` `_create_buses()` | Порядок `add_bus()` → `set_bus_name(count-1)` стандартный с 4.0 | Если шина окажется без имени (индексация сместилась) — создавать шины фиксированными индексами: `AudioServer.add_bus_at_index(idx)` |

## Следующее по плану (предложение для P2)

1. Экран Options по мануалу p.6 (все опции + controls/mouse sensitivity) и Esc-меню p.7 (continue/load/save/options/exit) со слотами.
2. Компас и edge scroll, HUD в стиле оригинала (кнопки интерфейса p.8).
3. Первая локация "castle" на JSON-данных + автосейв при входе в локацию.
