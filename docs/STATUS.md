# STATUS — Gods LoI SE Remake

Этап: **P3 (options, esc-menu, save/load UI, применение опций)** · Дата: 2026-12-27 · Движок: Godot 4.7.2, GDScript, Forward+

## Зафиксировано из приёмки P1/P2 (база)

- Редактор 4.7.2 нормализовал `project.godot` (удалил `[rendering]`) и `Main.tscn` (uid) — приняты как канонические.
- `mouse_sens` 0.02 (правка пользователя, принято как дефолт).
- P2: калибровка Ervin lvl 14 в допуске (макс. +2.7%), `Game.party = Array[Character]`, F9/F10/F11 debug-действия, check_p2 46/46.

## Что сделано (P3)

- **scripts/autoload/ModalStack.gd** — менеджер модальных окон и иерархии перехвата: `push/pop/top/is_any_open`, сигнал `modal_changed(open)`, автоочистка по `tree_exited` (окно, уничтоженное мимо pop(), не «залипает» в стеке). Владелец времени жизни окон — стек: `pop()` делает `queue_free` верхнего узла. Порядок autoload: Events → DB → Settings → Game → **ModalStack** → SaveSystem → Audio.
- **scripts/ui/OptionsWindow.gd** (layer 40) — все опции мануала p.6: Gameplay (autosave, post_process, battle_cam_anim, edge_scroll, footsteps — CheckButton), Audio (vol_music/sfx/voice — HSlider 0..1), Video (brightness — HSlider 0.5..2.0), Difficulty (OptionButton Easy/Normal/Hard + `set_difficulty_locked()` на будущее), Controls (mouse_sens — HSlider 0.01..0.2 + кнопка «Controls...» → `print("TODO: key remap")`). Каждый контрол пишет через `Settings.set_value` немедленно (файл + Events.settings_changed); при открытии значения читаются из Settings. Контексты: `main_menu` / `in_game` (`show_with_context`); in_game регистрируется в ModalStack.
- **scripts/ui/SaveLoadWindow.gd** (layer 45) — 6 слотов (0 = Autosave, 1..5 ручные): метаданные из `SaveSystem.list_saves()` (timestamp | location | day) или «Empty»; режимы `save` / `load` / `both`; кнопка Save у слота 0 disabled (автосейв); Load disabled для пустых; Delete для занятых (без подтверждения — решение P3). Load → `SaveSystem.load_slot` → сигнал `slot_loaded(slot)` → закрытие.
- **scripts/ui/EscMenu.gd** (layer 30) — Continue / Load / Save / Options / Exit (мануал p.7). Esc в меню = Continue. Создаётся по требованию TestBoot, регистрируется в ModalStack.
- **scripts/ui/StatsWindow.gd** — рефакторинг P2-окна под ModalStack: создаётся по требованию (Alt+I), `close()` через `ModalStack.pop()` (окно гарантированно верхнее), guard `ModalStack.top() != self`.
- **scripts/world/TestBoot.gd** — PAUSED-оверлей P1 удалён; Esc открывает EscMenu (только при пустом ModalStack); Alt+I открывает StatsWindow; `_physics_process` и ввод гейтятся через `ModalStack.is_any_open()` (мир замирает при любом окне). Применение опций: `_apply_environment_settings()` (brightness → `env.adjustment_*`, post_process → `env.glow_enabled`) в `_ready` и по `Events.settings_changed`; edge scroll у краёв экрана (`_edge_scroll`); footsteps — раз в 0.45 с при движении по полу (`Audio.play_sfx`, файла нет — тихий игнор); battle_cam_anim хранится (бой — P6). Ретрансляция `slot_loaded` → `slot_loaded_relayed` для пересоздания мира.
- **scripts/Main.gd** — единственная точка создания мира `_spawn_world(force)`: в игре загрузка слота пересоздаёт мир (`force=true`, эквивалент `_reload_world`); Options/Load из меню открывают окна с контекстом `main_menu` (владелец — Main, в ModalStack не попадают).
- **scripts/ui/MainMenu.gd** — сигнал `options_pressed`; Options больше не print-заглушка.
- **scripts/autoload/SaveSystem.gd** — добавлен `delete_slot(slot)` (DirAccess.remove_absolute по globalize_path).
- Проверки: **gdparse 19/19, check_p1 30/30, check_p2 52/52, check_p3 38/38** (новый: ModalStack-порядок, Esc-иерархия, покрытие DEFAULTS, точки создания мира, SaveLoad-действия).

## Иерархия перехвата Esc/Alt+I (задокументированная, обязательна для P4+)

```
Alt+I / Esc (in_game)
   │
   ├─ 1) Модальные окна (дети TestBoot, добавлены позже → _unhandled_input первыми):
   │     StatsWindow (layer 3), SaveLoadWindow (45), OptionsWindow (40)
   │     — обрабатывают Alt+I/Esc ТОЛЬКО если ModalStack.top() == self,
   │       закрываются через ModalStack.pop() и set_input_as_handled()
   │
   ├─ 2) EscMenu (layer 30): Esc = Continue, guard top() == self
   │
   └─ 3) TestBoot (мир): гейтит ВСЁ через ModalStack.is_any_open() —
         при открытом окне игнорирует pause/stats/debug-клавиши;
         движение/камера в _physics_process тоже остановлены.
```
Порядок обеспечен и слоями (30 < 40 < 45), и стеком (проверка `top()`), и гейтом `is_any_open()` в TestBoot — иерархия не зависит от порядка узлов. InventoryWindow (P4) и DialogueWindow (P8) встают через `ModalStack.push` без новых механизмов.

