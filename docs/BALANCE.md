# BALANCE — калибровка статов по мануалу

Источник: Manual.pdf, стр. 9 (скриншот «Ervin: lvl 14»), стр. 12–13 (CHARACTER DEVELOPMENT / JOB LEVELS).
Формулы живут в `scripts/core/StatsFormula.gd`; численный тест-зеркало — `/home/z/my-project/scripts/check_p2.py` (секция 1–2). При правке формул синхронизировать зеркало.

## Кадрирующий пример: Ervin lvl 14

Вход (скриншот стр. 9): level 14, str 30, dex 10, int 18, vit 45, luck 21, бонусы снаряжения = 0.
Приоритет точности при конфликте: **HP > Melee > Magic > Defences > Walk**. Допуск ±10% (промпт P2), достигнуто ≤ 2.7%.

| Показатель | Формула P2 | Расчёт | Мануал | Получено | Откл. |
|---|---|---|---|---|---|
| max_hp | `vit*3 + level*2 + 20` | 45×3 + 14×2 + 20 | ≈180 | **183** | +1.7% |
| max_mp | `int*2.5 + level + 13` | 18×2.5 + 14 + 13 | ≈72 | **72** | 0% |
| melee_power | `str*5.5 + dex*2 + level*4 + weapon + 15` | 165 + 20 + 56 + 0 + 15 | ≈260 | **256** | −1.5% |
| magic_power | `int*7 + level*2 + focus` | 126 + 28 + 0 | ≈156 | **154** | −1.3% |
| crit_chance | `0.13 + luck*0.001` (clamp 0.05..0.5) | 0.13 + 0.021 | 15% | **15.1%** | +0.7% |
| crit_multiplier | константа | — | ×1.50 | **×1.50** | 0% |
| pierce/crush | `vit*5 + str*1.5 + level*2 + armor` | 225 + 45 + 28 | ≈305 | **298** | −2.3% |
| fire/poison | `(vit + level)*1.3 + armor` | (45+14)×1.3 = 76.7 | ≈75 | **77** | +2.7% |
| ice/death/holy | 0 (нет источников брони) | — | «—» | **0** | 0% |
| walk_speed | `base*(1 + dex*0.005)*(1 - armor_penalty)` | 6.5×1.05 = 6.825 м/с | — | — | — |
| walk units (UI) | `round(walk_speed*10)` | 68.25 → 68 | ≈68 | **68** | 0% |

Примечания к мануалу:
- «21/72» в Health/Mana скриншота — текущее значение маны, не отдельная формула; max = 72.
- Крит (p.12, LUCK) — точной формулы в мануале нет; решение P2: слабое влияние (0.1%/очко) + база 13%, чтобы при luck 21 получить 15% скриншота.
- Defences: физ. защиты масштабируются от vit+str, стихийные — слабее (без брони); ice/death/holy = 0 до появления брони с этими защитами (P4+ предметы).

## Статы: как Ervin получает цифры скриншота (P2)

- База Ervin (characters.json): str 21, dex 10, int 18, vit 41, luck 21.
- Рост: 1 очко/уровень по `growth_cycle` из 13 шагов [str×9, vit×4] → на 14-м уровне ровно (30, 10, 18, 45, 21).
- Эквивалентные пути: F9×13 (debug_levelup) с 1 уровня или `Game.set_stats_for_test(14, 30, 10, 18, 45, 21)`.
- Мануал p.12 описывает ручные «free points» — UI инвестиций появится позже; сейчас авто-цикл (решение задокументировано в STATUS P2).
- Кривая опыта (в мануале таблиц нет): `xp_to_next(L) = 60 * L^1.35`; при level up hp/mp восстанавливаются полностью (упрощение, лечение — лагерь p.10).

## Профессии (P2, упрощение промпта)

- Ранги: xp-пороги [0, 100, 300, 700] → [Apprentice, Adept, Expert, Master]; job level = индекс ранга + 1.
- Ervin: fighter start_xp 100 → «Adept», mage start_xp 0 → «Apprentice» — совпадает со строками Jobs скриншота.
- Мануал p.13: ранги покупаются у мастеров (Fighter: 250/500/750/1000/2000/5000; Mage: 500/750/1000/2000/5000/10000; Alchemy — предметы). Таблицы мануала подключить на этапе мастеров/торговли (P7).

## Вес и переносимый груз (P4)

