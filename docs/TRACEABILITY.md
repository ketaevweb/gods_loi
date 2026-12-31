# TRACEABILITY — матрица «мануал → реализация → тест» (P5+)

Источник правды — `upload/Manual.pdf`. Каждая строка: требование мануала,
где реализовано, чем проверено. Статусы: **done** — реализовано и покрыто;
**partial** — реализовано частично (указано что осталось); **deferred** —
перенесено на этап (указан этап); **TODO** — не начато.

## Стр. 6 — CONTROLS

| Manual | Требование | Реализация | Тест | Статус |
|---|---|---|---|---|
| p.6 | Движение WASD + стрелки | `Settings._register_input_map` (physical_keycode), `WorldRoot._physics_process` | test_esc_hierarchy (мир), playtest_p5 (мир живой) | done |
| p.6 | Мышь — обзор камеры | `WorldRoot._unhandled_input` (mouse motion → yaw/pitch, sens из опций) | приёмка Р2 (drag), headless-симуляция | done |
| p.6 | ПКМ — вращение камеры | действие `rotate_camera` зарегистрировано | — | deferred (P9, полировка управления) |
| p.6 | Edge scroll у границ экрана | `WorldRoot._edge_scroll` (10px полосы, опция edge_scroll) | UNVERIFIED Р5 — при CAPTURED курсор «застывает» в центре; план: видимый курсор | partial |
| p.6 | Shift — бег | x2 к скорости при `run` | smoke-логика WorldRoot | done |
| p.6 | Options: громкости/яркость/sens/autosave | `Settings` + `OptionsWindow` (P3), применение к миру | test_settings, приёмка P3 | done |
| p.6 | «Under the controls button... you can set your controls keys» | **P13: ControlsWindow** (Options → «Управление...»): 16 действий, ловля клавиши, Esc-отмена, сброс; `Settings.set_keybind` (InputMap сразу, settings.json переживает перезапуск) | test_p13_keybinds (4 кейса), playtest_p13 (rebind interact→F), check_p13 | done |
| p.6 | Mouse sensitivity | `Settings.mouse_sens` + Options слайдер (P3) | test_settings | done |

## Стр. 7 — SAVE / ESC MENU

| Manual | Требование | Реализация | Тест | Статус |
|---|---|---|---|---|
| p.7 | Esc-меню: Continue/Load/Save/Options/Exit | `EscMenu.gd` (layer 30, ModalStack) | test_esc_hierarchy | done |
| p.7 | Слоты сохранений + автосейв | `SaveSystem` (слот 0 автосейв, 1–5 ручные) | test_save_load | done |
| p.7 | Автосейв «при появлении в новой локации» | `LocationManager.enter_location` — на каждый переход при `is_from_load == false`; **при загрузке НЕ срабатывает** (защита от цикла) | test_p5_locations (autosave on enter / not on load), playtest_p5 | done |
| p.7 | Опция autosave on/off | `SaveSystem.autosave()` читает Settings | test_settings | done |

## Стр. 8 — INTERFACE

