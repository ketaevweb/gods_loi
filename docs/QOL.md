# QOL — QoL 2.0 (P13): smart inventory, fast travel, auto-consume, rebind, UI scale

Закрывает последнюю крупную критику оригинала: «ужасный инвентарь», «приходится
тащиться обратно в город», «непонятно, когда есть/пить», «нельзя переназначить
клавиши» (мануал p.6 обещал), «мелкий шрифт». Мануал: p.10-11 INVENTORY,
p.8 World Map, p.35 FOOD AND CAMPING, p.6 CONTROLS AND OPTIONS.

## 1. Smart Inventory (BLOCK 1)

- **Тулбар** над сеткой: Sort OptionButton (Имя А→Я / Имя Я→А / Тип / Вес ↑↓ /
  Цена ↑↓), Filter (Все / Оружие / Броня / Зелья / Ингредиенты / Еда и вода /
  Прочее), живой поиск (LineEdit с крестиком, case-insensitive substring по
  display_name ТЕКУЩЕЙ локали), «Сброс» (sort=name_asc, filter=all, search="").
- **Персистентность** (решение P13): sort+filter → Settings.inventory_sort /
  inventory_filter (едут в settings.json); поиск — ЭФЕМЕРНЫЙ (не сохраняется).
- **Сортировка** — по display_name текущей локали (locale=ru → «Ж, К, М, Х»);
  Weight/Value — по СУММАРНОМУ весу/цене СТЕКА (weight × count).
- **Фильтры**: «Оружие» = weapon; «Броня» = shield/armor/helmet/boots/gloves;
  «Еда и вода» = food+water; «Прочее» = misc+artifact (решение P13).
- **Панель «Сравнение»** (под сеткой, ЛКМ по предмету): экипируемое —
  «Экипировано: … / Выбранное: … / Разница: …» с bbcode-цветами (плюсы
  зелёным #7dc87d, минусы красным #e06a5a; ВЕС инвертирован — тяжелее =
  красный) + кнопка «Надеть» (эквивалент RMB→Equip, условия те же);
  расходники — «Эффект: HP +60 / Еда +15%» без сравнения; ingredient/misc —
  панель скрыта (Properties — RMB как раньше). Артефакт сравнивается с
  надетым в preferred-слоте (artifact1/2).
- `ItemData.compare_with(other) -> Dictionary` (damage_min/max, bonus_melee/
  magic, weight, value, stats{}, defences{} — знак «выбранное − экипированное»).
- **Weight bar** под «Load: X / Y кг»: зелёный <50%, жёлтый 50–80%, оранжевый
  80–95%, красный >95% (InventoryWindow.load_bar_color).
- **Double-click** — быстрое действие: potion/food/water → Use, экипируемое →
  Equip (условия RMB-меню), ingredient/misc → ничего.
- RMB-меню берёт СЛЕПОК стека на момент открытия (`_menu_stack`) — индексы
  отображаемого списка больше не «плывут» после сортировки/фильтра.
- GRID_ROWS 8→6 (место под тулбар и «Сравнение»); сетка в ScrollContainer.

## 2. Fast Travel (BLOCK 2)

- `Game.world_flags["visited_locations"]` (едут с сейвом): new_game →
  ["castle"]; каждый enter_location добавляет; миграция старых сейвов
  (ключа нет) → [current_location] без warning.
- `LocationManager.can_fast_travel(to, ignore_modal)` → {ok, reason}:
  in_battle (Game.in_battle — не сериализуется, ставят start/end_battle) >
  unknown > already_here > modal_open (кроме окна-инициатора) > not_unlocked >
  not_visited. Порядок решения P13: семантика цели важнее состояния окна.
- `LocationManager.fast_travel(to, ignore_modal)` → enter_location(to, false,
  FAST_TRAVEL_MINUTES=240): РОВНО 4 часа (двойной advance_time пойман при
  ревью), автосейв (мануал p.7), BlackBox fast_travel{from,to,hours}.
  **Цена — только время** (решение P13: припасы не списываются отдельно —
  расход идёт через пассивный дренаж advance_time).
- `enter_location(id, is_from_load, travel_minutes=10)` — обратимо совместимо.
- **WorldMapWindow**: клик по посещённой не-текущей локации → панель
  «Путешествовать в <name>? 4 часа в пути. [Да/Нет]»; «Да» — fast_travel +
  закрытие карты; «Нет» — скрыть. Не посещённая — «Не исследовано» (info);
  текущая — «Вы здесь»; в бою/при другом модале — пояснение. Решение P5
  «переход только через выходы» заменено на современное улучшение (промпт P13).