Источник: Manual.pdf, стр. 11 (скриншот «Load: 39.9 kg»), стр. 12 (INCREASING YOUR HERO LEVEL: Str = переносимый вес). Формулы живут в `scripts/core/Inventory.gd`; зеркало — `/home/z/my-project/scripts/check_p4.py` (секция 3–4).

- **Load** (что показываем в UI) = вес НАДЕТОГО снаряжения + вес сумки: `Character.get_total_load() = Equipment.get_total_weight() + Inventory.get_total_weight()`.
- **Лимит** (решение P4): `limit = 20 + eff_str × 1.5`, где eff_str — сила с бонусами предметов (`Character.get_effective_str()`). Комментарий-пример в Inventory.gd.

| Сценарий | Расчёт | Итог |
|---|---|---|
| limit при str 10 | 20 + 10×1.5 | **35.0 kg** — заметно меньше груза скриншота |
| limit при str 30 (Ervin lvl 14) | 20 + 30×1.5 | **65.0 kg** — 39.9 kg помещается с запасом |
| limit при str 32 (30 + ring_of_strength) | 20 + 32×1.5 | **68.0 kg** — артефакты усиливают переносимость |

**Калибровка под «Load: 39.9 kg» (скриншот стр. 11)** — стартовая экипировка Ervin + стартовая сумка + 5 тестовых предметов:

| Компонент | Предметы | Вес |
|---|---|---|
| Экипировка (6 слотов) | sword_rusty 2.5, wooden_shield 3.0, leather_cuirass 8.0, leather_cap 1.0, leather_boots 1.5, leather_gloves 0.5 | **16.5 kg** |
| Стартовая сумка | bread×3 0.9, waterskin_full 2.0, minor_heal_potion×3 0.6 | **3.5 kg** |
| Тестовые предметы (pickup) | chain_mail 12.0, iron_axe 4.0, iron_helmet 3.5, torch 0.3, lockpick 0.1 | **19.9 kg** |
| **Итого Load** | | **39.9 kg = точно как на скриншоте** |

Проверка зеркалом: `check_p4` секция 3 — все слагаемые пересчитываются из `items.json` + `characters.json` (не захардкожены); расхождение с 39.9 > 1.0 кг уронит проверку.

- Стартовый Load Ervin (без подбора): **20.0 kg** при лимите 65 kg — запас 45 kg на лут.
- Вес-гейт применяется только к внешнему добавлению (`can_add`); equip/unequip-обмены не гейтятся (Load меняется на разницу весов двух вещей).
- **armor_penalty = 0.0** (P4): формула `calc_walk_speed` готова принимать штраф, подключение отложено до P5/P6, чтобы не сместить walk-units=68 приёмки P2 (см. STATUS, решения P4 п.10).

## Куда это пойдёт дальше

- **P6 (бой)**: melee/magic/crit/defences из этого файла — основа урона; калибровать урон врагов относительно DPS героя.
- **P9 (финальный баланс)**: пересмотр коэффициентов по играбельности; допуски ±10% → подгонка по ощущениям, таблица остаётся источником-эталоном.


## Combat formulas (P6)

Источник: BattleFormulas.gd (чистые функции, rng аргументом); зеркало — check_p6.py секция 7; тесты test_p6_formulas.

| Параметр | Формула | Пример |
|---|---|---|
| Hit chance | `0.75 + (dexA − dexD)·0.01`, clamp [0.5; 0.95] | Kael (dex 18) vs rat (5) → 0.88 |
| Weapon coeff | `1.0 + (min+max)/100`; рукопашная игрока 0.6; враг — 1.0 (melee_power = атака) | sword_rusty (3+6) → 1.09 |
| Physical damage | `max(1, round(melee·coeff − def(type) + rng±10%·melee·coeff))` | Ervin 14 (melee 256) vs rat → 279±10% = [251..307]; rat (8) vs Ervin 14 (def 298) → 1 |
| Crit | `rng < crit_chance → damage × crit_multiplier` (Ervin 0.151 × 1.50) | 279 → 419 с критом |
| Magic damage | `max(1, round((magic·0.01 + 1)·power − def(school)))`, без промаха/крита | клирик death_bolt (magic 45, power 30) → 44; по скелету (death 50) → 1; Lyra 14 fire_bolt (magic 182, power 25) → 71 |
| Heal | `(magic·0.01 + 1)·power` | Lyra heal → 113 |
| Flee | `0.5 + (dex − max_enemy_dex)·0.02`, clamp [0.25; 0.95] | dex 10 vs 8 → 0.54 |
| Defend | защиты цели ×1.5 до начала её следующего хода | Ervin 14 pierce 298 → 447 |
| Back row | не-bow/staff оружием из row 1 — урон ×0.5 | melee 100 → 50 |
| Difficulty (спавн врага) | hp/melee/magic/xp/gold ×0.7 (Easy) / ×1.0 / ×1.3 (Hard), floor | rat hp: 14/20/26 |