| Manual | Требование | Реализация | Тест | Статус |
|---|---|---|---|---|
| p.8 | Время вверху слева, рассвет 06:00, сумерки после 19:00 | `WorldRoot._update_hud` (HH:MM, день, день/ночь), `Game.DAWN_HOUR/NIGHT_START_HOUR` | test_time, test_p5_daynight | done |
| p.8 | День/ночь влияет на освещение | `DayNight` (солнце/ambient/фонари по time_minutes), `LocationScene._process` | test_p5_daynight (формулы), playtest_p5 (F12×13 → фонари), скриншоты 10/11 | done |
| p.8 | Компас справа сверху | `Compass.gd` (N/E/S/W по heading игрока) | test_p5_maps (yaw→маркер), скриншот 13 | done |
| p.8 | Formation (ALT+F) | действие зарегистрировано | — | deferred (P6 — формация боя) |
| p.8 | Quests (ALT+Q): «in progress + completed; quests in progress tell exactly what to do» | `QuestWindow.gd` (layer 43): вкладки In Progress/Completed, стадия-подсказка «что делать», objectives «Kill Rat: 3/5» | test_p8_windows, test_p8_quest_start, playtest_p8, скриншоты 40/41 | done (P8) |
| p.8 | Journal (ALT+J): «Vivien records most of her dialogues» | `JournalWindow.gd` (layer 43): записи {timestamp, text, type} из world_flags["journal"], автозапись квестов/диалогов (journal-флаг)/level up/дня, фильтры | test_p8_journal, playtest_p8, скриншот 42 | done (P8) |
| p.8 | World Map (ALT+W): жёлтая руна — текущая локация; новые — из диалогов | `WorldMapWindow.gd`: обе локации, жёлтая руна, tooltip; клик — info (переход только через exit — решение P5) | test_p5_maps, playtest_p5, скриншот 15 | done (unlock через диалог — P8) |
| p.8 | Local Map (ALT+M): кнопка Traders/Persons, заметки ЛКМ | `LocalMapWindow.gd`: 2D-схема, тумблер, заметки в `world_flags.local_map_notes` (едут с сейвом) | test_p5_maps (заметки + сейв), playtest_p5, скриншот 14 | done |
| p.8 | Statistics (ALT+I) | `StatsWindow.gd` (P2) | test_stats_ui, приёмка P2 | done |
| p.8 | Локация-замок: стены, ворота, башни, донжон, знамёна, фонари, деревья, трава | `locations.json` (castle) + `CastleBuilder.gd` | test_p5_locations (>=25 landmarks), скриншоты 02/10/11 | done |
| p.8 | Переход между локациями | `LocationScene.exits` (Area3D+Label3D) → `exit_triggered` → `enter_location` | test_p5_locations (transition), playtest_p5 | done |
| p.8 | NPC на локации | `NPC.gd` + `locations.json` + `DialogueWindow.gd` + `dialogues.json`; **P8: ветвления через DialogueManager (условия/действия) + метки «!»/«?»** | test_p5_npc_animals, test_p8_dialogue_*, playtest_p8, скриншоты 16/43/44 | done |

## Стр. 9 — STATISTICS (калибровка)

| Manual | Требование | Реализация | Тест | Статус |
|---|---|---|---|---|
| p.9 | Ervin lvl 14: HP 183/183, Mana 72/72, Melee 256, Magic 154, Crit 15%×1.50 | `StatsFormula` + `Character.recalc_stats` | test_stats_formula (±1%), fixtures (±10%), скриншот 03 | done |
| p.9 | Food 65% / Water 88% / Walk 68 | `Character.food/water`, units = round(walk*10) | test_stats_formula | done |
| p.9 | Бары пропорциональны значению | ratio-бары (max_value=1.0), **step=0** (фикс квантования), единая ширина (фикс приёмки P4.6) | test_stats_ui, скриншот 03 (переснят) | done |
| p.9 | Defences Pierce/Crush 298, Fire/Poison 77, Ice/Death/Holy «—» | `StatsFormula.calc_defence` по типам | test_stats_formula | done |

## Стр. 10–11 — INVENTORY

| Manual | Требование | Реализация | Тест | Статус |
|---|---|---|---|---|
| p.10 | Предмет падает на землю при переполнении | `Character.add_to_inventory` → false, предмет остаётся GroundItem | test_inventory | done |
| p.10 | Pickup (E), Load кг/лимит Str | `WorldRoot._try_pickup`, limit = 20 + eff_str×1.5 | test_inventory, check_p4 | done |
| p.11 | Окно инвентаря 10×8+, ПКМ-меню действий | `InventoryWindow.gd` (layer 42) | test_esc_hierarchy, приёмка P4 | done |
| p.11 | RMB-меню у предмета | `_open_cell_menu(anchor)` — привязка к ячейке (фикс приёмки P4.6) | check_p5, скриншот 06 (переснят) | done |
| p.11 | Split half для стаков | `Inventory.split_stack`: floor(n/2) откладывается, остаток остаётся (**x3 → 1+2**, задокументировано) | test_inventory | done |

