## Что сделано (P13)

- **BLOCK 0 (микрофикс P12)**: карточки перков без обрезки — Button+VBox (имя 14 + описание 12 autowrap), ширина 150→220, высота ряда = максимум `LevelUpWindow.card_min_height(desc)` (детерминированный замер `Font.get_multiline_string_size`, headless-safe); приёмо-тест: все 20 перков × EN/RU ≤ 3 строк (test_p13_block0). CareerWindow: решение per-job_defs зафиксировано (у всех героев ≥ 2 профессий, 1-колоночных не бывает) + скриншот 73_career_kael. PROGRESSION.md: «Авто» = auto_allocate_all + закрытие, перк НЕ выбирается.
- **BLOCK 1 smart inventory**: тулбар (Sort 7 режимов / Filter 7 категорий / живой поиск с крестиком / «Сброс»); sort+filter в Settings (поиск эфемерный); панель «Сравнение» (Экипировано/Выбранное/Разница с bbcode зелёный/красный, вес инвертирован) + кнопка «Надеть»; `ItemData.compare_with`; `Character.get_equipped_in_slot`; weight bar (4 порога цвета); double-click quick action (Use/Equip); RMB-меню берёт слепок стека (`_menu_stack`); GRID_ROWS 8→6.
- **BLOCK 2 fast travel**: `world_flags["visited_locations"]` (new_game=[castle], миграция старых сейвов); `Game.in_battle` (не сериализуется); `LocationManager.can_fast_travel` (7 reason-веток, already_here важнее modal_open, ignore_modal=self) / `fast_travel` (ровно 4 часа через `enter_location(travel_minutes)`, автосейв); WorldMap: клик по посещённой → «Путешествовать в X? 4 часа в пути [Да/Нет]», «Вы здесь»/«Не исследовано».
- **BLOCK 3 auto-consume**: пассивный дренаж 1%/1.5% в час (`advance_time(+drain_supplies)`, мануал p.35; лагерь P9 не дублирует — `advance_time(..., false)`; time_locked не морит); `Character.try_auto_consume(threshold)` — все живые, «до порога», приоритет bread→dried_meat→trail_ration / waterskin_small→full, BlackBox (журнал не спамим); Options: чекбокс + слайдер порога (editable, не disabled — ловля 4.7.2).
- **BLOCK 4 key rebinding**: Settings REBINDABLE_ACTIONS(16)/DEFAULT_KEYBINDS/`set_keybind`/`reset_keybinds`, `_register_input_map` из оверрайдов (ALT сохраняется за действием, ЛКМ-interact hardcoded, debug_* скрыты), применяется СРАЗУ и переживает settings.json; ControlsWindow (layer 43: 16 строк, ловля клавиши, Esc = отмена режима, «Сбросить по умолчанию», BlackBox keybind.change); Options «Управление...» вместо print-заглушки P3 (мануал p.6 закрыт).
- **BLOCK 5 ui scale**: Settings.ui_scale (0.75/1.0/1.25/1.5, невалидное → отказ к 1.0), `Window.content_scale_factor` в apply_all (headless читается); Options → Video «Масштаб интерфейса» 75–150%.
- **Тесты**: TestRunner **259/259 (+24: block0 3, inventory 5, fast_travel 4, auto_consume 5, keybinds 4, ui_scale 3)**, CLI seed 777 → 0.154416725039; playtests p5-p9 8/4/7/6/4 + p11 3/3 + p12 5/5 + **p13 6/6**; check_p13 **142/142**; зеркала p1-p12 зелёные (p3/p5 актуализированы: внешние ключи P13, ControlsWindow вместо заглушки, travel_minutes); check_rand 0, gen_locale 0. Фикстуры перегенерированы (visited_locations в world_flags).
- **Скриншоты**: 61 PNG (+8: 73_career_kael, 80_inventory_sort_filter, 81_inventory_compare, 82_inventory_search, 83_fast_travel_confirm, 84_controls_window, 85_ui_scale_125, 86_auto_consume; пересняты 04/15/70/71).
- **Docs**: QOL.md (новый) + STATUS/PROJECT_MAP/ACCEPTANCE/CHANGELOG/TRACEABILITY/ANTI_PATTERNS/TESTING.
- **Экспорт**: Linux/Windows пересобраны (P13 внутри), dist/README.txt обновлён, smoke exported build 0 ошибок.

## Решения P13 (зафиксировать)

1. Сортировка инвентаря — по display_name ТЕКУЩЕЙ локали (ru → «Ж, К, М, Х»; en → «B, I, M, R»); Weight/Value — по СУММАРНОМУ весу/цене стека.
2. Фильтр «Броня» = shield/armor/helmet/boots/gloves; «Прочее» = misc+artifact; «Еда и вода» = food+water.
3. Поиск эфемерный (не сохраняется), sort/filter — в Settings (settings.json).
4. Панель «Сравнение» под сеткой (промпт допускал справа/tooltip/окно — выбрано под сеткой: не перекрывает сетку и влезает в 720p); вес в разнице инвертирован (тяжелее = красный).
5. Артефакт сравнивается с надетым в preferred-слоте (artifact1 → artifact1).
6. Double-click: potion/food/water → Use; экипируемое → Equip (условия RMB-меню); ingredient/misc → ничего.
7. Fast travel — ТОЛЬКО в посещённые (not visited = info, как P5 для закрытых); unlocked, но не посещённой быть не может (вход = посещение).
8. Цена fast travel — ТОЛЬКО время (4 часа, 240 мин); припасы списываются пассивным дренажем, отдельной платы нет.
9. Fast travel в бою/при другом модале запрещён (reason in_battle/modal_open); семантика цели (already_here/not_visited) важнее состояния окна — карта показывает «Вы здесь» независимо от модалов.
10. Пассивный дренаж 1%/час еда, 1.5%/час вода (полная шкала ~4 дня/~2.8 дня); time_locked-локации не морят (время не идёт); лагерь не дублирует (drain_supplies=false).
11. Auto-consume для ВСЕХ живых героев партии (не только активного); «едем до порога» (guard 3/шкалу); журнал не пишется (спам) — только BlackBox.
12. Приоритет auto-consume: bread → dried_meat → trail_ration; waterskin_small → waterskin_full («сначала маленькое»).
13. Keybinds: ALT фиксирован за действием (stats/formation/quests/journal/world_map/local_map/camp — всегда ALT+клавиша, мануал p.8); перебинд назначает ОДНУ клавишу вместо всех; ЛКМ-interact и debug_* не ребиндятся.
14. Отображение клавиш — physical_keycode (не зависит от раскладки).
15. Keybinds/threshold/ui_scale живут в settings.json (НЕ в сейве игры) — сейв/лоад их не трогает (проверено playtest).
16. UI scale — Window.content_scale_factor (stretch canvas_items масштабирует CanvasLayer-окна тоже); невалидное значение → отказ (сброс 1.0), не clamp.
17. HSlider в 4.7.2: свойство `editable`, НЕ `disabled` (рантайм-ошибка «Invalid assignment» поймана плейтестом).
18. Корутины-кейсы тестов — обязательный await (без await begin/end_case перемешиваются — поймано дважды).
19. CareerWindow: per-job_defs сохранены (не «3 колонки всегда») — у всех героев ≥ 2 профессий, пустых колонок не бывает.

## UNVERIFIED_API (P13)

- content_scale_factor на EXPORTED build (gl_compatibility на Xvfb проверен в ScreenshotRunner — 85_ui_scale_125 снят; поведение реального окна пользователя — ручная приёмка Р13).
- OS.get_keycode_string на не-латинских раскладках OS (physical — по документации не зависит; проверено только в en-среде) — Р13.
- ControlsWindow ловля клавиши при фокусе в LineEdit/поиске инвентаря (Esc-иерархия) — тест синтетический, живой ввод — Р13.
- Автосейв после fast_travel в exported build (autoplay пути) — Р13.

## Техдолг (P13)

- Sort «Имя (А→Я)» — naturalnocasecmp_to (лексикографическая), полноценная коллация RU (ё/Й) не делалась — при пополнении предметов проверить порядок.
- ControlsWindow не показывает второй бинд multi-key действий при назначении (замена всех клавиш одной — сознательное решение; второй бинд только через reset).
- Поиск инвентаря не ищет по описанию/тегам (только display_name) — кандидат в P14+.
- Перк-лист героя в StatsWindow (техдолг P12) — не реализован (P14+).

## Что сделано (P12)

- **BLOCK 0 (housekeeping)**: зеркала и генератор переехали В РЕПО (`checks/check_p1..p11.py`, `check_rand.py`, `gen_locale.py` — канон; пути портабельны от `__file__`). `gen_locale.py` — теперь и валидатор: статический скан литеральных `Loc.t(...)`/`Loc.d(...)` по `scripts/**`, проверка drift JSON vs генератор, режимы `--check`/`--fill-missing`. Скан поймал 2 хвоста P10 (`"Equipment — %s"`, `"%s %d/%d"`) — переводы добавлены. Фиксы тест-инфраструктуры: test_blackbox не ждал cleanup мира; test_p8_windows subtest1 никогда не освобождал мир (зомби-WorldRoot слушал `Events.level_up` и в manual mode открывал окна «за кадром»).
- **BLOCK 1 очки**: Settings.level_up_mode (auto default / manual) + Options-контрол; `Character.allocate_point`/`auto_allocate_all`/`_apply_growth_cycle` (unspent = `free_stat_points`, поле P2); LevelUpWindow (layer 43: 5×[+], «Авто», «Готово», Esc-гейт, живой refresh по stat_allocated/level_up); WorldRoot: окно только manual и вне боя, в бою — очередь `_pending_levelups` до battle_finished.
- **BLOCK 2 перки**: data/perks.json (20: 6 combat / 5 magic / 5 ranged / 4 utility, min_level ≥ 2, prereq); `Character.perks` + `available_perks`/`choose_perk`/`perk_sum`/`perk_sum_for_ability`/`_perk_defence_bonus`; recalc_stats применяет hp/mp/melee/magic/crit/speed/defences (аддитивное стакирование); scholar → xp_bonus в add_hero_xp; BattleManager: ability_bonus (power_strike ×1.5×1.1=×1.65, aimed_shot ×1.3×1.2=×1.56) + ley_line (+5 MP/раунд) + ranged-scaling; BattleFormulas: precise_shot (bow) + dodge_master (опциональный параметр hit_chance_tactical, −0.25); AlchemyManager: alchemist; TradeManager: trader (buy ×0.9/sell ×1.1, character — опциональный параметр, старые вызовы без перка); LevelUpWindow: 3 карточки (Game.rng, clip_text+tooltip, выбор окончателен, золото-подсветка).
- **BLOCK 3 карьера**: CareerWindow (layer 43, из StatsWindow «Профессии»): колонка на профессию из job_defs, 4 ранга (текущий золотом), способности по рангам из abilities.json (открытые золотом/будущие серым), XP-бар по rank_thresholds.
- **Тесты**: TestRunner **235/235 (+21: points 7, perks 10, career 4)**, CLI 236/236, playtests p5-p9 8/4/7/6/4 + p11 3/3 + **p12 5/5**, check_p12 **74/74**, check_p1-p8+p10+p11 зелёные, check_rand 0, gen_locale 0 пропусков, smoke 0. Фикстуры перегенерированы (поле perks в сейве).
- **Скриншоты**: 53 PNG (+3 P12: 70_levelup_window / 71_choose_perk / 72_career_tree, RU). **Найден и закрыт латентный дефект P11-раннера**: экраны конца боя не закрывались → следующие battle-кадры снимались по устаревшей сцене (REJECTED-диагностика); `_end_battle`/shot 51 теперь закрывают end screen, кадры 60-66 пересняты на свежих боях.
- **Docs**: PROGRESSION.md (новый) + BALANCE/STATUS/PROJECT_MAP/ACCEPTANCE/CHANGELOG/TRACEABILITY/ANTI_PATTERNS.
- **Экспорт**: Linux/Windows пересобраны (P12 внутри), dist/README.txt обновлён.

## Решения P12 (зафиксировать)

1. `unspent_points` из промпта = существующее поле `free_stat_points` (сериализовалось с P2; переименование сломало бы сейвы/зеркала) — семантика объединена.
2. auto (default) сохраняет калибровку P2; окно в auto НЕ открывается (тост не делали — ноль UI-шума).
3. Смена manual→auto НЕ ретроактивна: накопленное распределяется по growth_cycle при следующем level-up (auto-ветка вызывает auto_allocate_all первым).
4. «Готово» disabled при unspent>0; Esc не закрывает при unspent>0 (нельзя потерять очки случайно).
5. «Авто» = auto_allocate_all + закрытие окна (перки опциональны, остаются на следующий level-up).
6. Перк: выбор окончателен в окне; непредложенные варианты доступны позже; min_level 2 (на первом level-up есть выбор), prereq-перки: brutal_strike/heavy_hand (sharp_edge, lvl 3), spell_power_2 (arcane_focus, lvl 3).
7. merchant объединён с trader (обе стороны сделки) — итого ровно 20 перков (в промпте сумма 6+5+5+4=20 при перечислении 21).
8. Стакирование аддитивное (два +10% → ×1.20; промпт допускал ×1.21 мультипликативно — выбрано простое).
9. Категории перков доступны всем героям (свобода билда; привязка к роли не делалась).
10. «ranged» = weapon subtype bow (staff остался дробящим маг-оружием); precise_shot действует на bow-атаки и scaling "ranged" abilities.
11. ley_line: +5 MP каждый раунд боя (не только в начале), живым героям.
12. scholar: +5% ко ВСЕМУ hero-XP (источник не фильтруется — упрощение).
13. CareerWindow показывает только профессии из job_defs героя (у Ervin 2 колонки).
14. Perks в BalanceSimulator НЕ активны (как abilities — «спарринг-партнёр консервативен», бонус игрока); n=100 окна P9 сохранены.
15. Перк-эффекты в recalc_stats ПОСЛЕ базовых формул; без перков тождественно P11 (калибровка не сдвинута, тесты StatsFormula не тронуты).
16. Миграция сейвов: `perks` без ключа → `[]` (без warning, как job_archer в P11); free_stat_points уже был в сейве.

