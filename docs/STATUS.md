# STATUS — Gods LoI SE Remake

Этап: **P4 (inventory, equipment, weight, drop/pickup, preview)** · Дата: 2026-12-29 · Движок: Godot 4.7.2, GDScript, Forward+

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

## UNVERIFIED_API (проверить в Godot 4.7.2 при приёмке P4)

| # | Файл:место | Сомнение | Что проверить / альтернатива |
|---|---|---|---|
| 1 | InventoryWindow/PreviewWindow `_build_preview_scene` | SubViewport с `own_world_3d=true` внутри CanvasLayer рендерит мини-мир, камера без `current=true` — текущая в своём viewport | В превью виден персонаж-плейсхолдер, а НЕ тестовый мир; иначе — явно `camera.current = true` |
| 2 | InventoryWindow `_on_preview_input` | LMB-drag: `gui_input` SubViewportContainer получает MouseMotion при зажатой кнопке | Вращение модели работает; если события теряются — добавить `_input`-обработку drag |
| 3 | InventoryWindow `_open_cell_menu` | Позиция RMB-панели: `get_viewport().get_mouse_position()` (canvas) == координаты оверлея CanvasLayer | Меню открывается у курсора в пределах 1280×720; при сдвиге — позиционировать от `get_global_rect()` ячейки |
| 4 | GroundItem `_build_visuals` | Label3D billboard/outline читаемость на фоне мира; box на 0.5 м виден из CAPTURED-обзора | Подпись различима; колесо zoom Preview не конфликтует с world-событиями |
| 5 | StatsWindow/InventoryWindow push подокон | `_unhandled_input` детей CanvasLayer-в-CanvasLayer (EquipmentWindow ребёнок StatsWindow): верхнее окно получает Esc первым | Esc закрывает Equipment, затем Stats; guard `top() != self` дублирует защиту |
| 6 | CharacterPreviewModel `rebuild` | queue_free старых боксов в тот же кадр, что и add новых | В превью нет задвоения геометрии после Equip/Unequip; иначе — отложенный rebuild |
| 7 | Character `from_dict` миграция | Старый P1-сейв: `equipment` отсутствует → default; `inventory` отсутствует → пустая сумка | В Output ровно одна warning-строка на персонажа (не краш); P2/P3-сейвы читаются без warnings про поля |
| 8 | InventoryWindow `_refresh` портрет | remove_child+add_child в HBoxContainer каждый refresh | Шапка не «прыгает», дубли портрета нет |

## Следующее по плану (P5)

- Исследование от 1-го лица (видимый курсор в мире — заработает edge scroll), день/ночь, компас, локальная карта с заметками, NPC, животные SE, тестовая локация «castle» + автосейв при входе в локацию. Лут с врагов/сундуков ляжет в готовый Inventory без правок.