## Стр. 12–13 — ПРОФЕССИИ

| Manual | Требование | Реализация | Тест | Статус |
|---|---|---|---|---|
| p.12 | Статы Str/Dex/Int/Vit/Luck, рост по циклу | `CharacterData.growth_cycle` + `_apply_growth`; **P12: manual mode — свободные очки (`allocate_point`, LevelUpWindow) + перки 1-из-3** | test_stats_formula, test_p12_points, test_p12_perks | done (P12: ручное распределение) |
| p.13 | Ранги Apprentice→Master, xp пороги | `DEFAULT_JOB_THRESHOLDS/RANKS` (упрощение P2; покупка у мастеров — P7) | test_stats_formula | partial (P7) |

## Стр. 4 — SPECIAL EDITION (животные)

| Manual | Требование | Реализация | Тест | Статус |
|---|---|---|---|---|
| p.4 | Животные: крысы, курицы, собаки, мыши, змеи, бабочки | `Animal.gd` (6 типов, плейсхолдеры) + `locations.json` (замок: 3 курицы, собака, 2 мыши; лес: 2 змеи, 3 бабочки); крысы — враги (P6) | test_p5_locations (список SE), test_p5_npc_animals (блуждание), скриншоты 12/17 | done |
| p.4 | Животные — атмосфера (без боя/лута) | interact → подсказка + `animal.interact` в BlackBox, без UI | test_p5_npc_animals, playtest_p5 | done |
| p.4 | Детерминизм блуждания | выбор направления через `Game.rng` (правило P4.6) | test_p5_npc_animals (seed 12345 ×2), check_rand.py | done |

## Бой и далее (план)

| Требование | Реализация | Тест | Статус |
|---|---|---|---|
| Враги (крысы/волки — заглушки на локациях) | EnemyPlaceholder в бою (P6); квест-мир: 5 крыс + Cleric of Mortagorn в лесу (P8) | test_p5_locations, test_p8_microfixes | done (P6/P8) |
| Очередь ходов, 7 защит, формация 2 ряда, сложность | — | — | TODO (P6) |
| Магия/алхимия/торговля, мастера | SpellData/AlchemyManager/TradeManager + окна | test_p7_* (35 кейсов) | done (P7) |
| Квесты, диалоги-ветвления, Journal/Quests UI | `QuestData`/`quests.json` (4 квеста, stages), `QuestManager` (hooks бой/диалог/локация/инвентарь), `DialogueManager`/`dialogues.json` (16 entries, условия/действия), `QuestWindow` (Alt+Q, вкладки), `JournalWindow` (Alt+J, фильтры), метки «!»/«?», компас-стрелка, маркер карты | test_p8_* (36 кейсов), playtest_p8 (6/6), 40-47 скриншоты | done (P8) |
| Интро/полировка/debounce Settings/ввод Split | — | — | TODO (P9) |



## Стр. 8, 11, 12 — КВЕСТЫ / ДИАЛОГИ / ЖУРНАЛ (P8)