## 3. Auto-consume food/water (BLOCK 3)

- **Пассивный дренаж** (мануал p.35 «еда/вода убывают»): Game.advance_time
  списывает 1%/час еды и 1.5%/час воды каждому ЖИВОМУ герою (полная шкала
  еды ~4 дня, воды ~2.8). Флаг `drain_supplies=false` — вызывающий сам учёл
  расход: **лагерь P9** (свой FOOD_DRAIN/WATER_DRAIN, не дублируется) и тесты.
  time_locked-локации (подземелья) время не тратят → не морят голодом (решение).
- **Auto-consume** (гейт Settings.auto_consume_food, default true; порог
  Settings.auto_consume_threshold, default 25%, диапазон 10–50 шаг 5):
  после дренажа КАЖДЫЙ живой герой (решение: все, не только активный) ест/пьёт
  при food (water) < порога — «ДО порога», guard 3 предмета на шкалу.
  Приоритет: bread → dried_meat → trail_ration; waterskin_small →
  waterskin_full («сначала маленькое»). Журнал НЕ пишется (спам) — только
  BlackBox auto_consume{char_id, item_id, food_after, water_after}.
- Options → Gameplay: «Автоматически есть и пить» (CheckButton) + «Порог
  еды/воды» (HSlider 10–50%, неактивен при выключенной опции; у HSlider в
  4.7.2 свойство editable — disabled у слайдера нет).
- Fast travel (4 ч) и обычные переходы (10 мин) расходуют припасы автоматически.

## 4. Key rebinding (BLOCK 4)

- Settings: REBINDABLE_ACTIONS (16: движение ×4, interact, inventory, stats,
  formation, quests, journal, world_map, local_map, camp, pause, run, help) +
  DEFAULT_KEYBINDS + values["keybinds"] (оверрайды {action: [keycode,...]},
  едут в settings.json, переживают перезапуск).
- **ALT сохраняется за действием** (решение P13): stats/formation/quests/
  journal/world_map/local_map/camp — ALT+клавиша всегда (мануал p.8).
- Не ребиндятся: debug_* (скрыты из списка), rotate_camera, ЛКМ-interact
  (hardcoded; клавишная часть interact — ребиндится).
- set_keybind(action, keys) — валидация (действие/непусто/код > 0), замена
  ВСЕХ клавиш, немедленная перерегистрация InputMap (без перезапуска),
  Events.settings_changed. reset_keybinds() — к дефолтам.
- **ControlsWindow** (layer 43, из Options «Управление...» — print-заглушка P3
  заменена): 16 строк (имя + кнопки биндов + «Изменить»); режим ловли «Нажмите
  новую клавишу...» — любая клавиша назначает, **Esc отменяет режим (окно
  остаётся открытым)**; «Сбросить по умолчанию»; «Назад».
  BlackBox keybind.change{action, old_key, new_key}.
- Отображение: OS.get_keycode_string(physical_keycode) — физическая клавиша,
  не зависит от раскладки (решение P13; мульти-бинды показываются все, напр.
  «W» + «Up»).
- Options Esc-гейт обобщён: окно поверх (любой контекст) закрывается первым.

## 5. UI Scale (BLOCK 5)

- Settings.ui_scale: 0.75 / 1.0 / 1.25 / 1.5 (UI_SCALE_VALUES); невалидное
  значение (правка settings.json руками) — ОТКАЗ: сброс к 1.0 (решение P13).
- Применение: `Window.content_scale_factor` в Settings.apply_all() (режим
  stretch canvas_items масштабирует ВСЁ содержимое, включая CanvasLayer-окна);
  значение читается и в headless (авто-тест). Применяется мгновенно из Options.
- Options → Video: «Масштаб интерфейса» OptionButton 75/100/125/150%.

## Тесты P13

- test_p13_block0 (3), test_p13_inventory_qol (5), test_p13_fast_travel (4),
  test_p13_auto_consume (5), test_p13_keybinds (4), test_p13_ui_scale (3)
  — TestRunner **259/259** (+24 к P12), CLI seed 777 → 0.154416725039.
- playtest_p13 (6): inventory-флоу, fast travel клик→Да→4ч+автосейв, F12×N
  auto-consume, rebind через Options→Controls, ui scale 125%, сейв/лоад
  (visited в сейве; keybinds/threshold в settings.json).
- check_p13 (142): структурное зеркало блоков 0–5.
- Скриншоты 80–86 + 73_career_kael + пересъёмка 04/15/70/71 (61 всего).