## Проектные решения P3 (по требованию промпта)

1. **OptionsWindow поверх EscMenu**: EscMenu остаётся открытым под Options; Esc закрывает Options → возврат в EscMenu. Вариант «закрывать EscMenu вместе» отклонён как менее удобный (терялся бы контекст паузы).
2. **Delete без подтверждения**: одно нажатие удаляет слот. Обоснование: сейвы дёшевы, риск потери прогресса на прототипе минимален; «Are you sure?»-окно — кандидат в P9-полировку.
3. **StatsWindow create-on-demand**: вместо P2-toggle — окно создаётся на Alt+I и уничтожается через ModalStack.pop(); состояние перечитывается при каждом открытии.
4. **Пауза мира** = `ModalStack.is_any_open()` (вычисляемое): мир замирает и под StatsWindow (в P2 двигаться было можно) — унифицировано под будущие окна.
5. **Footsteps** — аккумулятор delta, шаг каждые 0.45 с при velocity > 0.5 м/с на полу; `Settings.set_value` пишет user://settings.json при КАЖДОМ движении слайдера — для прототипа допустимо, при проблемах с I/O заменить на сохранение по закрытию окна.
6. **Edge scroll при захваченной мыши**: `get_mouse_position()` может «застывать» в центре — код оставлен и гейтится опцией (см. UNVERIFIED #2); заработает полноценно при видимом курсоре мира (P5+).
7. **battle_cam_anim** — только хранится; применяется в P6 (бой).

## Что НЕ сделано (план)

- P4: инвентарь/экипировка (InventoryWindow через ModalStack, бонусы в `_equipment_bonuses()`), Preview, вес, стаки, drop/pickup.
- P5: исследование, локации, NPC, компас, локальная карта с заметками, животные SE; полноценный edge scroll при видимом курсоре.
- P6: бой (BattleScene — свой паттерн перехвата), применение battle_cam_anim, блокировка Difficulty в бою.
- P7: магия/алхимия/торговля; P8: квесты/диалоги/карта мира; P9: интро/полировка/финальный баланс, «Are you sure?»-подтверждения.

## Известные проблемы / ограничения

- `Character.str` затеняет глобальный `str()` — ожидаемый warning (решено оставить; глобальная `str()` внутри Character не вызывается; ключи сейвов «str» не менялись).
- Опции пороговых механик (autosave-триггер, edge scroll в CAPTURED) применяются частично — их реальное включение по мере появления систем (локации, видимый курсор).
- В окне Options нет подтверждения выхода без сохранения изменённых значений — значения применяются и сохраняются немедленно (by design).

## UNVERIFIED_API (проверить в Godot 4.7.2 при приёмке P3)

| # | Файл:место | Сомнение | Что проверить / альтернатива |
|---|---|---|---|
| 1 | Все окна: порядок `_unhandled_input` детей TestBoot | Добавленные позже дети получают unhandled input раньше — verify на 4 сценариях приёмки D3 | Если Esc доходит до EscMenu при открытом Options — заменить guard на явный флаг «окно выше открыто» |
| 2 | TestBoot `_edge_scroll` при MOUSE_MODE_CAPTURED | `get_mouse_position()` возвращает застывшую позицию центра | Edge scroll, вероятно, не сработает в этом режиме — НЕ блокирует приёмку; код оставлен для P5+ |
| 3 | ModalStack `pop()` + `tree_exited` | Порядок: pop → queue_free → tree_exited позже → erase уже пустого узла | Стек не «залипает», `modal_changed` идемпотентен; проверить пересоздание мира (Load в игре) |
| 4 | TestBoot `_apply_environment_settings` | `adjustment_enabled/brightness` и `glow_enabled` видны визуально в Forward+ | Brightness 0.7/1.3 заметен; glow может быть слабым — не блокирует |
| 5 | SaveSystem `delete_slot` | `DirAccess.remove_absolute(globalize_path(user://...))` код возврата | После Delete файл слота фактически исчезает; иначе заменить на FileAccess-вариант |
| 6 | OptionsWindow контролы | `CheckButton.toggled/HSlider.value_changed/OptionButton.item_selected` сигнатуры 4.7 | Каждая опция меняет значение и переживает перезапуск (user://settings.json) |
| 7 | Main `_spawn_world(true)` при живом окне SaveLoad | Пересоздание мира, пока окно ещё в дереве (queue_free deferred) | Мир един, HUD/партия корректны, дублей TestBoot нет |

## Следующее по плану (P4)

- Инвентарь/экипировка: InventoryWindow через `ModalStack.push` (иерархия уже готова), бонусы предметов в `Character._equipment_bonuses()`, вес от str (мануал p.12), стаки/split, drop/pickup, Preview.
- База предметов `data/items.json` + `DB.get_item` (DB уже не падает на отсутствующих таблицах).