| Manual | Требование | Реализация | Тест | Статус |
|---|---|---|---|---|
| p.8 | Quests (ALT+Q) — активные с подсказками + завершённые | `QuestWindow.gd` + `QuestManager.get_active_quests/get_completed_quests` | test_p8_windows, test_p8_quest_complete, playtest_p8 | done |
| p.8 | Journal (ALT+J) — Вивьен записывает диалоги | `JournalWindow.gd` + `QuestManager.journal_add` (world_flags["journal"], флаг journal у диалогов) | test_p8_journal, playtest_p8 | done (запись по флагу — анти-спам решение P8) |
| p.8 | World Map: «new locations appear when you learn about them from dialogues» | действие unlock_location в диалогах + on_complete стадий (forest идемпотентен — открыт с P5) | test_p8_dialogue_actions (unlock), test_p8_quests_data | done (механизм; в P8-данных unlock не меняет мир) |
| p.11 | «Completing side quests; helping ordinary people» | 3 side-квеста (Mira/Mira/Marcus) + main «The Pale Crystal» (Orlof) — брать/прогресс/сдать с наградами | test_p8_all_quests_completable (все 4 end-to-end), playtest_p8 | done |
| p.11 | THE WAR OF GODS: Mortagorn clerics, death crystals — лорная линия | main-квест «The Pale Crystal»: cleric в лесу, shard детерминирован, hand_over Orlof; лор в диалогах (Mortagorn/Bellarion/Xarax) и hermit («the pale ones walked here») | test_p8_quest_hooks_battle (клирик), 45/41 | done (main-линия — задел P9: продолжение цепочки) |
| p.12 | XP за выполнение задач (квестов) | rewards_on_complete.xp → ВСЕМ живым (решение P8; суммируется с XP врагов) | test_p8_quest_complete (xp/gold/job_xp), зеркало check_p8 (195 XP) | done (таблиц XP мануала нет — формула наша) |
| p.8 | Quest markers: цель на компасе/карте, «!» у квестодателя | `Compass.quest_angle` (стрелка), `LocalMapWindow._draw_quest_marker` (кольцо), `NPC.set_quest_marker` («!» offer / «?» turn_in) | test_p8_windows (угол/метки), test_p8_all_quests (offer/turn_in/none), скриншоты 44/46 | done |
| p.13 | Профессии растут от задач | rewards job_xp {fighter, mage} → add_job_xp | test_p8_quest_complete, test_p8_quests_data | done |

## Стр. 3, 8, 11, 12–14 — БОЙ (P6)

| Manual | Требование | Реализация | Тест | Статус |
|---|---|---|---|---|
| p.3 | «turn-based battle system, allows to fully experience the possibilities of your characters» | `BattleScene` (3-е лицо, арена) + `BattleManager` (раундовая очередь) + `TurnQueue` | test_p6_battle (victory/defeat/flee), test_p6_combatant_queue (очередь), playtest_p6 | done |
| p.8 | Formations (ALT+F) — «can also use formation button during the battle» | ряды из `CharacterData.default_row`; смена в бою не реализована | test_p6_ai (front/back таргетинг) | deferred (P9) |
| p.11 | Клирики Мортаргорна: кристаллы смерти, «neither magical nor physical protection was effective» | `enemies.json mortagorn_cleric` (caster, spells [death_bolt], defences death 80); у обычных юнитов death-защиты нет | test_p6_enemy_data (лор-проверки), test_p6_formulas (44 по цели без death-def; 1 по скелету) | done |
| p.12 | «you improve your hero level by killing beasts» | `BattleManager.apply_rewards`: XP полная сумма каждому живому; level_up через `Character.add_hero_xp` | test_p6_battle (xp/gold/loot, Events), playtest_p6 | done |
| p.12–13 | Профессии растут от боевых действий (Fighter — ближние атаки, Mage — касты) | fighter job XP за удар, mage job XP за каст (упрощение: обе профессиям всем живым при победе) | test_p6_battle (job xp > 0) | partial (по действию — P7) |
| p.13 | «rest to restore» — HP/MP не восстанавливаются после боя | синк Character.hp как есть; hp==0 → 1 после победы | test_p6_battle (hp sync, mp сохранён) | done |
| p.14 | COMBAT SYSTEM: формация 2 ряда, типы оружия, защиты | front/back (`default_row`), штраф −50% melee из заднего ряда (bow/staff без штрафа), 7 защит в уроне | test_p6_formulas (back row, типы урона, defend), test_p6_ai (ряды) | partial (точная формула стр. 14 не сверена с мануалом — ручная приёмка) |
| p.6 | Difficulty Easy/Normal/Hard — менять только вне боя | `BattleFormulas.scale_by_difficulty` при спавне (×0.7/1.0/1.3, floor); в бою не меняется | test_p6_enemy_data (14/20/26), test_p6_battle | done |
| p.17–25 | Оружие/броня: типы урона и сопротивления | карта подтип→damage_type (sword/bow/dagger pierce, axe/mace/staff crush) в `BattleFormulas.DAMAGE_TYPE_BY_SUBTYPE` | test_p6_formulas | done (staff → crush — отклонение задокументировано) |