## UNVERIFIED_API (P12)

- Tooltip карточек перка (полное описание при наведении) — ручная приёмка (Р12; headless не наблюдаемо).
- Esc-гейт LevelUpWindow реальной клавишей (тест — синтетический InputEventAction) — Р12.
- «Авто»/«Готово» кликами мыши в exported build — ручная приёмка.

## Техдолг (P12)

- LevelUpWindow карточки: clip_text обрезает длинные описания (tooltip показывает полное) — нормализация текстов перков при пополнении списка.
- Перк-лист в StatsWindow не показывается (73_perks_list не снимался — CareerWindow+LevelUpWindow покрывают наглядность; список перков героя — кандидат в P13 QoL).

## Что сделано (P9 — компакт; полный раздел утерян при откате песочницы и пересобран)

- Баланс enemies v6 (rat 130/280, wolf 300/340, bandit 400/300, skeleton 700/290, cleric 780/195/mp80, boar 260/240, bear 1100/340) — 11/14 окон BalanceSimulator, 3 отклонения доказаны (BALANCE.md). Фиксы изоляции симулятора: ремап партии по data.id каждый прогон (_party_member_by_id). Лагерь Alt+C (CampWindow: can_rest/rest, расход 1+1, сон до 06:00, полное hp/mp, журнал). Формация Alt+F в бою (BattleUI-панель, ход не съедает) и в мире (FormationWindow, Game.formation_row_for/set_formation_row). Справка F1 (HelpWindow). Журнал в игровом времени (game_timestamp). Settings debounce 250 мс + flush/_exit_tree. Меню: знак богов (GodsSign), интро (IntroOverlay, Main._show_intro), портрет Вивьен. Экспорт Linux/Windows + presets.

## Что сделано (P10 — компакт; полный раздел утерян при откате песочницы и пересобран)

- Полная русская локализация СЛОЕМ: Loc.gd (t/d/dd/do_/target_name/npc_instrumental), locale/strings_ru.json (352 ключа) + data_ru.json (326), Settings.locale="ru" + Options «Русский/English», 24 UI-файла под Loc.t, data-классы loc_name()/loc_description(), BattleCombatant/Chest/Animal локализация на создании, journal НЕ ретроактивен, грамматика (objectives-двоеточие, творительный NPC), «МП». Тесты locale=en в setup (фикстуры — канон), test_p10_loc, check_p10. Скриншоты в RU; exported build — русское меню (53).

## Что сделано (P11)

- **BLOCK 0 (P10.1)**: Trade tabs RU, Spellbook «Применить/Инфо», «нужно золото N (есть M)» (Loc.t ДО форматирования), Label3D героев loc_name, «Казль» = артефакт рендера (data_ru «Каэль» верифицирован), животные RU, «4 МП».
- **BLOCK 1 abilities**: data/abilities.json (10: fighter/mage/archer по рангам), job_archer (kael Adept 100xp, lyra Apprentice), Character.job_rank/known_abilities/archer_rank; BattleCombatant.abilities+ability_cooldowns (cd=N ходов, тик в начале хода); BattleManager._perform_ability (damage_mult/heal_pct/status/absorb; front_row/two_random); BattleUI — секция «Способности» в Skill-попапе.
- **BLOCK 2 статусы 2.0**: stun (skip), silence (fallback melee), bleeding (3/тик, не убивает), regeneration (5/тик), taunt/shield_wall (def×2)/mana_shield (absorb)/evasion (−0.30)/arcane_surge (×1.3 след. спелл).
- **BLOCK 3 ИИ 2.0**: taunt-цель обязательна (melee — front row), silence → melee, stun-skip в _begin_turn, caster heal <40%.
- **BLOCK 4**: hit_chance_tactical — archer по back-row при живом прикрытии −0.15, evasion −0.30, clamp [0.2,0.95]; прикрытие считает BattleManager.
- **BLOCK 5**: Settings.battle_anim_speed (0.5/1/2/4) + Options-контрол; BattleScene.anim_time делит задержки/твины; «Авто» (Easy/Normal; Hard-гейт по Settings.difficulty; ручное выключает; решение heal<30% → ability → attack weakest → defend<20%).
- **BLOCK 6 UX**: лог RichTextLabel BBCode (цвета, _escape_bbcode), превью «Далее: …» + «(оглушён)», туториал первого боя (world_flags, 1 раз).
- **Тесты**: test_p11_abilities / test_p11_ai_positioning / test_p11_speed_auto_ux, playtest_p11 3/3 (power_strike урон+cd=2 в бою, авто-бой, туториал-флаг). **TestRunner 214/214 (+12), CLI 215/215**, playtests p5–p9 8/4/7/6/4, check_p11 53/53; баланс n=100 — окна P9 сохранены (BALANCE.md «P11 Balance»).
- **Docs**: COMBAT.md (новый) + BALANCE/STATUS/PROJECT_MAP/TRACEABILITY/ANTI_PATTERNS/CHANGELOG.

## Решения P11 (зафиксировать)