Тип урона оружия: dagger/sword/bow → pierce; axe/mace/staff/рукопашная → crush. ОТКЛОНЕНИЕ от промпта («staff → magic»): среди 7 защит нет типа «magic» — staff в ближнем бою дробящий; магический вклад staff (weapon_bonus_magic) учтён в magic_power.

**Калибровка боёв (BalanceSimulator, 10 прогонов/сценарий)**: Ervin14 vs rat (Easy/Normal/Hard) 100% · Ervin1 vs rat 100% · Ervin14+Lyra14 vs mortagorn_cleric 100% · Ervin14 vs rat×3 Hard 100% · Ervin1 vs bear Hard 100%. Причина: калибровка героя по мануалу (melee 256 на lvl 14) при HP врагов из таблицы промпта (rat 20) даёт ваншоты, а защиты героя (pierce 298 на lvl 14, ~70 на lvl 1) сводят урон врагов к минимуму 1. Вывод для P9: HP врагов ×5–10 ИЛИ урон игрока /5 — решать по таблицам BalanceSimulator (инфраструктура готова).

Магия: spell.power — АБСОЛЮТНЫЙ урон, масштабируемый множителем кастера `(magic·0.01 + 1)` (решение P6; прямой «magic·power/100» давал клирику 13 урона — отклонение зафиксировано в STATUS).

## P7: алхимия, торговля, заклинания (для P9-баланса)

### Алхимия — шансы успеха
- Формула: `chance = min(recipe.success_chance + rank_bonus, 0.95)`, где rank_bonus: Apprentice/"" +0.0, Adept +0.10, Expert/Master +0.20.
- Провал теряет ПОЛОВИНУ каждого ингредиента рецепта (ceil). Пример: r_minor_heal_potion (0.9, Apprentice) при Adept → 1.0 → clamp 0.95.
- Диапазоны рецептов: 0.55 (r_elixir_of_luck, Expert) … 0.95 (r_trail_ration/r_bread_toasting, Apprentice).
- Экономика: ингредиенты стоят 2..30g, зелья-результаты 12..180g — крафт выгоднее покупки при доступных травах (лоот крыс/волков/змей), маржа компенсирует шанс провала.

### Торговля — коэффициенты
- `buy_price = round(base × 1.5)`, `sell_price = round(value × 0.5)`, clamp ≥ 1. `base` = value предмета или `price_override` торговца.
- Анти-арбитраж: продажа всегда от БАЗОВОГО value (override ≤ 2×value проверяет check_p7) — цикл buy→sell теряет ≥ 2/3 цены.
- Пример: minor_heal_potion (25g): buy 38g / sell 13g; bread (3g, override 2): buy 3g / sell 2g.
- Золото торговца: Elena 500g, Mira 300g, Orlof 100g; живёт в `world_flags["trader_gold"]` (сейв). Покупка → торговец +price, продажа → торговец −price.

### Заклинания — мощность (таблица для P9)
Множитель кастера: `(magic·0.01 + 1)` (P6-формула). Примеры: Lyra14 (magic 182) ×2.82; клирик (45) ×1.45.

| spell | школа | mana | power | цель | урон Lyra14 (def 0) | требование |
|---|---|---|---|---|---|---|
| magic_missile | arcane | 4 | 15 | single | 42 | Apprentice (60g) |
| fire_bolt | fire | 6 | 25 | single | 71 | Apprentice (100g) |
| ice_shard | ice | 6 | 22 | single | 62 | Apprentice (100g) |
| poison_cloud | poison | 12 | 30 | all_enemies | 85 ×N | Adept (200g) |
| chain_lightning | arcane | 18 | 40 | all_enemies | 113 ×N | Expert (300g) |
| heal | holy | 10 | 40 | self | лечение 113 | Apprentice (120g) |
| greater_heal | holy | 18 | 80 | self | лечение 226 | Expert (280g) |
| bless | holy | 12 | — | all_allies | melee/magic ×1.2, 3 раунда | Adept (200g) |
| shield | arcane | 8 | — | self | защиты ×1.5, 3 раунда | Apprentice (120g) |
| curse | death | 10 | — | single | защиты ×0.8, 3 раунда | Adept (180g) |
| resurrection | holy | 40 | — | fallen_ally | поднять с 50% HP | Master (300g) |