## Стр. 13, 26–34 — МАГИЯ / АЛХИМИЯ / ТОРГОВЛЯ (P7)

| Manual | Требование | Реализация | Тест | Статус |
|---|---|---|---|---|
| p.26–30 MAGIC / MAGIC SPELLS | школы магии, типы (атака/лечение/баффы/проклятия), стоимость маны, требования ранга Mage | `SpellData` + `spells.json` 12 (6 школ incl. arcane, 5 эффектов, 5 целей, ранги Apprentice..Master), `Character.cast_spell/cast_blocker` | test_p7_spells_data, test_p7_spellbook, test_p7_battle_spells, test_p7_statuses | done |
| p.26–30 | магия вне боя (книга заклинаний) | `SpellbookWindow` (layer 43, Cast: heal/buff/resurrection; damage/debuff — battle only) | test_p7_spellbook (mp списан, hp вырос), playtest_p7, 30_spellbook | done |
| p.13 JOB LEVELS | обучение у мастеров за монеты (Neophyte → Wizard/Expert) | `LearnSpellWindow.learn_for_gold` (ранг-гейт + цена), NPC Magister Orlof, `traders.json teaches: all_learnable` | test_p7_learn_spell, playtest_p7, 35_learn_spell | done (ранги — наша лестница, таблицы рангов мануала не сверены построчно) |
| p.31–33 ALCHEMY | рецепты, ингредиенты, станок, шанс успеха, ранги | `recipes.json` 16, `AlchemyManager` (шанс + бонус ранга, провал = половина ингредиентов), `AlchemyWindow`, станок — у Alchemist Mira (alembic — P9) | test_p7_alchemy (детерминизм, обе ветви, weight-гейт), playtest_p7, 31/34 | done |
| p.33–34 TRADE | покупка/продажа, цены, ассортимент, золото торговцев | `traders.json` 3 NPC, `TradeManager` (×1.5/×0.5, золото торговца в world_flags), `TradeWindow` (Buy/Sell), кнопка Trade в диалоге | test_p7_trade (цены, транзакции, персистентность), playtest_p7, 32/33 | done |
| p.13 | job XP за действия (Fighter — удары, Mage — касты) | mage job-xp за каст вне боя (+2) и в бою (+3, P6) | test_p7_spellbook (каст учит) | partial (job XP «по действию» для победы — упрощение P6 сохраняется) |

- P11: abilities/статусы/авто/скорость — «modern additions» сверх мануала (улучшения против критики оригинала); стр. 3/8/14 — реализованы (turn-based/formation/combat).

## P12 additions (стр. 12-13 мануала)

| Мануал | Реализация | Тесты | Статус |
|---|---|---|---|
| p.12 «вы распределяете свободные очки» | `Settings.level_up_mode="manual"` → `free_stat_points` + `allocate_point` + LevelUpWindow; auto mode — прежний цикл (калибровка P2) | test_p12_points (7), playtest_p12 | done |
| p.12-13 выбор развития (совр. трактовка) | perks.json 20, `available_perks`/`choose_perk`, 1-из-3 при level-up, prereq/min_level | test_p12_perks (10), check_p12 | done |
| p.13 ранги и обучение | CareerWindow: ранги/способности/XP-пороги (визуализация; покупка рангов у мастеров — P7+) | test_p12_career (4) | done (наглядность) |
