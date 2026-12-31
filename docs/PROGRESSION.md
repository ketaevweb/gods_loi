# PROGRESSION — прокачка 2.0 (P12): очки характеристик, перки, карьера

Мануал: стр. 12 CHARACTER DEVELOPMENT («вы распределяете свободные очки» —
реализовано ВРУЧНУЮ, в оригинале рост был автоматическим), стр. 12–13 JOB LEVELS.
Закрывает критику оригинала «однотрековая прокачка без выбора».

## 1. Очки характеристик (attribute points)

- `Settings.level_up_mode`: `"auto"` (default) | `"manual"`. Options → Gameplay →
  «Распределение характеристик»: Автоматически (по росту) / Вручную (свободные очки).
- **auto (default)**: при level-up очки тратятся сразу по `growth_cycle` шаблона
  (`_apply_growth`) — калибровка P2 сохранена: Ervin lvl 14 = 30/10/18/45/21,
  melee 256, HP 183, unspent 0. Окно level-up НЕ открывается.
- **manual**: очки копятся в `Character.free_stat_points` (поле P2 «unspent points»,
  уже сериализовалось), `growth_cycle` НЕ применяется. HP/MP растут только lvl-компонентой
  формулы (vit/int не меняются — ожидаемо, задокументировано).
- `allocate_point(stat) -> bool`: str/dex/int/vit/luck; false — нет очков/неизвестный стат;
  при успехе +1 стат, `recalc_stats()`, `Events.stat_allocated(char_id, stat)`.
- `auto_allocate_all()`: распределяет всё накопленное по `growth_cycle` (детерминированно,
  `_growth_index` продолжает цикл).
- **Смена режима**: применяется к БУДУЩИМ level-up (не ретроактивно). manual→auto при
  накопленных очках: при следующем level-up auto-ветка сначала распределяет накопленное
  (`auto_allocate_all`), затем очки нового уровня (тест test_p12_points).

## 2. LevelUpWindow (layer 43, manual mode, вне боя)

- Открывается WorldRoot на `Events.level_up` ТОЛЬКО в manual mode; в бою level-up
  ставится в `_pending_levelups` и окна открываются после `battle_finished`
  (бой — состояние, не модальное окно; при defeat партия пересоздаётся — цель не найдётся).
- Заголовок «%s достиг уровня %d!»; секция «Очки характеристик: N» + 5 строк
  Сила/Ловкость/Интеллект/Выносливость/Удача с [+]; секция «Перк» (3 карточки);
  кнопки «Авто» и «Готово».
- Решения: «Готово» disabled при unspent > 0; Esc при unspent > 0 НЕ закрывает окно
  (предупреждение «Сначала распределите все очки.»). **«Авто» = `auto_allocate_all()` +
  закрытие окна; перк НЕ выбирается** (решение P12, уточнено P13 BLOCK 0.3): перки —
  опциональный выбор, пропуск разрешён — непредложенные и отклонённые перки остаются
  доступными на следующем level-up (см. §3). Окно живо обновляется на stat_allocated/level_up.
- BlackBox: `level_up.manual {char_id, level, unspent}`, `level_up.allocate`, `perk.choose`.
- **Карточки перков без обрезки (P13 BLOCK 0.1)**: карточка — Button с детским VBox
  (имя 14 + описание 12 с autowrap), ширина 220 (было 150, без autowrap — текст обрезался),
  высота ряда = максимум `LevelUpWindow.card_min_height(desc)` (детерминированный замер
  `Font.get_multiline_string_size`, headless-safe); приёмо-тест: все 20 перков x EN/RU —
  описание <= 3 строк, высота <= 120 (test_p13_block0); tooltip — safety net с полным текстом.

## 3. Перки (perks.json, 20)

Выбор 1 из 3 при level-up (manual mode): 3 детерминированных варианта через `Game.rng`
из `available_perks()`; выбор окончателен для этого окна, непредложенные/непринятые
остаются доступными позже. Категории доступны ВСЕМ героям (свобода билда).
Стакирование эффектов одного типа — АДДИТИВНОЕ (sharp_edge +10% + heavy_hand +15% → ×1.25).