- Модификаторы статусов: melee/magic ×(1+Σ stat_bonus); защиты ×(1+Σbonus−Σpenalty), пол ×0.1.
- Баланс-техдолг P9 сохраняется: BalanceSimulator win 100% во всех сценариях (враги по таблицам промпта P6 слишком слабы против калибровки Ervin14) — теперь плюс «magic_missile слабее атаки Lyra мечом/посохом» (42 < ~160): политика симулятора кастует первое damage-заклинание и теряет DPS — учтено в test_p7_battle_spells (сравнение DPS с/без заклинаний).

### Обучение заклинаний (Orlof)
- Цены 60..300g (магический missile 60 → fire/ice 100 → shield/heal 120 → curse 180 → bless/poison_cloud 200 → greater_heal 280 → chain_lightning/resurrection 300).
- Стартовое золото 100g: NEW GAME может позволить magic_missile (60) ИЛИ зелье+травы — выбор «сначала магия или сначала экономика» — первая осмысленная развилка прототипа.


## P11 Balance (n=100, seeds 5000+)

Способности — бонус игрока; враги не тронуты (v6 зафиксирован). Прогон
BalanceRunner --runs=100 после P11: окна P9 сохраняются (11/14; таблица —
запуск BalanceRunner). Ключевые (n=100): Ervin14 vs rat 100/100/99 (d0/d1/d2),
duo vs cleric 72%, Ervin14 vs rat×3 Hard 47%, Ervin14 vs bear 68%, Ervin14 vs
cleric 50%, Ervin1 vs wolf 74%, Ervin1 vs bear Hard 0% (P9-семантика).
Способности в симуляторе НЕ активны (политика спарринг-партнёра не умеет
abilities) — для игрока это чистый бонус поверх консервативной таблицы.


## P12 Balance: перки

Политика «спарринг-партнёра» (как abilities в P11): **перки в BalanceSimulator НЕ
активны** — симулятор консервативен, перки = бонус игрока поверх калибровки. Прогон
n=100 (seed 777, 5 сценариев) после P12: окна P9 сохранены (см. отчёт P12 в STATUS).

Множители перков применяются в `Character.recalc_stats` ПОСЛЕ базовых формул (P2) и
бонусов снаряжения; без перков итог тождественен P11 (Ervin lvl 14: 256 melee / 183 HP
— тест test_p12_points). Эффекты и их точки приложения:

| Эффект | Точка приложения | Пример (Ervin 14) |
|---|---|---|
| damage_pct melee | recalc_stats → melee_power | sharp_edge 256→282; +heavy_hand 320 (аддитивно ×1.25) |
| damage_pct magic | recalc_stats → magic_power | arcane_focus ×1.10; +spell_power ×1.25 |
| hp_pct / mp_pct | recalc_stats → max_hp/max_mp | iron_skin 183→210; +tough 229 (×1.25) |
| crit_add | recalc_stats → crit_chance | eagle_eye 0.151→0.201; +keen_eye 0.231 |
| speed_pct | recalc_stats → walk_speed | swift_foot 68→74 units |
| defence_pct | recalc_stats → defences (по типам) | bulwark pierce/crush ×1.15 |
| ability_bonus | BattleManager._perform_ability (mult ×(1+b)) | brutal_strike: power_strike ×1.65; sniper: aimed_shot ×1.56 |
| damage_pct ranged | physical_attack (bow) + _ability_damage (scaling ranged) | precise_shot ×1.15 |
| back_row_dodge_add | hit_chance_tactical (defender) | dodge_master: −0.15 → −0.25 |
| mp_regen | BattleManager._end_round | ley_line +5 MP/раунд |
| craft_bonus | AlchemyManager.adjusted_success_chance | alchemist +0.10 (cap 0.95) |
| trade_bonus | TradeManager.buy_price/sell_price | trader buy ×0.9 / sell ×1.1 |
| xp_bonus | Character.add_hero_xp | scholar 100 XP → 105 |

Максимальный «билд игрока» (все перки аддитивно): melee ×1.25, HP ×1.25, crit +0.08,
buy −10%/sell +10% — существенно, но не ломает вражеские окна P9: враги масштабируются
difficulty на спавне, а урон врагов не зависит от перков (защиты игрока растут —
симулятор это не видит сознательно).