1. Cooldown=N = пропуск N ходов (декремент в начале хода актора). 2. second_wind cd 99 = 1 раз за бой. 3. bleed не убивает (min 1 HP). 4. Back-row dodge только archer-подтипу; melee в 2-й ряд нельзя (P6). 5. Evasion clamp [0.2,0.95]. 6. Авто — toggle локальный, Hard-гейт через Settings.difficulty. 7. Скорость 4 варианта, деление задержек и твино. 8. Лог BBCode + экранирование «[»→«[lb]». 9. Превью до 4 имён + stun-пометка. 10. Туториал 1 раз на профиль, без автосейва. 11. Баланс: abilities — бонус игрока; врагов не трогали.

## UNVERIFIED_API (P11)

- Assign лямбды в поле узла не используется; авто-действие через call_deferred из update_turn_display (синхронный turn_started) — подтверждено playtest_p11.
- Tween duration через anim_time — визуально проверяется скриншотами (65).

## Техдолг (P11): нет. Известное: способности в BalanceSimulator не активны (политика спарринг-партнёра) — консервативно для баланса.

## 2026-12-31: GitHub как источник правды; P11 восстановлен из чекпоинта (3-й откат песочницы)

- **Что случилось**: третий откат песочницы вернул дерево проекта к P8 (коммит 3a7e67b, .git от 2026-12-29 07:05). P9–P11 уцелели ТОЛЬКО в локальных чекпоинтах `project_ckpt*.tar.gz` (протокол непрерывных чекпоинтов оправдался): лучший — ckpt10 (2026-12-29 11:28) с .git на ef891d8 и рабочим деревом 11:28.
- **Восстановление**: ckpt10 развёрнут поверх проекта; история P1→P8→ac8b0f5 (P10)→cdc2bc7 (recovery P9+P10)→ef891d8 (P9+P10 finalized) + P11-WIP закоммичен как d38bdf7. Финальный SHA P11 (32db037) и дистрибутивы p9/p10/p10.1 восстановлению не подлежали — пересобраны.
- **Фикс восстановления**: ScreenshotRunner `var foes :=` на динамической цепочке не компилировался (Parse Error, пойман тестом all_project_scripts_compile) — явный тип (52cdc3b). Больше расхождений с приёмкой P11 не найдено.
- **Ре-верификация на восстановленном дереве**: TestRunner **214/214**, CLI **215/215** (seed 777, first_randf 0.154416725039), playtests p5–p9 **8/4/7/6/4** + p11 **3/3**, check_p1–p8 + check_rand зелёные, BalanceRunner n=100 — окна P9 сохранены (work/logs/balance_n100.txt). Smoke экспортированного бинарника — 0 ошибок.
- **Регенерация потерянных артефактов**: экспорт Linux 74 МБ / Windows 110 МБ (совпадает с документированным), dist/gods_loi_p11.zip (67 МБ: бинарники + README), 51 RU-скриншот (download/screenshots_p11; все осмысленные по [SHOT-CHK]; «Казль» в мелких шрифтах — прежний артефакт рендера, data_ru «Каэль» верифицирован grep).
- **GitHub**: источник правды — `ketaevweb/gods_loi` (бывший gods_loi_p9, переименован пользователем). Push после КАЖДОГО коммита + сверка `git ls-remote`. Рабочий цикл и восстановление при откате — docs/TESTING.md «Git workflow».
- **Безвозвратные потери (принято)**: SHA 32db037, зеркала check_p9.py / check_p10.py / check_p11.py / gen_locale.py (воссоздать при P11.1/P12 — приёмочные контракты описаны в STATUS/LOCALIZATION/COMBAT), dist/gods_loi_p9|p10|p10.1.zip.

## Что сделано (P8 — архив)
# STATUS — Gods LoI SE Remake

Этап: **P11 (боевая система 2.0) — восстановлена из чекпоинта после 3-го отката; GitHub-миграция** · Дата: 2026-12-31 · Движок: Godot 4.7.2, GDScript, Forward+ (архив P8 ниже)

## Что сделано (P8)

- **BLOCK 0 — микрофиксы приёмки P7 (4 пункта)**:
  - **0.1 метки сундука**: НАЙДЕНА ПРИЧИНА «наложения» — P7-сундук строился ДВАЖДЫ (LocationScene вызывает setup() ПОСЛЕ add_child → _build_visuals создавал метки с display_name по умолчанию, вторая сборка добавляла метки рядом; get_node брал ПЕРВУЮ устаревшую). Фикс: пересборка сносит старые узлы + НАЗВАНИЕ (NameLabel, Y+0.6) и ПОДСКАЗКА (InfoLabel, Y+1.05) — два Label3D на разных высотах. Скриншот 47_chest_labels — «Storage chest» и «E — open» читаются раздельно. Поймано тестом test_p8_microfixes.
  - **0.2 Elena/Mira на карте**: Mira передвинута (-11.5,0,8) → **(-16,0,18)** — дистанция до Elena 5.3 → **16.1 юнитов** (>= 8; на карте подписи разнесены — 14_local_map переснят). Побочный эффект: Mira выведена из-под «стен» донжона (прежняя точка была внутри footprint keep).
  - **0.3 bread 3g — НЕ БАГ**: bread value 3, у Elena **price_override 2** → buy = round(2×1.5) = 3g, sell = 0.5×value = 2g. Это механизм P7 «override меняет ТОЛЬКО базу покупки» (анти-арбитраж: buy 3 > sell 2). Единственное исключение из «×1.5» — осознанное цена staple-еды у общего торговца. Зафиксировано в STATUS; зеркало в check_p8 + test_p8_microfixes.
  - **0.4 Spellbook hint**: под серым списком learnable добавлено «Talk to Magister Orlof in the castle to learn these spells.» (UX-подсказка из приёмки P7).
- **QuestData + quests.json (блок 1)**: `QuestData` (Resource, from_dict/from_id/to_dict; поля id/display_name/description/type/quest_giver/journal_entry_on_start|on_complete/start_conditions/is_repeatable/stages/rewards_on_complete). **Решение: формат stages — ЛИНЕЙНАЯ цепочка** (каждая стадия = {id, description, objectives, on_complete}; переход при выполнении ВСЕХ objectives стадии; цепочки >3 стадий — P9+). **4 квеста** (3 side + 1 main): quest_rats_in_cellar (kill 5 rat → talk mira; 30 XP/25g/minor_mana_potion×2), quest_ingredients_for_mira (collect 3 bloodroot + 2 glowcap → talk mira; quest_before: rats; 40 XP/30g/heal_potion), quest_guard_request (collect wolf_pelt → talk guard; 25 XP/20g/fighter 15), quest_pale_crystal (talk orlof → kill_and_collect mortagorn_cleric+crystal_shard → talk orlof; 100 XP/100g/amulet_of_focus, job 50/50). Данные: замок +5 крыс (kill 5 достижим), в лесу +1 Cleric of Mortagorn (мир под main-квест).
- **DialogueData + dialogues.json (блок 2)**: **Решение: raw Dictionary** (без отдельного Resource) — entry = {npc, text (fallback), journal?, entry_conditions?, nodes}. node = {text, options: [{text, next, conditions?}], next? (одиночный Next), actions?, journal?}. **Условия**: {quest_id, state: not_started|in_progress|completed}, {flag, value}, {item_id, min} (по сумке ПАРТИИ), {hero_level, min}, {job_rank, job, min}. **Действия**: start_quest, progress_quest, complete_quest, give_item, take_item, give_gold, unlock_location, learn_spell (через LearnSpellWindow.learn_for_gold), journal, set_flag. **16 entries**: 11 квестовых/лорных + 5 greeting_* (P5-конвенция сохранена — dialogue_id из locations.json валиден). offer-entries с journal-флагом; hand_over-узлы забирают wolf_pelt/crystal_shard.
- **DialogueManager (autoload, блок 2.3)**: start_dialogue(npc_id) — **СНАЧАЛА QuestManager.on_npc_talked (состояние квеста), ПОТОМ выбор entry** — тексты «сдай квест» показываются уже после завершения; entry выбирается по entry_conditions (с условиями приоритетнее безусловных), fallback greeting_<npc_id>; **actions узла выполняются при ВХОДЕ в узел** (в т.ч. start-узел — предложение квеста начинается само); options фильтруются условиями (get_visible_options — единый источник UI и choose_option); журнал ТОЛЬКО при journal-флаге (анти-спам). DialogueWindow: **режим use_manager** (текст узла + кнопки «> опция») + legacy-режим (статичный текст для старых тестов/скриншотов); Esc = close_dialogue.
- **QuestManager (autoload, блок 3)**: quests_state отдельным полем (serialize в Game.serialize["quests"]); **Решение: collect-objectives считаются ПО ЖИВОМУ ИНВЕНТАРЮ ПАРТИИ** (подписка на Events.inventory_changed → recount, clamp до count) — двойной счёт исключён архитектурно, продажа предметов честно откатывает прогресс ДО перехода стадии; прогресс завершённой стадии фиксируется. kill/talk — события (on_enemy_killed из apply_rewards; on_npc_talked из start_dialogue); **kill_and_collect выдаёт предмет ДЕТЕРМИНИРОВАННО** (не loot chance 0.5 — софтлока нет). Награды: **XP/job_xp ВСЕМ живым** (как XP боя), gold → Game.add_gold, items → активному (weight-гейт, потеря+warning как loot боя). on_complete стадии: journal_entry + unlock_location (forest — уже открыт с P5, no-op задокументирован). Метки: marker_for_npc (offer «!» / turn_in «?») + update_npc_markers(scene) — из build() с явной сценой (current_scene ещё null) и по quest_updated/location_changed/game_loaded. compass_target_position(): talk → NPC текущей локации, kill → ближайший враг типа, reach → выход, collect → null.
- **QuestWindow + JournalWindow (блок 4)**: QuestWindow (layer 43, Alt+Q): вкладки-тумблеры In Progress/Completed (решение P7 против TabContainer), активные квесты = имя (MAIN/Side) + описание стадии «что делать» + objectives «Kill Rat: 3/5» (зелёный при 100%), завершённые = имя + дата «Day N, HH:MM:SS»; обновление по quest_updated/game_loaded. JournalWindow (layer 43, Alt+J): журнал из world_flags["journal"] [{timestamp, text, type}], цвета по типу, **фильтры-тумблеры All/Dialogue/Quest/Event**, счётчик «N of M entries». **Кнопка Journal в StatsWindow теперь реальная** (заглушка P4-P7 снята; JournalWindow поверх статистики). Автозаписи: старт/стадия/завершение квеста, диалоги с флагом, level up, смена дня («Day N begins.»).
- **Метки и маркеры (блок 5)**: NPC «!» (жёлтый, квест доступен: quest_giver + start_conditions satisfied + not_started) / «?» (голубой, talk-target текущей стадии) — Label3D на 2.7 над именем; Compass — жёлтая стрелка к цели (угол atan2(dx,−dz) ставит WorldRoot._process из compass_target_position; за дугой — у края); LocalMap — жёлтое двойное кольцо + подпись «quest» на цели.
- **Интеграция (блок 6)**: WorldRoot: Alt+Q/Alt+J (действия quests/journal из Settings._register_input_map P1) через ModalStack-гейт; диалог через DialogueManager (use_manager=true); **тост «Quest completed: <name>»** в HUD (TOP_WIDE, 3.5 c, Events.quest_completed); компас-стрелка каждый кадр. BattleManager.apply_rewards → on_enemy_killed по каждому врагу. LocationManager.enter_location → on_location_entered. Save/load: Game.serialize["quests"] (journal едет в world_flags); deserialize ПОСЛЕ восстановления party (recount collect по живым сумкам); **старый сейв P1-P7 без ключа «quests» → ровно один push_warning, пустые quests_state и журнал**.
- **Тесты (блок 7.1)**: 14 модулей **+36 кейсов = TestRunner 185/185** (149 → 185): test_p8_quests_data (структура/цели/награды/roundtrip), test_p8_dialogue_data (16 entries, граф next, условия/действия), test_p8_quest_start (условия/повтор/журнал), test_p8_quest_progress (kill 4/5→5/5, collect recount + откат продажей, анти-преждевременный переход), test_p8_quest_complete (награды/журнал/quest_completed/повтор безопасен), test_p8_dialogue_conditions (все 5 типов условий, выбор entry по 3 состояниям, фильтр опций, choose_option), test_p8_dialogue_actions (все 10 действий, отказы), test_p8_journal (хранилище/автозаписи/фильтры окна), test_p8_save_load_quests (roundtrip слота + миграция старого сейва), test_p8_quest_hooks_battle (реальный бой rat → 1/5; клирик → shard детерминирован), test_p8_quest_hooks_dialogue (start_dialogue стартует квест узлом; порядок talk→entry), test_p8_all_quests_completable (все 4 квеста end-to-end + hand_over через диалоги + метки offer/turn_in/none), test_p8_microfixes (метки сундука, 16.1 юнита, 5 крыс, клирик, bread mirror, подсказка), test_p8_windows (Alt+Q/Alt+J реальным вводом, Esc по одному, компас-угол, метки в сцене, тост).
- **Playtest (блок 7.2)**: `--scenario=p8` — **6/6 GREEN** на реальном WorldRoot: new_game → замок → autosave → метки «!» → Mira: диалог-ветвление стартует rats → РЕАЛЬНЫЙ бой с крысой (hook 1/5) + догон 4 → сдача: talk завершает ДО выбора entry → entry = offer ingredients (цепочка) → herbs → ingredients complete → Marcus: опция «Any work?» → quest_offer → pelt → hand_over (take_item) → Orlof: Pale Crystal → второй разговор закрывает talk-стадию → клирик → shard → сдача → Alt+Q (4 completed) / Alt+J (>= 6 записей) → save/load слота 3.
- **Скриншоты (блок 7.3)**: +8 P8 (**47_chest_labels** — метки сундука раздельно; 44_quest_marker — «!» над Mira; 43_dialogue_branch — 3 опции ветвления; 40_quest_window — «Kill Rat: 3/5»; 46_compass_quest — стрелка + «!» на Orlof/Guard; 45_quest_complete — тост «Quest completed: The Guard's Request» + золото 100→148; 41_quest_window_completed — 2 completed; 42_journal — 17 записей, фильтры) + пересъёмки 02_world/14_local_map (BLOCK 0). Всего **39 PNG**, все «осмысленные» по self-check.
- **check_p8.py (блок 7.4)**: **89 проверок**: gdparse; quests.json (структура/цели/награды/quest_before); dialogues.json (16 entries, граф next, условия, действия, hand_over, journal-флаги, dialogue_id локаций); BLOCK 0 (16.1 юнита, 5 крыс, клирик, Chest NameLabel/InfoLabel, bread mirror, подсказка); ядро + autoload-порядок; QuestManager/DialogueManager API; порядок talk→entry; hooks (бой/локация/метки из build); Events-сигналы; Game serialize/reset/миграция; окна ModalStack; детерминизм-зеркало; раннеры (14 модулей/сценарий p8/8 скриншотов/reset кадра 44); зеркала (xp всем живым, collect recount, 195 XP/175 gold, 9 стадий).
- **Миграция чекеров P1-P5**: autoload-списки +QuestManager/DialogueManager (p1/p3/p4/p5); «будущие классы» QuestManager/DialogueManager удалены из forbidden (p1/p2); layer-41 через const LAYER (p5); check_p6/p7 — без правок, зелёные.

## Найдено и исправлено в P8 (реальный Godot / скриншоты)

1. **`A and B or C` в journal_add** — bool-выражение вместо текста (gdparse молчал, движок поймал: «argument 1 should be String but is bool») — явные переменные start_text/complete_text.
2. **Метки сундука строились дважды** — setup() ПОСЛЕ add_child в _build_chests → первый _build_visuals писал текст по умолчанию «Chest» (тест test_p8_microfixes брал get_node("NameLabel") — устаревшую метку). Фикс: очистка старых узлов в пересборке.
3. **Метки NPC при build() молчали** — update_npc_markers читал current_scene, который назначается ПОСЛЕ scene.build() → сигнатура update_npc_markers(for_scene = null), build передаёт self. Поймано playtest p8 (метка «!» не видна).
4. **SpellbookWindow/EquipmentWindow: `active_character_changed.connect(_refresh)`** — сигнал С аргументом (index), _refresh() без аргументов → ошибка при смене героя с открытой книгой (поймано test_p8_microfixes через set_stats_for_test). Фикс: лямбда `func(_index: int) -> void: _refresh()`.
5. **Кадры 34/35 (P7) стартуют квесты** — _world._try_interact() открывает диалоги Mira/Orlof → start-узлы теперь имеют actions start_quest → к 44 кадру quest_rats уже in_progress («!» не видно). Фикс: QuestManager.reset() в начале кадра 44 (задокументировано в ScreenshotRunner).
6. **26_battle_caster (defeat=true)**: после defeat-reload в 24 партия свежая lvl 1 — death_bolt (44) выкашивал её до снимка. Фикс: перед боем 26 партия усиливается до lvl 14 (только кадр, не геймплей) → defeat=false гарантирован.
7. **Coroutины без await в test-модуле** — `_test_npc_positions()` (sync-вызов async-функции) оставляли кейсы «висящими» → [TEST] с пустым именем; все case-функции теперь await.
8. **Тест p5_locations: 2 крысы → 5**, playtest p6 «после победы 1 крыса» → 4 (миграция под quest-мир, обе зелёные).
9. **FixtureTool**: serialize добавил ключ "quests" — фикстуры перегенерированы (-- --regen-fixtures), коммит == генератору.

## Решения P8 (по требованию промпта «зафиксировать»)

1. **Формат quests.json: stages (линейная цепочка)** — подтверждён; 4 квеста покрывают kill/collect/talk/kill_and_collect; reach реализован (objective + on_location_entered), но в данных не используется.
2. **Формат dialogues.json: nodes с options/actions** — подтверждён; DialogueData как raw Dictionary (отдельный Resource не нужен: данные read-only, логика в DialogueManager).
3. **Журнал: Game.world_flags["journal"]** — отдельного поля в Game не заводилось (флаги едут с сейвом — тот же паттерн, что chests_opened/trader_gold).
4. **XP за квесты: rewards_on_complete.xp ВСЕМ живым членам партии** (полная сумма, как XP боя) + XP врагов из BattleManager — суммируются естественно (разные источники, один add_hero_xp).
5. **Quest markers: «!»/«?» над NPC — реализованы; стрелка на компасе — реализована; маркер на local map — реализован.**
6. **Pale Crystal stage 1 (talk Orlof) → unlock_location forest**: forest открыт с P5 — unlock_location(id) идемпотентен (already unlocked → no-op); stage 1 реальную работу делает journal-запись. Задокументировано, дубля unlock нет.
7. **Dialogue fallback**: NPC без подходящего entry → «greeting_<npc_id>» по конвенции P5; если и его нет → "" (DialogueWindow показывает fallback «Hello, I am <name>.» — правило 5).
8. **learn_spell в диалоге Orlof**: действие делегирует в LearnSpellWindow.learn_for_gold (цены в spells.json — единый источник; dialogue-действие — задел P9 «учёба через разговор», сейчас учим кнопкой Learn).
9. **Автозапись в journal при talk: ТОЛЬКО с флагом journal** (entry или узел) — «Spoke with X» не спамит на каждый диалог.
10. **QuestWindow: вкладки In Progress/Completed — подтверждены** (кнопки-тумблеры, как TradeWindow — P7.8).
11. **JournalWindow: filter by type — реализован** (All/Dialogue/Quest/Event).
12. **NPC без entry для quest_progress/completed**: показывается следующий подходящий entry (порядок: с условиями приоритетнее); полный empty-случай — fallback приветствие. Специальный generic «Not yet» не заводился — progress-entries есть у всех квестовых NPC.
13. **take_item в hand_over**: квест завершается событием talk ДО открытия диалога (награды сразу), предмет забирается опцией hand_over в том же разговоре; отказ take_item (предмет продан) — запись в errors, награды не откатываются (осознанный компромисс — «сдал/не сдал предмет» не влияет на уже выданную награду; collect-objective всё равно требовал наличие).
14. **Данные мира под квесты**: 5 крыс в замке (kill 5 без респауна), Cleric of Mortagorn x1 в лесу у северного края (-4,-24), Mira в юго-западный двор (-16,18).

## Технический долг (учёт, P8)

- **Баланс врагов** (P9): без изменений — BalanceSimulator 100% win.
- **Квестовые цепочки >3 стадий, repeatable-квесты, «Затерянный в лесу» (hermit)** — P9+.
- **Toast-очередь**: второй завершённый квест перезаписывает текст первого (тост один) — P9.
- **Компас-стрелка только к первой неполной objective** первого активного квеста — несколько целей одновременно не рисуются (P9-полировка).
- **JournalWindow не ограничивает размер журнала** — world_flags["journal"] растёт монотонно (P9: cap/rotation).
- **Кнопка Journal из StatsWindow и Alt+J дают одно окно** — дублирование ссылки допустимо (окно создаётся по требованию).
- UNVERIFIED_API: Р2 (LMB drag), Р4 (шапка), Р5 (edge scroll CAPTURED), Р6 (mouse_mode бой), Р7 (battle_cam_anim Tween) — ручная приёмка, без изменений. Новых подозрительных API нет (Label3D-метки/CanvasLayer-окна — пройденные пути P5-P7).

## Что НЕ сделано (план)

- P9: полировка, баланс по BalanceSimulator (техдолг P6), ALT+F формация в бою, лагерь Alt+C, статус-иконки, фиксированная ширина PartyHUD-баров, эффекты p9_buff-предметов, портативный крафт (alembic), Help-экран F1, интро/лор-заставка, портрет Вивьен, анимированный знак богов в меню, экспорт Windows/Linux/web, финальная приёмка по SCOPE.

## UNVERIFIED_API (изменения P8)

- Р8-P8 (новый, низкий риск): **тост quest_completed** — рендер по Events.quest_completed проверен скриншотом 45; в headless текст/видимость проверены тестом. Таймер скрытия (3.5 c) — SceneTreeTimer, в бою не тикает (бой скрывает HUD-слой целиком).
- Р6 (mouse_mode в бою), Р7-P6 (battle_cam_anim), Р2 (LMB drag), Р4 (шапка), Р5 (edge scroll в CAPTURED) — без изменений.

## Следующее по плану (P9)

- Полировка/баланс/экспорт (последние 10% качества): баланс врагов ×5-10 по BalanceSimulator, Camp Alt+C, формация ALT+F, debounce Settings, Help-экран F1, портреты/арт, анимированное меню, экспорт builds, финальная приёмка по SCOPE.md. Точки готовности P8: QuestWindow/JournalWindow как шаблоны окон; DialogueManager — точка расширения (learn через разговор, торговые опции); world_flags["journal"] — база для интро-лора.

---

## Что сделано (P7)
## Что сделано (P7)

- **BLOCK 0 — микрофиксы (5 пунктов из приёмки P5/P6)**:
  - **0.1 бары HP/Mana**: НАЙДЕНА ПРИЧИНА «полный HP выглядит ~70%» — ratio был верен (заливка = 100% СВОЕГО бара), но XP-бар лежал ВНЕ split и растягивался на всю панель (~380px), а HP/Mana жили в левой колонке (~200px) — визуальное сравнение с XP давало «~52-70%». Фикс: ВСЕ 5 баров StatsWindow — фиксированные 200px (BAR_WIDTH + SIZE_SHRINK_BEGIN, начало на одной x-координате). Пиксельный замер свежего 03_stats.png (scripts/measure_bars_p7.py): Health 200px fill = ratio 1.000, Mana 200px = 1.000, Food 130px = 0.650, Water 176px = 0.880 — fill_px/bar_px == численный ratio ТОЧНО. PartyHUD: все бары всех 4 героев полные → заливки 104px (бар растягивается до 104 в слоте — равномерно для HP и MP), ratio 1.0. Таблица замеров в отчёте этапа.
  - **0.2 26_battle_caster.png**: переснят на РЕАЛЬНЫЙ каст — партия с полным HP защищается, условие снимка проверяет `spell == "death_bolt"` (не просто ход клирика); в логе кадра «Cleric of Mortagorn casts death_bolt: Ervin takes 44», defeat = false. Печатается строка-подтверждение в прогоне.
  - **0.3 HUD-текст**: ровно 2 короткие строки («WASD — движение | мышь — обзор | Shift — бег | E — интеракция» / «Esc — меню | Alt+I — статы | I — инвентарь | Alt+M/W — карты»); «локация | время, день | золото» переехало в PartyHUD (низ справа, обновление каждый кадр). Компас не перекрывается (длина строк ~70 символов << x компаса; тест microfixes проверяет get_string_size vs Compass.PANEL_SIZE).
  - **0.4 P4-тестовые предметы**: убраны с земли замка (ground_items: []), перенесены в **сундук** `castle_storage` (новый class_name Chest: плейсхолдер-бокс + Label3D «— E: open», лут одним открытием через open_for, weight-гейт как loot в бою, переполнение = потеря+warning). Открытость в `Game.world_flags["chests_opened"]` (ключ "castle#castle_storage") — переживает сейв/лоад и перестройку локации (тест). Цепочка интеракции E: NPC → выход → враг → **сундук** → предмет → животное.
  - **0.5 spawn rotation**: новые поля `spawn_yaw`/`spawn_pitch` в locations.json + LocationData (to_dict симметричен), применяются в WorldRoot._on_location_changed. Castle: yaw 0 (вид на ворота/знамёна/башни/фонарный ряд), pitch -0.06; forest: yaw 0 вглубь. 02_world.png переснят.
- **Spellbook (блок 1)**: `SpellData` (RefCounted-обёртка сырой записи spells.json: школа/эффект/цель/range/ранг/уровень/learn_price/model_color/extra; статические from_dict/from_id/to_dict/rank_sufficient/effect_text). `data/spells.json` расширена с 4 до **12 заклинаний**: +magic_missile (arcane 4/15, starter), poison_cloud (poison 12/30 all_enemies + poison chance 1.0), curse (death debuff −20% защит 3 раунда), bless (holy buff +20% melee/magic всем на 3 раунда), shield (arcane buff +50% защит 3 раунда), chain_lightning (arcane 18/40 all_enemies, Expert), greater_heal (holy 18/80, Expert), resurrection (holy utility, Master — поднять павшего с 50% HP). Школа "arcane" добавлена в валидные. **Миграция данных**: ключ characters.json `spells` → `spells_known` (from_dict читает ОБА — старые данные/сейвы не ломаются); стартовые книги: Lyra — magic_missile/fire_bolt/ice_shard/heal, Vivien — magic_missile, Ervin/Kael — без магии (учатся у Orlof).
  - `Character`: `spells_known` (сериализуется в сейве; миграция — из шаблона), `cast_blocker(spell_id, in_battle)` — строка-причина (неизвестно/не в книге/ранг/уровень/мана/battle-only), `cast_spell(spell_id)` — вне боя: heal (power × множитель (magic·0.01+1), тот же, что в бою), buff (статус с флагом until_battle_end), utility-resurrection (первый павший член партии с 50% max_hp; мана НЕ списывается при отказе); damage/debuff вне боя — отказ «battle only»; `learn_spell` (неизвестно+learnable+ранг+уровень), `mage_rank()`. Каст вне боя даёт mage job-xp 2. Сигнал `Events.spell_cast(spell_id, caster_id, target_id)` (target "learn" — изучение).
  - `SpellbookWindow` (layer 43, ModalStack, кнопка «Spellbook» в ряду Journal/Equipment/Preview/Spellbook/Alchemy StatsWindow): заголовок «Spellbook — <имя>: lvl N (Mage <ранг>)», известные заклинания (школа/MP/эффект; Cast — если применимо вне боя, Info — tooltip-причина), серый список learnable (цена/ранг), строка результата каста, ScrollContainer, Close/Esc.
  - `LearnSpellWindow` (layer 43, кнопка «Learn» из диалога магистра): все learnable-заклинания с ценой; транзакция — СТАТИЧЕСКАЯ `learn_for_gold(ch, spell_id)` (тестируется без окна): золото → learn_spell, при отказе learn_spell золото ВОЗВРАЩАЕТСЯ (атомарность); disabled + причина «needs gold X (have Y)» / «needs <ранг> rank» / «already known».
- **Statuses в бою**: `BattleCombatant.add_status(name, turns, extra={})` — extra (stat_bonus/defence_bonus/defence_penalty) читаются геттерами: `get_melee_power`/`get_magic_power` ×(1+Σ bonus), `get_defence` ×(1+Σbonus−Σpenalty, пол 0.1); повторный статус обновляет срок (максимум), не дублирует. `from_character` копирует until_battle_end-баффы Character в бой (обычные статусы — нет). Тик раунда гасит сроки как у poison/burning. `BattleManager._apply_victory_sync` СНИМАЕТ until_battle_end после боя (решение: «бафф живёт до конца следующего боя»).
- **Новые эффекты заклинаний в бою**: `BattleManager._apply_spell_effect` — единая точка по effect_type: heal (P6-семантика), buff (all_allies → вся живая партия / self), debuff (single), utility (resurrection — первый павший своей стороны, alive=true + 50% max_hp), damage (single — как P6; **all_enemies** — spell_attack каждому живому + статус каждому, result["targets"]). invalid-случай ВОЗВРАЩАЕТ ману. BattleUI: не-single цели идут без попапа цели; лог форматов revived/status/targets.
- **Алхимия (блок 2)**: `data/recipes.json` — **16 рецептов** (все 8 ингредиентов покрыты; новые предметы: greater_heal_potion, mana_potion, strength_potion, poison_coating, trail_ration, herb_salve, ice_resist_potion, elixir_of_luck, warrior_brew, holy_water, alembic — items.json 47→**58**). `AlchemyManager` (RefCounted, статические): known_recipes по рангу Mage, can_craft (ингредиенты+ранг+weight-гейт результата), craft → {ok, recipe, success, consumed, produced, chance, roll, reason}: успех — списать все, создать (inventory.add_item — can_add проверен заранее); провал — потеря ПОЛОВИНЫ каждого ингредиента (ceil, «частичный успех»); бросок строго Game.rng; шанс = success_chance рецепта + бонус ранга (Adept +0.10, Expert/Master +0.20, cap 0.95). BlackBox alchemy.craft. `AlchemyWindow` (layer 43; из StatsWindow и из диалога Mira): рецепты с подсветкой «есть/нужно» (зелёный/красный), шанс %, Craft disabled с tooltip, строка результата «Success! Created: ...» / «Failed! Ingredients lost: ...».
- **Торговля (блок 3)**: `data/traders.json` — 3 торговца: trader_elena (gold 500, 18 позиций: зелья/еда/вода/misc/лёгкая броня/iron_dagger/травы; buys_types: почти всё), alchemist_mira (gold 300, зелья+ингредиенты; у неё станок), magister_orlof (gold 100, НЕ торгует, teaches all_learnable). `TradeManager` (RefCounted): buy_price = value × 1.5 (price_override заменяет БАЗУ; clamp ≥1), sell_price = value × 0.5 — **арбитраж buy→sell арифметически закрыт** (override ≤ 2×value проверяет check_p7); золото торговца НЕ бесконечно: состояние в `Game.world_flags["trader_gold"]` (едет с сейвом — тест roundtrip), покупка → герой −price / торговец +price, продажа → наоборот; buy атомарен (откат золота при отказе weight-гейта). `TradeWindow` (layer 43, из диалога торговца): вкладки Buy/Sell — две кнопки-тумблера (решение: TabContainer не стилизован под плейсхолдер-тему), Buy — ассортимент+цены (disabled: золото/вес), Sell — сумка активного героя (disabled: тип не покупается / золота торговца мало), «Your gold | Trader gold», BlackBox trade.buy/trade.sell.
- **Интеграция (блок 4)**: locations.json — +NPC `orlof` (-6,0,-2, у западной стены двора) и `mira` (-11.5,0,8, у южной), trader_id у трёх; dialogues.json — +greeting_orlof/greeting_mira, текст Elena обновлён (теперь реально торгует); `NPC.set_trader`, DialogueWindow строит кнопки **Trade/Alchemy/Learn** по trader_id (Orlof: только Learn; Mira: Trade+Alchemy; Elena: Trade) — подокна пушатся поверх диалога (Esc закрывает верхнее); StatsWindow: кнопки «Spellbook» и «Alchemy» в нижний ряд.
- **Тесты (блок 5.1)**: 8 модулей **+35 кейсов** = TestRunner **149/149** (113→149; 114-базис P6 + поправленные data-тесты + 35 новых): test_p7_spells_data (12 заклинаний/поля/калибровки/roundtrip/ранги/стартовые книги/learnable-цены 60..300), test_p7_spellbook (cast heal/buff/resurrection вне боя, blocker-причины, learn_spell по лестнице рангов Apprentice→Master через job-xp, spells_known roundtrip + миграция старого сейва), test_p7_alchemy (known по рангам, can_craft, детерминизм craft по seed, ОБЕ ветви на 100 seed'ах, потеря половины, бонус ранга, weight-гейт с очисткой стартовых трав), test_p7_trade (цены/override/clamp, can_buy/can_sell, транзакции с золотом торговца, персистентность world_flags через serialize/deserialize), test_p7_statuses (bless ×1.2, shield ×1.5, curse ×0.8, композиция, тики, poison-пол 1HP/burning-смерть, бафф вне боя → в бой, снятие после боя), test_p7_battle_spells (magic_missile 42, poison_cloud/chain_lightning по всем врагам + статусы, bless all_allies 4 героя, curse ×0.8 в бою, resurrection в бою, BalanceSimulator: win 100% в обеих конфигурациях, spell-ветвь реально используется), test_p7_learn_spell (learn_for_gold: успех 100→40, отказ без золота, «ровно 60», blocker-причины, атомарность при отказе), test_p7_microfixes (геометрия баров 200px/одна x/ratio 1.0, HUD 2 строки vs компас, PartyHUD status-line, сундук: данные/спавн/лут/флаг/повторное открытие пусто, spawn_yaw применяется).
- **Playtest (блок 5.2)**: `--scenario=p7` — **7/7 GREEN** на реальном WorldRoot: New Game → замок (autosave, 4 NPC) → E у Elena → TradeWindow → Buy minor_heal_potion (100→62) → Sell bread (+2, Elena 538→536) → Esc иерархия (Trade закрыт, диалог остался) → Orlof → Learn magic_missile (62→2) + отказ fire_bolt (needs gold) → Mira → AlchemyWindow → Craft из стартовых трав (обе ветви валидны, alchemy.craft в blackbox) → Alt+I → Spellbook → Cast heal (mp −10, hp вырос) → бой с крысой (dex 99 — Lyra ходит первой) → `_ui._on_target_chosen(0, "fire_bolt")` → victory → save/load slot 3: заклинания/инвентарь/мутированное состояние откатилось.
- **Скриншоты (блок 5.3)**: +7 P7 (30_spellbook, 31_alchemy, 32_trade_buy, 33_trade_sell, 34_craft_result «Success!», 35_learn_spell, 36_battle_fire_bolt с попапом 71 над волком) + пересъёмки 02_world/03_stats/26_battle_caster. Всего **31 PNG**, все «осмысленные» по self-check; 26 — реальный каст (defeat = false).
- **check_p7.py (блок 5.4)**: **109 проверок**: gdparse; spells.json (12, школы+arcane, эффекты, цели, ранги, learn_price 60..300, калибровки, статусы); recipes.json (16, item_id оба конца, покрытие всех 8 ингредиентов, шансы); traders.json (3, gold>0, товары существуют, анти-арбитраж override ≤ 2×value, Orlof/Mira-семантика); BLOCK 0 (ground_items пуст, сундук с P4-набором, spawn_yaw/pitch, spells_known-миграция, стартовые травы, диалоги, trader_id); файлы ядра; Character-API; Events.spell_cast; BattleCombatant/BattleManager/перенос until_battle_end; BalanceSimulator/BattleUI миграция; ModalStack-дисциплина 4 окон; мир (HUD 2 строки, spawn_yaw, сундук, NPC.set_trader, DialogueWindow-кнопки, StatsWindow-кнопки, PartyHUD status-line); детерминизм-зеркало; раннеры (8 модулей/сценарий p7/7 скриншотов/условие реального каста); зеркала формул (цены 38/13, override-арбитраж, clamp, шанс алхимии +0.10/+0.20 cap 0.95, ранг-гейт, модификаторы 307/447/238).
- **Миграция чекеров P5/P6**: check_p5 — castle 4 NPC; check_p6 — spells_known, arcane-школа, power=0 допустим для buff/debuff/utility; items 47→58 в test_items_data; ground/pickup-тесты переведены на chest+drop-поток; фикстуры перегенерированы (spells_known + стартовые травы в golden saves).

## Найдено и исправлено в P7 (реальный Godot / скриншоты)

1. **`heal()` возвращает void** — `out["heal"] = heal(amount)` не компилировался («Cannot get return value of call»). Фикс: before/after-дельта.
2. **INFERENCE_ON_VARIANT** (warning-as-error 4.7.2): `var trader := DB.get_table(...).get(...)` (TradeManager), `var missile := round(...)` (Variant-выражение), `var compass := _world._compass` (нетипизированный мир в тесте) — 3 места, явные типы.
3. **Кэш class_name без --import**: новые SpellData/Chest «Could not find type» при первом прогоне — регламент `--import` после добавления class_name (уже был задокументирован в P5).
4. **Стартовые травы маскировали гейты**: у всех героев herb_bloodroot ×2 (решение 5.2) — тесты alchemy/trade, писавшие «инвентарь пуст», ловили лишние предметы. Фикс тестов: inventory.clear() в сетапе.
5. **NPC-маг стоял в 1.1 м от Elena**: интеракт у Elena открывал диалог Orlof (ближайший — 1.12 м против 1.0 м, разница в пределах погрешности радиуса) — playtest-шаг торговли падал. Фикс: Orlof/Mira отодвинуты по двору; интеракт-приоритет не менялся.
6. **AlchemyWindow не показывал результат крафта**: craft() не возвращал ключ "recipe" — окно-условие `_last_result.has("recipe")` молчало. Фикс: ключ в результате manager'а (поймано скриншотом 34 — пустая строка результата при списанных травах).
7. **36_battle_fire_bolt ловил end-экран вместо попапа**: fire_bolt (71) убивает крысу мгновенно → за 45 кадров ожидания бой заканчивался. Фикс: снимок сразу после action_resolved каста (1 кадр — как 22_battle_action).
8. **`_on_target_chosen` — метод BattleUI, не BattleScene** (playtest-шаг каста) — путь как в скриншотах P6 (`battle._ui._on_target_chosen`).
9. **cast_blocker: ранг-гейт не проверяем «известным» Expert-заклинанием** у Adept-героя (спелл не в книге → «spell not known» раньше ранга) — тест инъектирует spell_id прямо в книгу.
10. **Продажа minor_heal_potion Elena**: sell 12.5 → round 13; тест персистентности считал «536», факт 525 (538−13) — арифметика теста исправлена.

## Решения P7 (по требованию промпта «зафиксировать»)

1. **Spellbook-кнопка**: ОТДЕЛЬНАЯ кнопка в ряду Journal/Equipment/Preview/Spellbook/Alchemy (Journal остаётся заглушкой P8 — замена меняла бы семантику мануала ALT+J).
2. **LearnSpellWindow**: ОТДЕЛЬНОЕ окно (layer 43), открывается кнопкой «Learn» из диалога Orlof; транзакция `LearnSpellWindow.learn_for_gold` — статическая, тестируется без UI.
3. **Alembic**: предмет добавлен (misc, 1.5 kg, 200g), на P7 НЕ открывает крафт где угодно — крафт только у NPC-алхимика (у неё станок); alembic — задел P9 (портативный крафт). Задокументировано в описании предмета и BALANCE.md.
4. **Провал крафта = потеря ПОЛОВИНЫ ингредиентов** (ceil на каждый ингредиент рецепта; «частичный успех» — вариант промпта); зелья создаются только при успехе.
5. **Длительность баффов вне боя**: до конца СЛЕДУЮЩЕГО боя (флаг until_battle_end; «до сна» — сна на P7 нет, лагерь P9). В бою — N раундов (3) по тику начала раунда.
6. **Коэффициенты торговли: buy ×1.5 / sell ×0.5 — подтверждены**; price_override меняет ТОЛЬКО базу покупки (продажа всегда 0.5×value — анти-арбитраж), check_p7 следит (override ≤ 2×value).
7. **Золото торговца обновляется** при покупке/продаже и живёт в world_flags (сейв) — infinite gold закрыт.
8. **TradeWindow вкладки: две кнопки-тумблера** Buy/Sell (не TabContainer — стилизация плейсхолдер-темы, проще тестировать).
9. **Новые предметы рецептов добавлены** (11 шт. в items.json); боевые эффекты strength_potion/poison_coating/elixir_of_luck/ice_resist_potion — тег p9_buff (эффекты предметов в бою — P9), использование (heal/mana/food) работает через существующий use_item.
10. **Миграция сейвов P4-P6**: CharacterData.spells → spells_known (from_dict читает оба ключа; Character.from_dict без поля spells_known берёт шаблон — старые сейвы дают стартовые книги, выученное P7 теряется — ожидаемый путь, задокументирован). Фикстуры перегенерированы (spells_known в golden saves).
11. **XP-бар-аномалия (0.1)**: причина «~70%» — РАЗНАЯ ШИРИНА баров (XP растягивался на панель, HP/Mana — колонка split), а не ratio/step (step=0 и 64px-значения исправлены ещё в P5). Фикс — фиксированные 200px для всех баров окна; пиксельная таблица в отчёте подтверждает fill_px/bar_px == ratio.
12. **BalanceSimulator-политика**: кастует только damage-заклинания (первое доступное); heal/buff в симуляции не используются — спарринг уроном. С заклинаниями win 100% (как без — потолок; «win rate выше» недостижим, в тесте зафиксировано «==» + факт использования spell-ветви через разницу DPS).
13. **Resurrection в бою**: цель выбирается автоматически (первый павший своей стороны) — попап цели павших в UI не делается (P9 при полировке UI боя).
14. **Курсовые предметы (Trail ration x2 из хлеба)**: r_bread_toasting — экономика еды из P4-хлеба; повышение Food без боя.

## Технический долг (учёт, P7)

- **Баланс врагов** (P9): BalanceSimulator по-прежнему 100% win во всех сценариях (у врагов HP ×5-10 или урон/5 — таблицы P6); заклинания добавили вариантов, но не изменили исход.
- **Крафт только у Mira** — alembic-предмет не активен (P9).
- **Квесты/диалоги-ветвления** (P8): Journal-кнопка осталась заглушкой; DialogueWindow-кнопки Trade/Alchemy/Learn — точка расширения для квестовых опций.
- **PartyHUD-бары растягиваются до 104px** (BAR_SIZE 92 = минимум): равномерно для HP/MP, ratio не искажает; фиксация ширины слота — P9-полировка.
- **Статус-иконки в BattleUI** не рисуются (статусы видны в логе и StatsWindow) — P9.
- **UNVERIFIED_API Р7 (новый)**: `SubViewport`-рендер в TradeWindow не используется (окна Control — рендерятся штатно, скриншоты подтверждают); новых подозрительных API нет. Р6 (mouse_mode в бою), Р7-P6 (battle_cam_anim), Р2/Р4/Р5 — прежние.

## Что НЕ сделано (план)

- P8: квесты, журнал ALT+J, диалоги-ветвления, персистентность убитых врагов (world_flags), story-unlock локаций.
- P9: полировка, баланс по BalanceSimulator (техдолг P6), ALT+F формация в бою, лагерь Alt+C, статус-иконки, фиксированная ширина PartyHUD-баров, эффекты p9_buff-предметов, портативный крафт (alembic), Help-экран F1.

## UNVERIFIED_API (изменения P7)

- Р7-P7 (новый): **чекскрин 34_craft_result** — строка результата крафта рендерится по ключу "recipe" в результате manager'а; в headless-тестах текст проверен, в рендере — скриншот. Риск низкий.
- Р6 (mouse_mode в бою), Р7-P6 (battle_cam_anim), Р2 (LMB drag), Р4 (шапка), Р5 (edge scroll в CAPTURED) — без изменений.

## Следующее по плану (P8)

- Квесты (журнал ALT+J, Quest UI ALT+Q), диалоги-ветвления, награды/завершение, персистентность убитых врагов, story-unlock. Точки готовности P7: DialogueWindow-кнопки (расширение опций), world_flags (chests_opened/trader_gold — паттерн хранения), traders.json (npc_id-связка).

---


## Что сделано (P6)

- **Данные (блок 1)**: `EnemyData` (Resource, 26 полей: role melee/archer/caster/boss, статы, 7 защит из StatsFormula, crit, initiative (итог = dex+base), xp/job_xp/gold/loot_table, spells, model_color/size), `data/enemies.json` — 7 врагов по таблице промпта (rat 20hp/5xp, wolf 45/15, bandit 60/25, skeleton 55/30 + death 50, **mortagorn_cleric 70hp/60mp, magic 45, death-защита 80, death_bolt — лор стр. 11**, boar 35/10, bear 120/55), `data/spells.json` — 4 заклинания (death_bolt death 8/30, fire_bolt fire 6/25 + статус burning 30%, ice_shard ice 6/22, heal holy 10/40 self). DB.get_enemy/get_spell уже были — таблицы подхватились без правок DB.
- **Ядро боя (блок 2)**: `BattleFormulas` — ЧИСТЫЕ детерминированные формулы (rng аргументом): hit = 0.75 + (dexA−dexD)·0.01 clamp [0.5..0.95]; physical = max(1, round(melee·coeff − def + ±10%·base)); coeff = 1+(min+max)/100, рукопашная игрока 0.6, у врага melee_power и есть атака (coeff 1.0 — пример промпта rat 8 vs def 298 → 1); crit ×1.5 (константа стр. 9); spell = max(1, round((magic·0.01+1)·power − def(school))) БЕЗ крита/промаха; flee = 0.5 + (dex−max_enemy_dex)·0.02 clamp [0.25..0.95]; difficulty ×0.7/1.0/1.3 floor — ТОЛЬКО к базовым статам врага при спавне (формулы урона не трогаются — калибровка BALANCE.md валидна). `BattleCombatant` (RefCounted, обёртка Character/EnemyData; состояние боя — current_hp/mp, статусы; синк в Character ТОЛЬКО на конце боя). `TurnQueue` (раундовая модель: все ходят раз за раунд, инициатива DESC, тай-брейк source_id ASC, remove_dead). `BattleManager` (Node, НЕ autoload — живёт в BattleScene; сигналы round_started/turn_started/action_resolved/battle_ended; действия attack/skill/item/defend/flee; Defend = защиты ×1.5 до начала следующего хода владельца; статусы poison (не убивает — до 1 HP) и burning (убивает) тикают в НАЧАЛЕ раунда до построения очереди; XP ПОЛНАЯ сумма каждому живому; job XP обеим профессиям (по действию — P7); gold = roll на каждого врага; loot — roll loot_table → активному герою, переполнение = потеря + push_warning; hp==0 после победы → 1 «пришёл в себя»).
- **ИИ (блок 3)**: `EnemyAI` — статические функции по ролям: melee → мин. HP переднего ряда (пуст — любой), archer → мин. HP любого ряда, caster → лечение self при HP<40% → сильнейшее заклинание по итоговому урону против мин. защиты к школе (без маны — melee), boss → при HP<30% каст, иначе melee. Тай-брейки по source_id, БЕЗ случайности. **Контракт индексов**: manager передаёт ПОЛНЫЙ player_party (ИИ фильтрует павших сам) — target_idx всегда валиден для _side_living (баг сдвига индексов пойман тестом ai-melee). Ряды партии: `CharacterData.default_row` (0/1; vivien/ervin/kael front, lyra back) + `spells: Array[String]` (lyra: fire_bolt/ice_shard/heal — решение: стартовой книги в мануале нет, изучение — P7).
- **Сцена и UI (блок 4)**: `BattleScene` (Node3D) — свой WorldEnvironment (серо-голубое небо)+солнце, две площадки, камера (0, 7.5, 9) pitch −35° (обе стороны и зазор видны — подобрано по скриншотам), модели-плейсхолдеры: капсулы партии (portrait_color), боксы врагов (model_size/color), Label3D «Имя HP/HP», **разделённые слоты рядов** (front ±1.3/±2.7 z=1.4; back ±0.7/±2.1 z=3.5 — фикс наложения по скриншоту), попап урона — Label3D всплывает+гаснет (Tween), выпад атакующего, **battle_cam_anim** из Settings (Tween к атакующему/мгновенно). `BattleUI` (CanvasLayer layer=50, НЕ в ModalStack): верх — Round N + полоса очереди; право — лог 8 строк; низ — Attack/Skill/Item/Defend/Flee (Skill/Item дизейблятся без заклинаний/расходников); попапы выбора цели/заклинания/предмета; Esc в бою — тогл меню действий (НЕ EscMenu — бой состояние, не окно); экраны Victory (XP/job/gold/loot/level ups) и Defeat (Continue → autosave / New Game). Позиции панелей — прямые пиксели 1280×720 (set_anchors_preset уносил панели за экран — поймано скриншотом).
- **Интеграция (блок 6)**: `LocationScene` — враги теперь `EnemyPlaceholder` (цвет/размер/имя из enemies.json, группа enemies, Label3D «— E: battle»), сигнал enemy_interacted + nearest_enemy/remove_enemy; `WorldRoot`: **интеракция E → враг (единственный способ боя — не auto-proximity)** → мир прячется (visible=false + process off — дешевле пересоздания, решение промпта), HUD/игрок скрыты, мышь VISIBLE, `Game.start_battle` (шина P1), BattleScene.add_child; victory → враг удаляется с карты; flee → остаётся; defeat → Continue → **reload autosave (slot_0), нет autosave → New Game**; после боя HUD/камера/мир восстанавливаются. **Автосейв боем НЕ трогается** (только enter_location — тест playtest). Время в бою стоит. F9-F12/Esc-окна мира в бою недоступны (гейт _battle_active РАНЬШЕ гейта ModalStack).
- **BalanceSimulator (блок 5)**: N симуляций без UI/сцены (Node вне дерева, цикл вручную); «не мутирует Game» — serialize-снапшот до, deserialize между прогонами и после; rng пересеивается base_seed+run·7919 (разные прогоны, воспроизводимость); политика игрока — mage кастует доступное, иначе attack; MAX_TURNS=200 страховка. Таблица format_table → консоль.
- **Тесты (блок 7.1)**: 5 модулей, **+35 кейсов**: test_p6_enemy_data (таблицы 7/4+, loot→items, spells→spells, лор клирика, roundtrip, difficulty, default_row/spells), test_p6_combatant_queue (обёртка статов, difficulty-спавн, клампы урона/лечения/маны, статусы defend/poison/burning, очередь сортировка/тай-брейк/remove_dead), test_p6_formulas (hit clamp, coeff 1.09/0.6, карта типов урона sword→pierce/axe→crush/staff→crush (отклонение от промпта «staff→magic» — среди 7 защит нет «magic»), Ervin14 vs rat средний [230..330] по попаданиям, rat vs Ervin14 → ровно 1, **зеркальный прогноз бросков** (4 seed'а: точное совпадение damage/crit/miss с ручным повтором последовательности rng), магия клирик 44/скелет 1/Lyra 71/heal 113, flee диапазоны, задний ряд −50% (bow без штрафа), defend ×1.5), test_p6_ai (роли, мин. HP, мин. защита, boss 30%, тай-брейк, детерминизм), test_p6_battle (victory flow+Events+награды, синк hp 0→1, flee fail/success, **defeat ослабленного героя vs клирика** (str1/vit1/без оружия — исход детерминирован: рукопашная 27×крит 40 < 70 hp клирика), invalid-действие не съедает ход, зелье в бою (учёт стартовых x3!), тик яда/горения, BalanceSimulator 5 сценариев + восстановление золота).
- **Playtest (блок 7.2)**: `--scenario=p6` на реальном WorldRoot: new_game→замок→autosave→**E у крысы → бой (LocationScene скрыта, HUD скрыт, НЕ через ModalStack) → Attack×N → victory (gold/xp) → экран победы → Continue → возврат в замок, крыса удалена, autosave НЕ перезаписан** → второй бой → **Esc = меню боя (не EscMenu), тогл панели** → Flee (успех/провал оба валидны) → **defeat ослабленной партии → экран поражения → Continue → autosave перезагружен, партия из сейва**. **4/4 GREEN**. Кнопки жмутся через те же обработчики, что клики (мышь в headless не симулируется — задокументировано в TESTING.md).
- **Скриншоты (блок 7.3)**: +7 боевых (20_battle_start — обе стороны/очередь/меню, 21_battle_target — попап «Gray Wolf (45/45)», 22_battle_action — попап урона над врагом, 23_battle_victory — XP/job/gold/loot, 24_battle_defeat — экран поражения с логом боя, 25_battle_formation — 2 ряда 3+1, 26_battle_caster — клирик кастует, лог defend-раунда). Всего 24 PNG, все «осмысленные» по self-check. Ракурс камеры и слоты выверены ПО скриншотам (наложение моделей/панелей — два визуальных бага пойманы этой петлёй).
- **check_p6.py (блок 7.4)** — 67 проверок: gdparse; enemies.json (7 записей, роли, защиты ⊂ 7 типов, loot→items.json, spells→spells.json, gold max≥min, лор клирика); spells.json (школы, mana/power>0, heal self); файлы боя существуют; BattleScene (Environment/Light/Camera/BattleUI/Label3D/Tween, **НЕ использует ModalStack**, Esc set_input_as_handled); BattleUI (5 кнопок, попапы, end-экран); WorldRoot (гейт _battle_active РАНЬШЕ ModalStack, start/finish, remove_enemy, боевая секция не пишет сейвы); **зеркало формул** (hit 4 точки, coeff 1.09, Ervin14/rat диапазон, rat→1, магия 44/1, difficulty 14/20/26/58); EnemyAI (foes_all контракт, роли, тай-брейк); BalanceSimulator (снапшот, MAX_TURNS); раннеры (5 модулей, сценарий p6, 7 скриншотов); зеркало check_rand (комментарии не считаются); characters.json (default_row, lyra back+spells).

## Найдено и исправлено в P6 (реальный Godot / скриншоты)

1. **`bool(String)` — несуществующий конструктор**: result["invalid"] хранит СТРОКУ-причину, `bool(result.get("invalid", false))` крэшил «Nonexistent 'bool' constructor» — action_resolved не приходил. Фикс: `result.has("invalid")` (3 места).
2. **ИИ получал список ЖИВЫХ — индексы сдвигались**: target_idx считался в списке живых, а manager искал в полной партии → промах таргетинга при наличии мёртвых. Фикс: manager передаёт ПОЛНУЮ партию, ИИ фильтрует сам (тест ai: front пуст → задний ряд).
3. **Модели врагов не спавнились**: _spawn_models() вызывался ДО manager.start_battle() — manager.enemies был пуст (волка нет на платформе — скриншот 20 первого прогона). Фикс: спавн после start_battle.
4. **Наложение слотов рядов**: 3-й front-боец (kael) и 1-й back (lyra) получали ОДИН слот player_positions[2] — модели слипались (скриншот). Фикс: раздельные массивы front/back слотов + staggering back-ряда.
5. **set_anchors_preset уносил панели за экран**: anchors 0.5 + position → offset от точки якоря → «Round 1» у правого края, меню действий за нижней границей (скриншот 20). Фикс: прямые пиксельные позиции.
6. **Крит-ваншот ломал defeat-сценарий**: слабый герой (str 1) с sword_rusty (coeff 1.09) критовал 74 ≥ 70 hp клирика → VICTORY вместо defeat (BlackBox). Фикс: unequip_to_inventory("weapon") — рукопашная 27 (крит 40) < 70 → defeat гарантирован при любых бросках.
7. **«Ervin hits for 55» загадка**: в скриншот-прогоне Ervin оставался LVL 14 после _shot_stats → «слабый» герой имел melee 98/hp 51 (цифры не сходились с расчётом lvl 1). Не баг — особенность потока скриншотов; defeat всё равно корректен (rounds=2). Урок: фиксации состояния между сценариями.
8. **battle_ended приходил ДО action_resolved** → end-экран показывался немедленно и ПЕРЕКРЫВАЛ попап урона добивающего удара (скрин 22 первого прогона — сразу Victory). Фикс: _pending_end + показ в _on_action_resolved ПОСЛЕ анимации; _busy=true на время анимации (заодно блокирует ввод); конец БЕЗ действия (яд в начале раунда) — показ через кадр, если _busy false.
9. **result["target"] не заполнялся для атак/кастов** → попап урона и выпад не находили модель ([POPUP] не печатался ни разу за прогон — диагностический print). Фикс: result["target"] = target.display_name в attack/skill-ветках.
10. **Попап и кадр отрисовки**: попап создаётся в кадре N, рендерится в N+1 — снимок «сразу» ловил кадр без попапа. Фикс: ровно 1 await-кадр перед shot (при llvmpipe ~0.1 c/кадр — середина анимации).
11. **mouse_mode не наблюдаем в headless** (stub DisplayServer всегда 0): ассерты «мышь видима/захвачена» заменены на наблюдаемые (HUD/игрок скрыты-видны); ручная приёмка — UNVERIFIED_API Р6.
12. **MenuTitle через get_node("MenuTitle")** — узел лежал в VBox внутри панели → Node not found. Фикс: прямая ссылка _menu_title.

## Решения P6 (по требованию промпта «зафиксировать»)

1. **Модель ходов**: РАУНДОВАЯ (все ходят по разу, новая очередь каждый раунд; в мануале стр. 14 точной модели нет — стандартная turn-based). remove_dead в очереди; павшие остаются в списках (нужны для loot/xp).
2. **hit_chance**: 0.75 + (dexA−dexD)·0.01, clamp [0.5..0.95]; промах = 0 урона; магия не промахивается.
3. **physical_damage**: max(1, round(melee·coeff − def + rng±10%·base)) — минимум 1 («нет бессмертных»); **staff → crush** (промпт предлагал «magic» — такого типа среди 7 защит нет); рукопашная игрока 0.6, у врагов melee_power = атака (coeff 1.0).
4. **weapon_coeff**: 1.0 + (min+max)/100 (sword_rusty → 1.09).
5. **Задний ряд**: не-bow/staff оружием — штраф −50% (вместо полного запрета — промпт допускал оба); bow/staff и магия — без штрафа.
6. **HP после победы**: сохраняется как есть; hp==0 → 1 («пришёл в себя»); mp не восстанавливается (мануал: rest — лагерь).
7. **Поражение**: экран Defeat → Continue → reload последнего autosave (slot_0); нет autosave → New Game. Character.hp остаётся 0 до перезагрузки.
8. **XP раздача**: ПОЛНАЯ сумма каждому живому члену партии (поровну — несправедливо к соло-прототипу). Job XP: сумма job_xp_reward врагов обеим профессиям всем живым (по действию — P7, manual p.13).
9. **Loot при переполнении**: ПОТЕРЯ + push_warning + lost_loot в rewards (решение промпта; «общий рюкзак» — P7+).
10. **Flee**: roll 0.5 + (dex − max_enemy_dex)·0.02 clamp [0.25..0.95]; успех → battle_ended("flee") → возврат (враг остаётся); провал → ход врагов.
11. **BattleScene ↔ LocationScene**: visible=false + process/physics off (дешевле пересоздания — рекомендация промпта); возврат — восстановление.
12. **Defend**: защиты ×1.5 (оба типа урона) до начала следующего хода защищающегося.
13. **Формация в бою**: из CharacterData.default_row (новое поле characters.json); ALT+F в бою — deferred (TODO P9, manual стр. 8 упоминает).
14. **Камера боя**: Settings.battle_cam_anim — Tween к атакующему и обратно; false — мгновенно.
15. **Визуал урона**: Label3D над моделью (всплывает 1.3 м, гаснет 0.7 с) + лог-строка в UI.
16. **Ходы врагов**: автоматически с задержкой 0.6 с (читаемость); ИИ врага БЕЗ случайности (роли + тай-брейки).
17. **Магия**: spell.power — АБСОЛЮТНЫЙ урон × множитель кастера (magic·0.01+1): клирик (45) → ×1.45, Lyra 14 (182) → ×2.82. Прямой вариант «magic·power/100» давал клирику 13 урона — отклонение зафиксировано в BattleFormulas и BALANCE.md.
18. **Статусы P6**: poisoned (тик в начале раунда, не убивает — до 1 HP) и burning (тик, убивает); источник — fire_bolt (burning 30%); poison-источник — заготовка P7 (курсив в enemies.json описании rat).
19. **Esc в бою** — тогл меню действий боя; EscMenu/Esc-иерархия мира недоступна (гейт _battle_active).
20. **Сейв посреди боя**: невозможен по UI (Esc открывает меню боя, F10/F12 гейтятся) — автосейв только на enter_location.

## Технический долг (учёт, P6)

- **Калибровка урона vs HP врагов**: при формулах промпта Ervin LVL 1 (melee ~155, ×1.09) ваншотит всё до bear (120 hp → 2 удара), а враги наносят 1 урона по герою с def 70+ — все win rates BalanceSimulator = 100% (5 сценариев, таблица в тесте). Это НЕ отклонение от промпта (формулы и таблицы врагов — из промпта), но P9 обязан перебалансировать: HP врагов ×5–10 ИЛИ_damage/5, по таблицам BalanceSimulator.
- **Персистентность убитых врагов**: враги респавнятся при повторном входе в локацию (locations.json) — world_flags для убитых — P8.
- **ALT+F (формация) в бою** — deferred (кнопки/перестановка — P9).
- **Статус-источники**: poison нигде не применяется врагами на P6 (заготовка в системе); fire_bolt burning 30% — единственный источник.
- **HUD-текст подсказок** (перекрывается с компасом — из приёмки P5) — не тронут (P9 по промпту).
- **P4-тестовые предметы в castle** (Bread x3, Minor healing potion, Iron dagger) — не тронуты (P9/приёмка).

## Что НЕ сделано (план)

- P7: магия вне боя (книга заклинаний/каст лечения из мира), алхимия (рецепты), торговля (NPC-торговцы), временные баффы зелий (fire_resist_potion уже имеет тег).
- P8: квесты, диалоги-ветвления, персистентность убитых врагов, story-unlock локаций.
- P9: полировка, баланс по BalanceSimulator (см. техдолг), ALT+F в бою, HUD-текст, debounce Settings.

## UNVERIFIED_API (изменения P6)

- **Р6 (новый): mouse_mode в бою** — Input.mouse_mode в headless всегда 0 (stub DisplayServer): переключение VISIBLE↔CAPTURED не наблюдаемо автотестом; проверить руками (бой: курсор виден; после боя: захвачен). Код-путь: WorldRoot.start_battle_for_enemy/_on_battle_finished.
- **Р7 (новый): battle_cam_anim** — Settings.battle_cam_anim=true → Tween камеры; в headless камера не верифицируется попиксельно; проверить руками (выключить в Options → камера мгновенная).
- Р2 (LMB drag) / Р4 (шапка) / Р5 (edge scroll в CAPTURED) — без изменений с P4.5/P5.

## Следующее по плану (P7)

- Магия вне боя (книга/каст лечения), алхимия (recipe_ingredient_of уже в items.json), торговля. BattleManager/BattleCombatant готовы к P7-расширениям (статусы, баффы, новые заклинания через spells.json без правок кода).

---

# STATUS — этап P5 (архив: локации, день/ночь, карты, NPC, животные, автосейв) · 2026-12-29

## Что сделано (P5)

- **BLOCK 0 — бары HP/Mana (из приёмки P4.6)**: пиксельный замер 03_stats.png/02_world.png (scripts/measure_bars.py) показал — заливки БЫЛИ пропорциональны (Health 180px=100% своего бара, Food 135px=65% своего), но (1) бары имели разную ширину: подписи-значения («183/183» vs «65%») сдвигали правый край каждого бара — полный HP выглядел «~70%» при сравнении с XP-баром; (2) дефолтный **ProgressBar.step=0.01 квантовал ratio 100/183=0.5464 → 0.55** (поймано тестом). Фикс: `step=0` в StatsWindow+PartyHUD (непрерывные бары) + фиксированная ширина столбца значений 64px (все бары XP/Health/Mana/Food/Water — одинаковая ширина и правая граница). Семантика ratio (max_value=1.0 всегда) сохранена ВМЕСТО промпт-варианта max_value=max_hp: единая семантика с Food/Water-процентами, без пересчёта max_value на каждом equip (решение задокументировано в test_stats_ui и коде). 5 тестов test_stats_ui: полный HP = 1.0, урон 100/183 → ratio, смена героя, equip plate_armor (+2 vit) → max_hp вырос, геометрия. 03_stats.png переснят.
- **Локации (блок 1–2)**: `LocationData` (Resource, from_dict/to_dict), `data/locations.json` — castle (33 landmarks: стены с воротами, 2 башни, донжон+крыша, 3 знамени, 6 фонарей, 6 деревьев, трава-границы; spawn; exit «Forest ->»; 2 NPC; 2 крысы-врага; курицы/собака/мыши; ground_items = P4-набор) и forest (24 landmarks: 14 деревьев, 2 тропы, ручей, 4 камня; отшельник; 4 волка; змеи/бабочки). `CastleBuilder`/`ForestBuilder` — статические строители из landmarks (стены/пол/донжон с коллизией, фонари → OmniLight3D + группа lamps); `LocationScene` — среда+геометрия+exits (Area3D+Label3D)+NPC+враги-заглушки+животные+предметы, сигналы exit_triggered/npc_interacted/animal_interacted, запросы nearest_*. `LocationManager` — autoload №6 (…ModalStack→**LocationManager**→BlackBox…): enter_location строит сцену в parent, ставит Game.current_location, синхронизирует unlocked, advance_time(10) ТОЛЬКО на реальный переход, Events.location_changed, BlackBox location.enter, автосейв при `not is_from_load`; unlock_location пишет в world_flags.
- **Game.gd (P5)**: world_flags["unlocked_locations"] (обе открыты на P5 — решение для тестирования; story-unlock — P8), `_loading_from_save` (ставится в deserialize, гасится в enter_location — автосейв не срабатывает на load), advance_time уважает time_locked (подземелья будущего), sync_from_flags в new_game/deserialize. **БАГ пойман тестом фикстур**: serialize() вызывал LocationManager.serialize_state() и ЗАТИРАЛ world_flags списком manager'а (в генераторе фикстур список пуст) → serialize_state убран из serialize, unlock_location пишет флаги сам.
- **День/ночь (блок 3)**: `DayNight` — ЧИСТЫЕ функции (is_night_time по аргументу; **первая версия читала Game.is_night() — поймано тестом формул**, формулы зависели от глобального времени): t=минуты/1440; day_p=(t−0.25)/0.5; солнце −10°..−80° по sin(π·day_p); energy 0.6→1.0→0.15; цвета рассвет/полдень/ночь; ambient 0.3..1.0; фонари с 19:00. Тайм-скейл: **TIME_SCALE_SECONDS_PER_GAME_MINUTE=1.0** в WorldRoot (1 игровая минута = 1 реальная секунда; 06:00→19:00 = 13 минут реала), время стоит при открытых модалках; **F12 «+1 час»** (debug_add_hour, не в мануале — QA).
- **Карты (блок 4)**: `Compass` (layer 2, правый верх, N/E/S/W по heading=−yaw; heading()/marker_offset() — тестируемые; yaw=+90° → N справа — тест), `LocalMapWindow` (Alt+M, layer 40, ModalStack) — **2D-схема на Control._draw по landmarks** (решение против SubViewport-ортокамеры: детерминизм, gui_input, риск чёрного кадра под GL — задокументировано), треугольник игрока, точки животных, тумблер Traders/Persons, заметки ЛКМ→LineEdit-попап→`world_flags["local_map_notes"][location_id]` (едут с сейвом — тест roundtrip), Esc/Alt+M закрывает (гейт top()==self), `WorldMapWindow` (Alt+W, layer 40) — обе локации по map_position, жёлтая руна-звезда текущей, серые закрытые, tooltip при наведении, **клик — информация без телепорта** (переход только через exit — решение P5, как в оригинале).
- **NPC/животные (блок 5)**: `NPC.gd` — статичные (решение P5), капсула+Label3D, interact_radius 2.5, группа npcs; `DialogueWindow` (layer 41, ModalStack) — имя + текст из `data/dialogues.json` (greeting_guard/trader/hermit; fallback при неизвестном id), Esc/Close; `Animal.gd` — 6 типов SE (мануал p.4): курица/собака/мышь/крыса/змея/бабочка, блуждание вокруг home: решение раз в 1–3 сек через **Game.rng** (два прогона seed 12345 → совпадают — тест), разворот к дому на границе радиуса, бабочка — круговой полёт (без RNG в _process); interact с животным — подсказка + BlackBox, БЕЗ UI (атмосфера). Интеракция E (WorldRoot._try_interact): NPC → диалог → выход → GroundItem (P4) → животное.
- **WorldRoot (блок 2.3)** — преемник **TestBoot (удалён)**: игрок+камера+движение+edge scroll+footsteps и ВСЕ окна остаются в WorldRoot (ЕДИНАЯ точка _unhandled_input — дисциплина Esc-иерархии P3/P4 не тронута: гейт is_any_open() до pause), геометрия/интерактаблы — в LocationScene (scene.player назначает WorldRoot, спавн по location_changed); LocalMap/WorldMap/Dialogue открываются как модалки; F10/F11 → **слот 2** (промпт P5) + перестройка мира enter_location(current, true); Minors: RMB-меню инвентаря привязано к ЯЧЕЙКЕ (anchor = global rect кнопки — фикс «offset ~100px» приёмки P4.6), «Sword, rusty»→«Rusty sword», Split half x3 = **1+2** (floor(n/2) откладывается — задокументировано).
- **PlaytestRunner (блок 7.2)**: `tests/PlaytestRunner.tscn + --scenario=p5` — полный флоу на РЕАЛЬНОМ WorldRoot с вводом InputEventAction через `Input.parse_input_event` (путь доказан P4.5): new_game → замок+autosave → E у стражника → диалог → Esc → E у выхода → лес (+autosave) → Alt+M → Esc → Alt+W → Esc → F12×13 → ночь+фонари (возврат в замок) → животное → save/load roundtrip. **8/8 GREEN**.
- **Скриншоты (блок 7.3)**: ScreenshotRunner расширен до 17 сценариев (01_menu…08_options прежние + 10_castle_day, 11_castle_night — фонари горят, 12_forest, 13_compass — N смещён поворотом, 14_local_map с заметкой, 15_world_map с руной, 16_npc_dialogue, 17_animals); 06_rmb_menu переснят у ячейки (verify-фикс приёмки).
- **Документация**: `docs/TRACEABILITY.md` (новый) — матрица мануал→реализация→тест по стр. 4/6/7/8/9/10–11/12–13 (done/partial/deferred/TODO); STATUS/PROJECT_MAP/ACCEPTANCE/CHANGELOG/ANTI_PATTERNS обновлены; TESTING.md + PlaytestRunner/regen-fixtures.
- **check_p5.py (блок 9.2)** — 93 проверки: gdparse 63 файла; locations.json (exits/dialogues/items/animals SE/map_position/builders/time_locked/фонари 6-8/деревья 10-15); autoload-порядок; ModalStack-дисциплина трёх новых окон (push/top-гейт/set_input_as_handled); WorldRoot (гейт до pause, F10/F11 слот 2, F12, цепочка интеракции, TestBoot удалён); зеркальные формулы DayNight (4 точки времени); Animal через Game.rng; автосейв-гейт + _loading_from_save; BLOCK 0 (step=0, 64px, тест есть); Rusty sword; RMB-anchor; TRACEABILITY/docs.
- **check_rand.py обновлён**: lookbehind `(?<![.\w])` — методы Game.rng.* (Animal) не считаются нарушением; строки-комментарии пропускаются.

## Найдено и исправлено в P5 (реальный Godot)

1. **`npc.rotation_y` не существует** (unsafe property access — warning при компиляции, runtime-крах «Invalid assignment»): Node3D не имеет сокращения rotation_y → `npc.rotation = Vector3(0, yaw, 0)`. NPC не спавнились — playtest поймал.
2. **ProgressBar.step=0.01 квантовал ratio**: 100/183 → 0.55 (не 0.5464) — тест BLOCK 0. Фикс step=0.
3. **LocationManager.serialize_state() затирал world_flags**: список manager'а (пустой в контексте генератора) записывался поверх флагов new_game → фикстуры потеряли unlocked_locations. Тест фикстур 78/78 не пропустил. Фикс: sync_from_flags() в new_game/deserialize; serialize() НЕ трогает флаги.
4. **DayNight читал Game.is_night()**: формулы зависели от глобального времени (тест «23:00 → 0.15» падал при времени игры 06:00). Фикс: is_night_time(minutes) — чистая функция.
5. **Кэш class_name без --import**: новые class_name (LocationData/LocationScene/…) не видны движку до `--import` (Parse Error «Identifier not declared») — прогон TestRunner зависал. Зафиксировано: после добавления class_name-файлов — `godot --headless --import --path .`.
6. **enter_location двигал время и на load**: время сейва + 10 минут — playtest «время восстановлено» поймал. Фикс: advance_time(10) только при not is_from_load.
7. **CollisionShape3D под обычным Node3D — коллизия НЕ работает** (главный баг P5): строители клали shape в Node3D-holder, у пола/стен не было тела — игрок проваливался под карту (y=-48), мир из глаз игрока «пустой». Headless-тесты это НЕ видят (нет требования стоять на полу) — поймано ТОЛЬКО скриншотной петлёй (главный аргумент за визуальные доказательства). Фикс: StaticBody3D в _add_box/_add_cylinder/_add_flat + РЕГРЕССИЯ-тест «игрок приземляется на пол» в test_p5_locations (физика работает и в headless).
8. **Рассвет был «почти чёрным»**: солнце -10° над горизонтом — скользящий свет (N·L≈0) + ambient 0.33 → замок неразличим (скриншоты 02/10/11 первого прогона). Фикс: рассвет -20°, energy 0.8, ambient-кривая 0.35+0.65·sin (рассвет ~0.545). Формулы/тесты/check_p5-зеркало синхронизированы.

## UNVERIFIED_API (изменения P5)

- **Новые знания 4.7.2**: (а) `rotation_y` — не свойство Node3D (только через rotation.y/rotation=Vector3) — небезопасный доступ = warning компиляции + runtime-крах; (б) `Range.step` по умолчанию 0.01 квантует value (неожиданно для ratio-баров); (в) кэш глобальных class_name обновляется только `--import` — headless-прогоны после добавления классов требуют импорта; (г) `Input.parse_input_event` с `InputEventAction` надёжно доставляется в headless (повторение вывода P4.5 на playtest-масштабе).
- **Р1/Р3** — расширена аргументация: LocalMap нарисован 2D (без SubViewport), castle/forest/NPC/животные — реальные пиксели в скриншотах 10–17 (Label3D читаем: имена NPC, «Forest ->», «Battle in P6»). Финальное слово — Forward+ приёмка пользователя.
- **Р5 (edge scroll)** — план остался: видимый курсор в мире; при CAPTURED позиция мыши «застывает» (UNVERIFIED с P3).
- **Р2 (drag-вращение превью), Р4 (шапка инвентаря)** — без изменений, ручная приёмка.

## Решения P5 (по требованию промпта «зафиксировать»)

1. **Тайм-скейл**: K = 1.0 сек реала на 1 игровую минуту (06:00→19:00 за 13 реальных минут); константа TIME_SCALE_SECONDS_PER_GAME_MINUTE в WorldRoot; пауза времени при ModalStack.is_any_open(); F12 = +60 минут (QA-кнопка).
2. **Player/UI/Esc** — в WorldRoot; геометрия/interactables — в LocationScene; ввод ОДИН (WorldRoot._unhandled_input), LocationScene даёт запросы nearest_* и сигналы. LocationManager.connect(exit_triggered) — переходы.
3. **Автосейв** — на КАЖДЫЙ enter_location с is_from_load=false (включая возврат: «every time you appear in a new location» — мануал p.7); при загрузке — никогда (анти-цикл); +10 минут — только на реальный переход.
4. **Local Map** — 2D-схема Control._draw (не SubViewport-ortho): без пересборки 3D, обычный gui_input для заметок, меньше риска под GL/Xvfb; 3D-миникарта — полировка P9 при необходимости.
5. **World Map** — клик по локации = информация (tooltip), БЕЗ телепорта; переходы только через выходы в мире (как в оригинале); жёлтая руна = текущая локация.
6. **Split half x3 = 1+2** (floor(n/2) откладывается в новый стак) — задокументировано в TRACEABILITY.
7. **RMB-меню** — привязка к ячейке (global rect + центр ширины), не к «застывшему» курсору; verify — переснятый 06_rmb_menu.png.
8. **«Sword, rusty» → «Rusty sword»** в items.json.
9. **TestBoot.gd удалён** (не переименован): WorldRoot.gd написан заново с той же механикой (гейты/окна/слоты сохранены); check_p1/p3/p4 и тесты обновлены на новый путь; MODE-ссылки в PROJECT_MAP/TESTING обновлены.
10. **Enemies на P5** — заглушки по locations.json (id/count/positions, бокс + Label3D «Battle in P6»); таблицы enemies.json нет до P6; крысы в замке и волки в лесу — «враги», змеи/бабочки — животные-атмосфера.

## Технический долг (учёт, P5)

- Settings.set_value debounce — P9 (переносится).
- edge scroll при CAPTURED — Р5, видимый курсор — P9-полировка управления.
- Деревья/камни леса без коллизии (проходимые плейсхолдеры) — пересмотреть при P6 (враги-волки в лесу).
- Items на земле не персистентны между входами (спавн из locations.json каждый вход) — персистентность земли: P6/P7 при луте.
- Пересмотрить шаг ProgressBar в боевых барах P6 (там step уместен — целые значения).
- LocalMap: tooltip заметок при наведении — упрощён до подписи рядом с точкой (полировка P9).

## Что НЕ сделано (план)

- P6: бой (BattleScene, очередь ходов, ИИ, 7 защит, крит 15%×1.50, формация 2 ряда, Easy/Normal/Hard, balance_sim), враги из заглушек, стрелковое.
- P7: магия/алхимия/торговля/мастера; P8: квесты/диалоги-ветвления/Journal/Quests UI, story-unlock локаций; P9: интро/полировка/debounce/edge-scroll-полировка/ввод числа Split.

## Что сделано (P4.6)

- **Блок 1 — Детерминизм**: `Game.rng` (единственный источник случайности в геймплее), `new_game(seed: int = -1)` — seed >= 0 детерминирован, seed < 0 — CLI `--seed=N` (после `--`, `OS.get_cmdline_user_args()`), иначе randomize; `_seed_applied` пишется в сейв. **rng_state сериализуется СТРОКОЙ** (`str(rng.state)` — uint64 в JSON-number теряет точность > 2^53), deserialize восстанавливает состояние; старый сейв без rng_state — warning + randomize (не падает). Правило «никаких randf()/randomize() вне Game.gd и tests/» закреплено зеркалом **check_rand.py** (сейчас 0 нарушений). Тесты: одинаковый seed → одинаковая последовательность, разные seed → разные, save→load → следующий randf == 4-й элемент эталона (состояние, а не пересев), CLI `--seed=777` два прогона → **first_randf = 0.154416725039 в обоих**.
- **Блок 2 — Скриншоты**: `tests/ScreenshotRunner.tscn` + `ScreenshotRunner.gd` (отдельная сцена — не смешивает ассерты со скриншотами). **Реальный рендер работает в песочнице**: Xvfb + `--rendering-method gl_compatibility` → Mesa llvmpipe (OpenGL 4.5) даёт настоящие пиксели. **9 скриншотов** (8 сценариев + SubViewport-превью), самопроверка кадра `_report_pixels` (уникальные квантованные цвета): все 9 «осмысленные» (10–43 цвета); скопированы в `download/screenshots_p4.6/`. 03_stats — **визуальное золотое доказательство калибровки**: Ervin lvl 14 с цифрами мануала (HP 183/183, Melee 256, Crit 15%×1.50, Pierce/Crush 298, Food 65/Water 88, Apprentice/Adept) — база приёмки P6. Label3D «Iron dagger» читается на фоне мира (аргумент для Р3). SubViewport-превью НЕ чёрное: видна капсула-плейсхолдер с боксами снаряжения (аргумент для Р1).
- **Блок 3 — BlackBox**: новый autoload (порядок …ModalStack→**BlackBox**→SaveSystem…), `user://blackbox.log`, формат `[HH:MM:SS.mmm] event k1=v1 …` (реальное время, мс из unix-времени), кольцевой буфер MAX_LINES=500 (память И файл: при переполнении файл перезаписывается из буфера), append на каждый вызов (журнал выживает краш; при бое >1000 вызовов/с — перевести на буфер, точка одна — flush(), решение задокументировано), flush() принудительно на save/load, ротация blackbox.log → blackbox.log.1 при >1 МБ на старте (один резервный файл), Vector3 → "x/y/z" без пробелов. **17 точек интеграции**: game.new_game/gold.add/time.day_change/party.set_active, save/load/delete, equip/unequip/inv.add/inv.drop/item.use, modal.push/modal.pop, escm.open/escm.close, ground.pickup/ground.drop. Никаких Events-сигналов (без циклов/нагрузки). dump_tail(n) для баг-репортов P5+.
- **Блок 4 — Golden saves**: `tests/FixtureTool.gd` — фикстуры в РОВНО формате save_slot (решение задокументировано): `fixture_start` (new_game 12345), `fixture_ervin_14` (lvl 14, 30/10/18/45/21, Apprentice/Adept, food 65/water 88), `fixture_mid_inventory` (Load 26.0/65), `fixture_p4_complete` (все типы предметов + артефакты в обоих слотах), `fixture_old_p1_save` (id/level/hp/mp + без rng_state — тест обеих ветвей миграции). `load_fixture` == «JSON → Game.deserialize без FileAccess на user://» (консистентно с реальными сейвами); `generate_all(write_to_disk)` — детерминированная перегенерация (seed 12345, без randf()), in-memory режим для теста (не мутирует репо); тест: две генерации идентичны, коммит == генератору, Ervin-цифры ±10%, Load 26.0 в [25;28], миграция P1 без падения.
- **docs/ANTI_PATTERNS.md** (новый): 10 классических багов RPG с «плохо/хорошо» из практики P1–P4.6 (quest softlock, item loss, миграция, re-subscription, ModalStack leak, phantom inventory, stale UI, RNG рассинхрон, Variant-типизация, молчаливый провал ресурса). Чек-лист приёмки P5+.
- Документация: TESTING.md (+Determinism/Screenshots/BlackBox/Fixtures), PROJECT_MAP.md, ACCEPTANCE.md (раздел P4.6), CHANGELOG.md. check_p1: autoload-список + BlackBox → **60/60**.

## Найдено и исправлено в P4.6 (реальный Godot)

1. **`String(int)` не существует в 4.7.2**: `String(rng.state)` в Game.serialize — Parse Error «No constructor of String matches String(int)» → autoload Game не загружался. Фикс: `str(rng.state)` (глобальная функция; внутри Game нет затенения). gdtoolkit молчал.
2. **`FileAccess.open(WRITE)` не создаёт каталог**: фикстуры писались в несуществующий `res://tests/fixtures/` — записи молча проваливались (open → null), тесты грузили пустоту. Фикс: `DirAccess.make_dir_recursive_absolute` в `_write_fixture` + .gitkeep. Занесено в ANTI_PATTERNS #10.
3. **Файл BlackBox рос без ограничения**: кольцо 500 было только в памяти, append на диске писал все 600 строк. Фикс: на переполнении кольца файл перезаписывается из буфера (≤ MAX_LINES строк).
4. **`\s` в GDScript-строке — невалидный escape** (Parse Error): RegEx-паттерн с `\s` в обычной строке — нужен `"\\s"`. Поймано скан-компиляцией.
5. **Сломанный тестовый модуль зависал прогон**: `script.new()` на GDScript с parse error бросает runtime-ошибку и рвёт корутину раннера → quit не вызывался, timeout. Фикс: проверка `can_instantiate()` перед `.new()` в цикле MODULES (тот же приём, что в скан-компиляции).
6. **JSON-сравнение фикстур**: `JSON.parse_string` превращает все числа в float (100 → 100.0), повторный stringify разошёлся с in-memory генерацией. Фикс: сравнение на уровне текста с regex-нормализацией timestamp.
7. **`GDScript.new()` снова**: `var menu := (...).new()` в ScreenshotRunner — INFERENCE_ON_VARIANT (warning-as-error). Фикс: `var menu: Node = ...` (тот же класс ловушки, что P4.5).

## UNVERIFIED_API (изменения P4.6)

- **Новое знание headless 4.7.2**: `get_viewport().get_texture().get_image()` в `--headless` возвращает **null** (не чёрный PNG) — задокументировано в ScreenshotRunner/TESTING; не влияет на игру (headless — только тестовый режим).
- **Р1 (картинка превью)** — появилась АВТОМАТИЧЕСКАЯ аргументация: под Xvfb+GL SubViewport рендерит не чёрный кадр, на `04_inventory_preview.png` видна капсула-плейсхолдер с боксами снаряжения (модель, а не тестовый мир). Финальное слово остаётся за ручной приёмкой на движке пользователя ( Forward+ vs gl_compatibility).
- **Р3 (Label3D)** — аргумент: «Iron dagger» читаем на 02_world.png. Приёмка не меняется.
- **Р5 (edge scroll)** — без изменений: план P5 (видимый курсор).
- Р2 (drag-вращение), Р4 (прыжок шапки) — без изменений, ручная приёмка.
- `xvfb-run -a` в песочнице требует xauth (отсутствует) — рабочая альтернатива: ручной `Xvfb :99` + DISPLAY (зафиксировано в TESTING.md).

## Что сделано (P4.5)

- **Движок в песочнице**: скачан официальный **Godot 4.7.2-stable (official.ed1daf0bf)** — точное совпадение с движком пользователя; бинарник в `vendor/godot/` ВНЕ проекта (не в res://, не в git, не в архиве), symlink `godot`; `vendor/` добавлен в .gitignore. Подробности и команды — **docs/TESTING.md**.
- **Smoke**: `godot --headless --import` и `godot --headless --quit-after 60 res://scenes/Main.tscn` — **0 errors, 0 warnings**.
- **Скан-компиляция всех 38 .gd реальным движком** (scripts + tests) — 0 сломанных; ResourceLoader-скан дополнен `can_instantiate()` (load() может вернуть ресурс даже при parse error — поймано на собственном тесте).
- **Тестовый фреймворк без плагинов** (GUT запрещён правилом): `tests/TestRunner.gd` + `tests/TestRunner.tscn` (единственная тестовая сцена — решение этапа: в режиме `--script` автозагрузки НЕ создаются, проверено зондом) + `tests/Assert.gd` + 9 модулей. **Итог: 39/39 PASS, exit 0, полный прогон ~0.6 c.**
- Замены зеркал реальными тестами: калибровка Ervin lvl 14 полным конвейером (test_stats_formula, ±1%), Inventory/Equipment (test_inventory/test_equipment — те же числа, что в check_p4, но через настоящие классы), save/load roundtrip + миграция (test_save_load), время/ночь (test_time), settings-файл (test_settings), ModalStack (test_modal_stack), items.json/characters.json (test_items_data).
- **Иерархия Esc проверена на РЕАЛЬНЫХ окнах** (test_esc_hierarchy): EscMenu→Options→EscMenu, Stats→Equipment/Preview→Esc→возврат, инвентарь+гейт мира; синтетический ввод через `InputEventAction`; **probe доказал: реальный `Input.parse_input_event` доставляется в headless** — Esc из движка закрыл EscMenu.
- Pickup/drop на живом мире: teleport игрока к iron_dagger → подбор (GroundItem исчез, в сумке +1), drop → GroundItem перед игроком с Label3D и item_id/count.
- check_p1 обновлён: разрешены тестовые сцены `tests/*.tscn` (исключение P4.5, коммент в зеркале). Регрессия: **check_p1 53/53, check_p2 81/81, check_p3 38/38, check_p4 134/134**.

## Найдено и исправлено в P4.5 (реальный Godot, не gdtoolkit)

1. **`ModalStack.gd:45` — INFERENCE_ON_VARIANT как ОШИБКА**: `var top := _stack.pop_back()` — `pop_back()` статически возвращает Variant; в 4.7.2 этот warning по умолчанию трактуется как error → **autoload ModalStack не компилировался** («Failed to create an autoload»). Фикс: явный тип `var top: Node = _stack.pop_back()`. gdtoolkit это молчал — главный аргумент за движок-прогон.
2. **`TestBoot.gd:216` — то же**: `var party_hud := (load(...) as GDScript).new()` → `GDScript.new()` возвращает Variant. Фикс: `var party_hud: Node = ...`.
3. **`TestBoot.gd:339` — то же**: `var ground_item := (...).new()` → фикс через явное приведение `as GroundItem` (статическая типизация + контроль spawn_at).
4. **Вывод**: после фиксов 27/27 скриптов проекта компилируются движком без единого warning-as-error; все 5 уникальных срабатываний (3 места) закрыты.

## UNVERIFIED_API (состояние после P4.5)

### Закрыто автотестами в P4.5

| Бывший # | Что проверено | Тест |
|---|---|---|
| P4-1 (API-часть) | SubViewport превью: `own_world_3d=true`, `get_texture() != null`, камера на месте — API работает в headless | test_esc_hierarchy: «inventory: … SubViewport API (#1)» |
| P4-3 | RMB-панель при `get_mouse_position()==(0,0)` clamp-ится в экран (≥4,4 и внутри 1280×720) — не уезжает | test_esc_hierarchy: «RMB-панель у курсора с clamp (#3)» |
| P4-5 | Порядок Esc на CanvasLayer-ребёнке: Stats→Equipment поверх→Esc→Stats→Esc; + РЕАЛЬНЫЙ dispatch Esc закрыл EscMenu | test_esc_hierarchy: nesting-кейсы + probe |
| P4-6 | `rebuild` ×2 не задваивает геометрию (капсула + боксы надетого; после повторного и rebuild(null) — стабильно) | test_esc_hierarchy: «rebuild x2 не задвоивает (#6)» |
| P4-7 | Старый сейв без inventory/equipment: не падает, дефолты (пустая сумка + стартовое); в логе РОВНО одна warning-строка на персонажа | test_save_load: миграция PASS; лог прогона: 4 строки на 4 героев |
| P4-4 (наличие) | У GroundItem есть Label3D с непустым текстом; spawn_at/item_id/count корректны при drop | test_esc_hierarchy: ground_item/drop кейсы |

### Требует ручной приёмки (headless не может — визуал/UX)

| # | Что проверить | Почему не headless |
|---|---|---|
| Р1 | P4-1 (картинка): в превью виден персонаж-плейсхолдер, а не тестовый мир | headless рендерит чёрную текстуру SubViewport |
| Р2 | P4-2: LMB-drag вращение модели в превью/PreviewWindow (зум колесом) | drag-жесты осмысленно не симулируются |
| Р3 | P4-4 (читаемость): Label3D различим на фоне мира из CAPTURED-обзора | визуальная читаемость |
| Р4 | P4-8: шапка инвентаря не «прыгает» при refresh-замене портрета | layout-визуал |
| Р5 | P3 edge scroll в MOUSE_MODE_CAPTURED (перенос из P3, план — видимый курсор P5) | позиция мыши в headless фиксирована (0,0) |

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

## UNVERIFIED_API (архив: список на момент сдачи P4)

Исходная таблица 8 пунктов P4 разобрана в секции «UNVERIFIED_API (состояние после P4.5)» в начале файла: 6 закрыты автотестами (ссылки на тесты), 2+3 переведены в «требует ручной приёмки» (Р1–Р5). Пункты старых этапов P1–P3 закрывались на соответствующих приёмках.
## Следующее по плану (P5)

- Исследование от 1-го лица (видимый курсор в мире — заработает edge scroll), день/ночь, компас, локальная карта с заметками, NPC, животные SE, тестовая локация «castle» + автосейв при входе в локацию. Лут с врагов/сундуков ляжет в готовый Inventory без правок.