| id | Категория | min_level | Prereq | Эффект |
|---|---|---|---|---|
| sharp_edge | combat | 2 | — | +10% melee (damage_pct) |
| iron_skin | combat | 2 | — | +15% max HP |
| brutal_strike | combat | 3 | sharp_edge | power_strike ×1.1 (ability_bonus) |
| heavy_hand | combat | 3 | sharp_edge | +15% melee |
| swift_foot | combat | 2 | — | +10% walk speed |
| bulwark | combat | 2 | — | +15% defences pierce/crush |
| arcane_focus | magic | 2 | — | +10% magic power |
| spell_power | magic | 3 | — | +15% magic power |
| spell_power_2 | magic | 3 | arcane_focus | +10% magic power |
| mana_pool | magic | 2 | — | +20% max MP |
| ley_line | magic | 2 | — | +5 MP в начале каждого раунда боя |
| precise_shot | ranged | 2 | — | +15% bow-урона |
| eagle_eye | ranged | 2 | — | +5% crit chance |
| sniper | ranged | 2 | — | aimed_shot ×1.2 (ability_bonus) |
| dodge_master | ranged | 2 | — | back-row dodge −0.25 вместо −0.15 |
| keen_eye | ranged | 3 | — | +3% crit chance |
| alchemist | utility | 2 | — | +10% шанс алхимии |
| trader | utility | 2 | — | buy ×0.9 / sell ×1.1 |
| scholar | utility | 2 | — | +5% XP (все источники) |
| tough | utility | 2 | — | +10% max HP |

(Решение: merchant из промпта объединён с trader — обе половины сделки в одном перке;
итого 20 = 6+5+5+4.)

### Синергия с abilities (P11)

`ability_bonus`: в `BattleManager._perform_ability` множитель способности × (1 + бонус):
brutal_strike → power_strike ×1.5×1.1 = **×1.65**; sniper → aimed_shot ×1.3×1.2 = **×1.56**.
У врагов `character == null` — бонуса нет. precise_shot действует и на обычные bow-атаки
(`BattleFormulas.physical_attack`), и на abilities со scaling "ranged".
Боевые стат-перки (melee/magic/crit/hp/mp) попадают в бой через `BattleCombatant.from_character`
(recalc_stats уже учла перки). ley_line — `BattleManager._end_round`, живым героям.

### Менеджеры

- `AlchemyManager.adjusted_success_chance`: + `perk_sum("craft_bonus")` (cap 0.95 общий).
- `TradeManager.buy_price/sell_price(character := null)`: buy ×(1−bonus), sell ×(1+bonus);
  без character (старые вызовы/тесты) — прежние цены.
- `Character.add_hero_xp`: amount × (1 + xp_bonus) — на ВСЕ источники hero-XP (упрощение).

## 4. Карьерное дерево (CareerWindow)

Открывается из StatsWindow кнопкой «Профессии» (ряд Journal/Equipment/Preview/Spellbook/
Alchemy/Jobs). Read-only, layer 43. Колонка на КАЖДУЮ профессию из job_defs героя
(Ervin: Маг+Воин; Kael/Lyra: +Лучник). В колонке: 4 ранга (Ученик/Адепт/Эксперт/Мастер),
текущий выделен золотом; под рангом способности из abilities.json (job + min_rank) —
открытые золотом, будущие серым («что откроется впереди»); XP-бар до следующего ранга
по job_defs.rank_thresholds (полный на Master), подпись «X / Y XP».

**Решение P13 BLOCK 0.2 — колонки per-job_defs сохранены** (не «все 3 всегда»):
в data у КАЖДОГО героя минимум 2 профессии — Vivien/Ervin: mage+fighter, Kael/Lyra:
mage+fighter+archer. «Пустоватой» 1-колоночной верстки не существует (проверено
авто-тестом test_p13_block0: у всех 4 героев job_defs.size() >= 2); показывать
«Не начат» для несуществующих профессий не требуется. Скриншоты: 72 (Ervin, 2 колонки),
73_career_kael (Kael, 3 колонки — полная верстка).

## 5. Тесты

- `test_p12_points.gd` (7): auto-калибровка P2, manual allocate, гейты,
  auto_allocate_all, смена режима, сейв/лоад unspent, LevelUpWindow UI ([+]/Готово/Esc).
- `test_p12_perks.gd` (10): данные 20 перков, available_perks, эффекты статов,
  аддитивное стакирование + bulwark, alchemist/trader, scholar, ability_bonus в
  РЕАЛЬНОМ BattleManager, ley_line, сейв/лоад perks, карточки окна.
- `test_p12_career.gd` (4): колонки по job_defs (Ervin 2 / Kael 3), способности
  по рангам, XP-бар, кнопка Jobs в StatsWindow.
- `playtest_p12` (5): авто-калибровка → manual-флоу с окном (5 level-up, 3+2 allocate,
  перк карточкой, sharp_edge ×1.1) → CareerWindow → сейв/лоад → регрессия P2.
- `check_p12.py` (74): структурное зеркало всего P12.
