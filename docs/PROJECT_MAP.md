# PROJECT MAP — Gods LoI SE Remake

Слои CanvasLayer: HUD (мир) = 1, PartyHUD = 2, **Compass = 2**, StatsWindow = 3, EscMenu = 30, **LocalMapWindow = 40, WorldMapWindow = 40, DialogueWindow = 41**, OptionsWindow = 40, **InventoryWindow = 42, EquipmentWindow = 43, PreviewWindow = 44**, SaveLoadWindow = 45, MainMenu = 10.
Модальные окна (Alt+I/Esc/меню/I-Tab) регистрируются в ModalStack (подокна Equipment/Preview пушат их РОДИТЕЛИ); иерархия перехвата — docs/STATUS.md.

| Путь | Назначение | Этап |
|---|---|---|
| `project.godot` | Конфиг: 1280×720 canvas_items, Forward+ (features-тег), autoload-порядок Events→DB→Settings→Game→**ModalStack→LocationManager (P5)→BlackBox**→SaveSystem→Audio, без [input] | P1 (нормализован редактором 4.7.2), +P3 |
| `icon.svg`, `icon.svg.import` | Иконка проекта (шаблонная) | P0 |
| `scenes/Main.tscn` | Единственная сцена: Node Main + Main.gd (uid-версия редактора) | P1 |
| `scripts/Main.gd` | Корень: меню ↔ мир; окна main_menu (Options/Load); **_spawn_world(force)** — единственная точка мира, force=true = пересоздание по загрузке слота | P1, P3-миграция |
| `scripts/autoload/Events.gd` | Шина сигналов: location/time/gold/inventory/quest/battle/dialogue/xp/level_up/active_character_changed/settings/game_loaded | P1, +P2 |
| `scripts/autoload/DB.gd` | Загрузчик `res://data/*.json` → tables; get_table + get_*; **+P4: get_item_data(id) → ItemData с кэшем**; не падает без данных | P1, +P4 |
| `scripts/autoload/Settings.gd` | DEFAULTS (мануал p.6, mouse_sens 0.02 — правка приёмки P1), Input Map кодом (22 действия: 15 Alt/интерфейс + pause/run + F9/F10/F11), user://settings.json, set_value → Events.settings_changed | P1, +P2 |
| `scripts/autoload/Game.gd` | Состояние: золото/время/день/локация; party: Array[Character] из DB; debug_levelup (F9), set_stats_for_test; serialize/deserialize; **P4.6: rng (единственный источник случайности), new_game(seed) + CLI --seed=N, rng_state/seed_applied в сейве** | P1, P2-миграция, +P4.6 |
| `scripts/autoload/ModalStack.gd` | **Менеджер модальных окон**: push/pop/top/is_any_open, modal_changed, автоочистка tree_exited; pop() = queue_free верхнего; иерархия перехвата Esc; **P4.5: фиксы INFERENCE_ON_VARIANT (поймано реальным движком)**; **P4.6: modal.push/pop в BlackBox** | P3, +P4.5 |
| `scripts/autoload/LocationManager.gd` | **P5: переходы между локациями и автосейв**: enter_location(id, is_from_load) — сцена строится в parent, +10 минут только на реальный переход, автосейв на каждый вход КРОМЕ загрузки (мануал p.7); unlock_location/get_unlocked_locations; unlocked_locations — зеркало Game.world_flags (sync_from_flags в new_game/deserialize — защита от затирания флагов); exit_triggered → новый переход (карта мира НЕ телепортирует) | P5 |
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
| `scripts/ui/Compass.gd` | **P5: компас (layer 2, правый верх)** — N/E/S/W по heading=-yaw (draw_string на Control._draw); heading()/marker_offset(angle) — тестируемые чистые функции | P5 |
| `scripts/ui/LocalMapWindow.gd` | **P5: локальная карта (Alt+M, layer 40)** — 2D-схема по landmarks (решение P5 против SubViewport-ортокамеры), треугольник игрока по yaw, тумблер Traders/Persons, заметки ЛКМ → LineEdit-попап → world_flags.local_map_notes[location] | P5 |
| `scripts/ui/WorldMapWindow.gd` | **P5: карта мира (Alt+W, layer 40)** — обе локации по map_position, жёлтая руна-звезда = текущая, открытые/закрытые цвета, tooltip при наведении; клик — info (без телепорта, решение P5) | P5 |
| `scripts/ui/DialogueWindow.gd` | **P5: диалог NPC (layer 41)** — имя + текст из dialogues.json (fallback «Hello, I am …»), Close/Esc через ModalStack | P5 |
| `scripts/ui/StatsWindow.gd` | Окно статистики (Alt+I, layer 3) по скриншоту стр. 9; create-on-demand через ModalStack; **P4: кнопки Equipment/Preview открывают окна поверх** | P2, P3, P4 |
| `scripts/ui/PartyHUD.gd` | Портреты партии + HP/MP бары (клик = смена активного), «N Gold» внизу справа | P2 |
| `scripts/world/WorldRoot.gd` | **Преемник TestBoot (удалён), P5**: игрок+камера+ввод движения, HUD/PartyHUD/**Compass**; ВСЕ окна (EscMenu/Stats/SaveLoad/Options/Inventory + **LocalMap/WorldMap/Dialogue**) — единая точка _unhandled_input (дисциплина Esc-иерархии P3/P4); интеракция E: NPC→диалог, выход→переход, GroundItem→подбор (P4), животное→подсказка; тайм-скейл TIME_SCALE=1.0 сек/мин (пауза в модалках); F12 «+1 час»; F10/F11 → слот 2 + перестройка мира enter_location(current, true); slot_loaded_relayed | P1–P4.5 (как TestBoot), переписан P5 |
| `scripts/world/GroundItem.gd` | **class_name GroundItem**: предмет на земле — бокс цвета типа + Label3D «Имя xN» + Area3D; spawn_at, pickup_radius; группа ground_items | P4 |
| `scripts/world/LocationScene.gd` | **P5: живая локация** — среда (WorldEnvironment+солнце, ambient от DayNight), геометрия строителя, exits (Area3D+Label3D+радиус), NPC/враги-заглушки/животные/ground_items из данных; сигналы exit_triggered/npc_interacted/animal_interacted; запросы nearest_npc/nearest_exit/nearest_animal; владелец ввода — WorldRoot (решение P5) | P5 |
| `scripts/world/DayNight.gd` | **P5: чистые формулы дня/ночи** (t=минуты/1440, day_p 06:00..18:00, солнце -10°..-80°, energy 0.6/1.0/0.15, ambient, фонари с 19:00); is_night_time — по АРГУМЕНТУ (не Game.is_night — чистота для тестов); apply(sun, env, lamps, minutes) | P5 |
| `scripts/world/NPC.gd` | **P5: статичный NPC** — капсула + Label3D, npc_id/display_name/dialogue_id, interact_radius 2.5; группа npcs | P5 |
| `scripts/world/Animal.gd` | **P5: животное SE (p.4)** — 6 типов (курица/собака/мышь/крыса/змея/бабочка), блуждание вокруг home ЧЕРЕЗ Game.rng (детерминизм), бабочка — круговой полёт; группа animals | P5 |
| `scripts/world/builders/CastleBuilder.gd` | **P5: строитель замка** — floor/wall(коллизия)/gate/tower/keep/roof/banner/lamp(+OmniLight3D, группа lamps)/tree/grass_border из landmarks; возвращает список фонарей для DayNight | P5 |
| `scripts/world/builders/ForestBuilder.gd` | **P5: строитель леса** — floor/path/stream/tree/rock; коллизия только у пола (плейсхолдеры проходимы — решение P5) | P5 |
| `scripts/core/LocationData.gd` | **P5: class_name LocationData (Resource)** — поля локации (spawn, exits, npcs, enemies, animals, landmarks, ground_items, map_position 0..1, ambient_color, time_locked, builder); from_dict/to_dict, парсинг [x,y,z] | P5 |
| `scripts/util/Assets.gd` | class_name Assets: exists/load_tex/color_material/make_label/placeholder_mesh | P1 |
| `data/.gitkeep` | Папка JSON-данных для DB | P1 |
| `data/characters.json` | 4 героя (vivien/ervin/lyra/kael) — шаблоны CharacterData; Ervin откалиброван под стр. 9 мануала; **P4: стартовые наборы (starting_equipment 6 слотов у Ervin, starting_inventory всем)** | P2, +P4 |
| `data/items.json` | **47 предметов (P4)**: 13 оружий, 2 щита, 10 брони, 2 артефакта, 5 зелий, 8 ингредиентов, 4 еда/вода, 3 misc; калибровка веса под Load 39.9 kg (см. BALANCE.md) | P4 |
| `data/locations.json` | **P5: 2 локации** — castle (замок по стр. 8: стены/ворота/башни/донжон/знамёна/6 фонарей/деревья/трава; 2 NPC; крысы-враги; курицы/собака/мыши; ground_items P4-набора) и forest (14 деревьев, тропа, ручей, камни; отшельник; 4 волка; змеи/бабочки); spawn/exits/map_position/ambient_color | P5 |
| `data/dialogues.json` | **P5: приветствия NPC** — greeting_guard/greeting_trader/greeting_hermit; ветвления — P8 | P5 |
| `scripts/battle/BattleFormulas.gd` | **P6: чистые формулы боя** — hit/damage/crit/magic/heal/flee/defend/back-row/difficulty (все rng аргументом; карты типов урона; зеркала в check_p6/test_p6_formulas) | P6 |
| `scripts/battle/BattleCombatant.gd` | **P6: участник боя** — обёртка Character/EnemyData; current_hp/mp, статусы (defend/poisoned/burning), тики раунда; синк в Character только на конце боя | P6 |
| `scripts/battle/TurnQueue.gd` | **P6: очерёдность** — раундовая модель, инициатива DESC, тай-брейк source_id, remove_dead/remaining | P6 |
| `scripts/battle/BattleManager.gd` | **P6: логика боя** — Node в BattleScene (НЕ autoload); attack/skill/item/defend/flee; difficulty при спавне; награды (XP/job/gold/loot, lost_loot); сигналы round/turn/action/battle_ended | P6 |
| `scripts/battle/EnemyAI.gd` | **P6: ИИ по ролям** — melee/archer/caster/boss; без случайности; тай-брейки; ПОЛНАЯ партия для индексов | P6 |
| `scripts/battle/BalanceSimulator.gd` | **P6: N симуляций** — serialize-снапшот, rng per-run, MAX_TURNS, format_table | P6 |
| `scripts/battle/BattleScene.gd` | **P6: 3D-сцена боя** — арена/камера (0,7.5,9 −35°)/модели/попапы урона/выпад/battle_cam_anim; поток хода (await-цепочка, _busy); НЕ ModalStack; Esc = меню боя | P6 |
| `scripts/ui/BattleUI.gd` | **P6: UI боя (layer 50)** — очередь ходов, лог 8 строк, Attack/Skill/Item/Defend/Flee, попапы цели/заклинаний/предметов, Victory/Defeat экраны; пиксельные позиции (фикс anchors) | P6 |
| `scripts/world/EnemyPlaceholder.gd` | **P6: враг на карте** — модель по EnemyData (цвет/размер), Label3D «— E: battle», группа enemies | P6 |
| `data/enemies.json` | **P6: 7 врагов** (rat/wolf/bandit/skeleton/mortagorn_cleric/boar/bear) — роли, статы, 7 защит, loot_table, spells; клирик — death 80 + death_bolt (лор p.11) | P6 |
| `data/spells.json` | **P6: 4 заклинания** — death_bolt/fire_bolt (+burning 30%)/ice_shard/heal (school/mana/power/target) | P6 |
| `scripts/core/SpellData.gd` | **P7: class_name SpellData (RefCounted)** — типизированная обёртка spells.json (школа/эффект/цель/range/ранг/уровень/learn_price/extra); rank_sufficient (лестница Apprentice..Master, unknown→Apprentice), from_id, effect_text | P7 |
| `data/spells.json` | **P7: 12 заклинаний** (4 P6 + magic_missile/poison_cloud/curse/bless/shield/chain_lightning/greater_heal/resurrection); школа arcane; learnable+learn_price 60..300; статусы burning/poison | P6, +P7 |
| `scripts/core/Character.gd` (P7-часть) | **spells_known** (сериализация+миграция), cast_blocker/cast_spell (heal/buff/resurrection вне боя), learn_spell, mage_rank, power_of_spell; баффы until_battle_end в statuses | P2, +P7 |
| `scripts/ui/SpellbookWindow.gd` | **P7: книга заклинаний (layer 43)** — известные (Cast/Info) + серые learnable; кнопка из StatsWindow | P7 |
| `scripts/ui/LearnSpellWindow.gd` | **P7: изучение у мага (layer 43)** — learn_for_gold (статическая транзакция с атомарностью), blocker-причины, disabled+tooltip | P7 |
| `scripts/core/AlchemyManager.gd` | **P7: алхимия (статическая)** — known_recipes по рангу, can_craft (вес/ранг), craft (успех/провал-половина, бонус ранга +0.10/+0.20 cap 0.95, Game.rng) | P7 |
| `data/recipes.json` | **P7: 16 рецептов** — все 8 ингредиентов покрыты; 11 новых предметов в items.json (58 итого) | P7 |
| `scripts/ui/AlchemyWindow.gd` | **P7: крафт-окно (layer 43)** — подсветка «есть/нужно», шанс %, Craft disabled, строка Success!/Failed | P7 |
| `scripts/core/TradeManager.gd` | **P7: торговля (статическая)** — цены ×1.5/×0.5 (+override базы), золото торговца в world_flags (сейв), анти-арбитраж, buy/sell атомарны | P7 |
| `data/traders.json` | **P7: 3 торговца** — Elena (500g, 18 позиций), Mira (300g, зелья/ингредиенты), Orlof (учит all_learnable) | P7 |
| `scripts/ui/TradeWindow.gd` | **P7: торговля (layer 43)** — Buy/Sell тумблеры, ассорт./сумка, «Your gold | Trader gold» | P7 |
| `scripts/world/Chest.gd` | **P7: class_name Chest** — сундук (лут одним открытием, weight-гейт, world_flags.chests_opened переживает сейв) | P7 |
| `scripts/ui/DialogueWindow.gd` (P7-часть) | кнопки **Trade/Alchemy/Learn** по trader_id NPC; подокна поверх диалога | P5, +P7 |
| `scripts/ui/StatsWindow.gd` (P7-часть) | кнопки Spellbook/Alchemy; **BLOCK 0.1: бары фиксированные 200px** (BAR_WIDTH + SHRINK_BEGIN) | P2, +P5/P7 |
| `scripts/ui/PartyHUD.gd` (P7-часть) | **BLOCK 0.3: строка «локация | время, день | золото»** (переехала из HUD) | P2, +P7 |
| `scripts/world/WorldRoot.gd` (P7-часть) | **BLOCK 0.3: HUD 2 строки**; **0.5: spawn_yaw/pitch**; интеракция: +сундук; диалогу передаётся trader_id | P1–P6, +P7 |
| `data/locations.json` (P7-часть) | +NPC orlof/mira (+trader_id у троих), chests (castle_storage: P4-набор), ground_items: [], spawn_yaw/pitch | P5, +P7 |
| `data/items.json` | **58 предметов** (47 P4 + 11 P7: greater_heal_potion, mana_potion, strength_potion, poison_coating, trail_ration, herb_salve, ice_resist_potion, elixir_of_luck, warrior_brew, holy_water, alembic) | P4, +P7 |
| `scripts/battle/BattleManager.gd` (P7-часть) | **_apply_spell_effect**: heal/buff(all_allies)/debuff/utility(resurrect)/damage(single|all_enemies); until_battle_end снимается после боя | P6, +P7 |
| `scripts/battle/BattleCombatant.gd` (P7-часть) | статусы с extra: stat_bonus/defence_bonus/defence_penalty в геттерах; from_character переносит баффы книги | P6, +P7 |
| `tests/test_p7_*.gd` (8 модулей) | **P7: +35 кейсов** — данные/книга/алхимия/торговля/статусы/бой-заклинания/изучение/микрофиксы | P7 |
| `tests/playtest_p7.gd` | **P7: playtest `--scenario=p7`** — торговля→обучение→крафт→книга→бой fire_bolt→save/load (7/7) | P7 |
| `scripts/check_p7.py` (в scripts/ песочницы) | **P7: self-check 109** — данные, файлы, гейты, зеркала цен/шансов/рангов, раннеры | P7 |
| `scripts/core/QuestData.gd` | **P8: class_name QuestData (Resource)** — stages-цепочка, objectives (kill/collect/talk/reach/kill_and_collect), rewards, start_conditions, from_id/to_dict | P8 |
| `data/quests.json` | **P8: 4 квеста** (3 side + main «The Pale Crystal») — 9 стадий, награды 195 XP/175 gold, quest_giver, quest_before | P8 |
| `scripts/autoload/QuestManager.gd` | **P8: autoload** — quests_state, start/progress/advance/complete, collect-пересчёт по живому инвентарю, kill_and_collect детерминирован, journal (world_flags["journal"]), метки offer/turn_in, compass_target_position, serialize/deserialize | P8 |
| `scripts/autoload/DialogueManager.gd` | **P8: autoload** — выбор entry по entry_conditions (talk ДО выбора), узлы с actions при входе, условия (quest/flag/item/level/rank), 10 действий, фильтр опций | P8 |
| `data/dialogues.json` | **P8: 16 entries** (5 greeting_* + 11 квестовых/лорных) — ветвления, hand_over (take_item), journal-флаги | P8 |
| `scripts/ui/QuestWindow.gd` | **P8: квесты (layer 43, Alt+Q)** — вкладки In Progress/Completed, стадии-подсказки, objectives «Kill Rat: 3/5» | P8 |
| `scripts/ui/JournalWindow.gd` | **P8: журнал (layer 43, Alt+J)** — world_flags["journal"], фильтры All/Dialogue/Quest/Event, цвета типов | P8 |
| `scripts/ui/DialogueWindow.gd` (P8-часть) | **режим use_manager**: текст узла + кнопки опций (фильтр условий), choose_option, legacy-режим сохранён | P5, +P7/P8 |
| `scripts/world/NPC.gd` (P8-часть) | **метка квеста «!»/«?»** (Label3D на 2.7, set_quest_marker) | P5, +P8 |
| `scripts/ui/Compass.gd` (P8-часть) | **жёлтая стрелка к цели квеста** (quest_angle от WorldRoot._process) | P5, +P8 |
| `scripts/ui/LocalMapWindow.gd` (P8-часть) | **маркер цели квеста** (жёлтое кольцо + «quest») | P5, +P8 |
| `scripts/ui/StatsWindow.gd` (P8-часть) | **кнопка Journal — JournalWindow** (заглушка снята); **BLOCK 0.4: подсказка в Spellbook** | P2, +P4/P7/P8 |
| `scripts/world/Chest.gd` (P8-часть) | **BLOCK 0.1: NameLabel Y+0.6 / InfoLabel Y+1.05**, пересборка чистит старые узлы | P7, +P8 |
| `scripts/world/WorldRoot.gd` (P8-часть) | Alt+Q/Alt+J; диалог через DialogueManager (use_manager); **тост «Quest completed»**; компас-стрелка | P1-P7, +P8 |
| `scripts/autoload/Game.gd` (P8-часть) | serialize["quests"] + QuestManager.reset на new_game; deserialize ПОСЛЕ party; журнал смены дня; миграция старых сейвов (1 warning) | P1-P7, +P8 |
| `scripts/battle/BattleManager.gd` (P8-часть) | **apply_rewards → QuestManager.on_enemy_killed** (kill/kill_and_collect) | P6, +P8 |
| `scripts/autoload/LocationManager.gd` (P8-часть) | enter_location → on_location_entered (reach) | P5, +P8 |
| `scripts/autoload/Events.gd` (P8-часть) | +signal **quest_completed(quest_id, display_name)**, +signal **journal_updated()** | P1, +P8 |
| `data/locations.json` (P8-часть) | Mira (-16,0,18) — 16.1 юнита от Elena (BLOCK 0.2); **5 крыс**; лес: **+Cleric of Mortagorn** (-4,0,-24) | P5, +P7/P8 |
| `tests/test_p8_*.gd` (14 модулей) | **P8: +36 кейсов** — данные/старт/прогресс/завершение/условия/действия/журнал/сейв/хуки/все-квесты/окна/микрофиксы | P8 |
| `tests/playtest_p8.gd` | **P8: playtest `--scenario=p8`** — ветвления→квесты end-to-end→метки→Alt+Q/J→save/load (6/6) | P8 |
| `scripts/check_p8.py` (в scripts/ песочницы) | **P8: self-check 89** — данные, ядро, hooks, окна, метки, зеркала наград, раннеры | P8 |
| `tests/test_p6_*.gd` (5 модулей) | **P6: +35 кейсов** — данные/обёртка+очередь/формулы (зеркальные броски)/ИИ/бой end-to-end + BalanceSimulator | P6 |
| `tests/playtest_p6.gd` | **P6: playtest `--scenario=p6`** — E→бой→victory→возврат, Esc-меню боя, defeat→autosave (4/4) | P6 |
| `scripts/check_p6.py` | **P6: self-check 67** — данные, файлы, гейты, зеркала формул, контракт ИИ, раннеры, детерминизм | P6 |
| `docs/STATUS.md` | Статус этапа: сделано/не сделано, иерархия Esc, решения, техдолг, UNVERIFIED_API, план | P1–P4 |
| `docs/PROJECT_MAP.md` | Карта файлов проекта | P1–P4 |
| `docs/ACCEPTANCE.md` | Чеклист ручной приёмки (P1 + P2 + P3 + P4) | P1–P4 |
| `docs/CHANGELOG.md` | История этапов (строка на этап) | P1–P4 |
| `docs/BALANCE.md` | **Таблица калибровки формул** (Ervin lvl 14) + **вес/лимит Str, расчёт 39.9 kg (P4)**; основа боя P6 и баланса P9 | P3, +P4 |
| `docs/TESTING.md` | **P4.5: как запустить тесты на реальном Godot, архитектура TestRunner/Assert, ограничения headless; P4.6: Determinism (правило randf-запрета, CLI --seed), Screenshots (Xvfb+GL), BlackBox (чтение при баге), Fixtures** | P4.5, +P4.6 |
| `docs/ANTI_PATTERNS.md` | **P4.6: 10 классических багов RPG «плохо/хорошо» из практики P1–P4.6** — чек-лист приёмки P5+ | P4.6 |
| `docs/TRACEABILITY.md` | **P5: матрица мануал→реализация→тест** по страницам (controls/save/interface/статы/инвентарь/профессии/животные); статус done/partial/deferred/TODO | P5 |
| `tests/TestRunner.gd` + `tests/TestRunner.tscn` | **P4.5: раннер тестов на реальном движке** — запуск `godot --headless res://tests/TestRunner.tscn` (сцена — решение этапа: в `--script`-режиме нет автозагрузок); скан-компиляция всех .gd с `can_instantiate()`, изоляция Game.new_game(), SUMMARY + exit code | P4.5 |
| `tests/Assert.gd` | **P4.5: статические ассерты** (begin_case/end_case, провал не прерывает — push_error + счётчик) | P4.5 |
| `tests/test_*.gd` (17 модулей) | **P4.5: 39 + P4.6: 17 + P5: 22 = 78** — +determinism (seed/CLI/save-load rng), +blackbox (7), +fixtures (6) | P4.5, +P4.6 |
| `tests/fixtures/*.json` | **P4.6: golden saves** (5 шт., формат save_slot): start / ervin_14 / mid_inventory / p4_complete / old_p1_save; перегенерация `FixtureTool.generate_all()` детерминирована (seed 12345) | P4.6 |
| `tests/ScreenshotRunner.gd` + `.tscn` | **P4.6: визуальные скриншоты этапа** — 8 сценариев + SubViewport; реальный рендер Xvfb+gl_compatibility (llvmpipe), headless → null-кадры; PNG в user://screenshots/ (не в git) | P4.6 |
| `tests/PlaytestRunner.gd` + `.tscn` | **P5: playtest-сценарии** — `godot --headless res://tests/PlaytestRunner.tscn -- --scenario=p5`: полный флоу на РЕАЛЬНОМ WorldRoot с вводом через Input.parse_input_event (8 кейсов: new_game→autosave→NPC/диалог→переход→Alt+M→Alt+W→F12×13→животное→save/load) | P5 |
| `tests/test_p5_*.gd`, `tests/test_stats_ui.gd` | **P5: 22 новых кейса** — локации/автосейв/переходы (7), день/ночь+time_locked (2), компас/заметки/карта мира (3), NPC/диалог/животные/детерминизм (6), BLOCK 0 бары (5); FixtureTool-флаг `-- --regen-fixtures` в TestRunner | P5 |
| `vendor/` (вне репо) | **P4.5: Godot 4.7.2-stable binary** — живёт в песочнице ВНЕ проекта (не res://, не git, не архив); в .gitignore добавлен `vendor/` на случай релокации | P4.5 |
| `.gitignore` | `.godot/`, `/android/`, `dist/`, **`vendor/` (P4.5)** | P1, +P4.5 |
| `.gitattributes`, `.editorconfig` | Шаблонные настройки репозитория/редактора | P0 |
| `scripts/util/Loc.gd` | **P10: локализация** t/d/dd/do_/target_name/npc_instrumental | P10 |
| `locale/strings_ru.json` + `locale/data_ru.json` | **P10: словари** (352 UI + 326 данных) | P10 |
| `docs/LOCALIZATION.md` | **P10: как устроена локализация** | P10 |
| `data/abilities.json` | **P11: 10 профессиональных способностей** (job/rank/cooldown/effect) | P11 |
| `scripts/ui/CampWindow.gd`, `HelpWindow.gd`, `IntroOverlay.gd`, `GodsSign.gd`, `FormationWindow.gd` | **P9: лагерь/справка/интро/знак/формация-в-мире** | P9 |
| `tests/test_p9_*.gd` (3), `tests/playtest_p9.gd`, `tests/BalanceRunner.*` | **P9: тесты баланса/лагеря/формации/полировки** | P9 |
| `tests/test_p11_*.gd` (3), `tests/playtest_p11.gd` | **P11: abilities+statuses / ai+dodge / speed+auto+ux** | P11 |
| `scripts/check_p10.py`, `scripts/check_p11.py` (вне репо) | **P10/P11: регрессия-чекеры** | P10/P11 |
| `scripts/*.gd.uid` | uid-файлы скриптов (созданы редактором 4.7.2, коммитятся) | P1 (приёмка) |

| `data/perks.json` | **P12: 20 перков** (category/min_level/prerequisites/effect) | P12 |
| `scripts/ui/LevelUpWindow.gd` | **P12: окно level-up** (layer 43): 5×[+], «Авто», «Готово», Esc-гейт, 3 карточки перков, живой refresh | P12 |
| `scripts/ui/CareerWindow.gd` | **P12: карьерное дерево** (layer 43, из StatsWindow «Профессии») | P12 |
| `scripts/core/Character.gd` | +P12: perks, allocate_point/auto_allocate_all, perk_sum/perk_sum_for_ability, xp_bonus; level_up_hero ветка manual/auto | P12 |
| `scripts/battle/BattleManager.gd` | +P12: ability_bonus в _perform_ability, ley_line в _end_round, ranged-перк в _ability_damage | P12 |
| `scripts/battle/BattleFormulas.gd` | +P12: precise_shot (bow), dodge_master (опц. параметр hit_chance_tactical) | P12 |
| `scripts/core/TradeManager.gd`, `AlchemyManager.gd` | +P12: trade_bonus (character — опц. параметр), craft_bonus | P12 |
| `tests/test_p12_*.gd` (3), `tests/playtest_p12.gd` | **P12: points/perks/career + флоу-прогон** | P12 |
| `checks/check_p1..p12.py`, `check_rand.py`, `gen_locale.py` | **P12 BLOCK 0: зеркала и генератор-валидатор В РЕПО (канон)** | P12 |
| `scripts/ui/InventoryWindow.gd` | **P13: smart inventory** — тулбар (sort/filter/поиск/сброс), панель «Сравнение» (+«Надеть»), weight bar, double-click, слепок стека RMB-меню, GRID_ROWS 6 | P13 |
| `scripts/ui/WorldMapWindow.gd` | +P13: fast travel — клик по посещённой → «Путешествовать в X? [Да/Нет]», «Вы здесь»/«Не исследовано» | P13 |
| `scripts/ui/ControlsWindow.gd` | **P13: перебинд клавиш** (layer 43, 16 действий, ловля клавиши, Esc = отмена, сброс) — мануал p.6 | P13 |
| `scripts/ui/OptionsWindow.gd` | +P13: «Автоматически есть и пить» + порог, «Interface scale», «Управление...» → ControlsWindow | P13 |
| `scripts/ui/LevelUpWindow.gd` | +P13 BLOCK 0: карточки перков Button+VBox autowrap (220px, card_min_height через Font.get_multiline_string_size) | P13 |
| `scripts/autoload/Settings.gd` | +P13: inventory_sort/inventory_filter, auto_consume_food/threshold, keybinds (REBINDABLE_ACTIONS/DEFAULT_KEYBINDS/set_keybind/reset_keybinds — ALT за действием), ui_scale (UI_SCALE_VALUES/_apply_ui_scale → content_scale_factor); Input Map из оверрайдов | P13 |
| `scripts/autoload/Game.gd` | +P13: world_flags["visited_locations"] (+миграция), in_battle (не сериализуется), advance_time(+drain_supplies) — дренаж 1%/1.5% в час + хук авто-подкрепления | P13 |
| `scripts/autoload/LocationManager.gd` | +P13: add_visited/is_visited, can_fast_travel/fast_travel (4 ч, автосейв, ignore_modal), enter_location(+travel_minutes) | P13 |
| `scripts/core/ItemData.gd`, `Character.gd` | +P13: compare_with (diff словарь), get_equipped_in_slot, try_auto_consume (приоритеты bread/meat/ration, small/full фляга) | P13 |
| `tests/test_p13_*.gd` (6), `tests/playtest_p13.gd` | **P13: block0/inventory/fast_travel/auto_consume/keybinds/ui_scale + флоу-прогон** | P13 |
| `checks/check_p13.py` | **P13: структурное зеркало (142 проверки)** | P13 |
| `docs/QOL.md` | **P13: QoL 2.0** (smart inventory/fast travel/auto-consume/rebind/ui scale, решения) | P13 |
| `docs/PROGRESSION.md` | **P12: прокачка 2.0** (очки/перки/карьера, решения) | P12 |
