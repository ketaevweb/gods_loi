# COMBAT — боевая система 2.0 (P11)

## Очередь и действия
Раундовая очередь по инициативе (dex + база, tiebreak source_id). Действия:
Attack / Skill (заклинания + способности) / Item / Defend / Flee / **Ability** (P11).
Формация Alt+F в бою и в мире. Difficulty ×0.7/1.0/1.3 на базовых статах врагов.

## Способности (abilities.json, P11 BLOCK 1)
| id | job | rank | cd | цель | эффект |
|---|---|---|---|---|---|
| power_strike | fighter | Apprentice | 2 | single | melee ×1.5 |
| cleave | fighter | Adept | 3 | front_row | melee ×0.8 каждому |
| taunt | fighter | Adept | 3 | all_enemies | статус taunt 2р |
| shield_wall | fighter | Expert | 4 | self | защиты ×2, 1р |
| second_wind | fighter | Expert | 99* | self | heal 20% max_hp |
| arcane_surge | mage | Apprentice | 3 | self | след. заклинание +30%, 2р |
| mana_shield | mage | Adept | 4 | self | absorb 50 урона |
| aimed_shot | archer | Apprentice | 2 | single | ranged ×1.3 + crit +25% |
| volley | archer | Adept | 3 | 2 random | ranged ×0.7 |
| evasion | archer | Expert | 3 | self | −30% быть hit'нутым, 1р |

*cooldown 99 = 1 раз за бой. Доступность: job_rank из job_defs героя
(kael/lyra имеют archer; vivien/ervin — нет). Кулдаун тикает в начале хода
актора: cooldown=N = пропустить N следующих ходов.

## Статусы 2.0 (P11 BLOCK 2)
Яд (не убивает, 3+10%/тик), горение (убивает), **кровотечение** (3/тик, не
убивает), **регенерация** (5 HP/тик), **оглушение** (пропуск хода),
**немота** (нельзя кастовать), **насмешка**, **стена щитов**, **щит маны**
(absorb), **уклонение** (−0.30 hit), плюс P7-статусы (bless/shield/curse).

## ИИ 2.0 (P11 BLOCK 3)
melee → слабейший во фронт-ряду; taunt ОБЯЗАТЕЛЕН (melee — только front row);
caster → self-heal <40%, сильнейший спелл по мин. защите, без маны — melee;
немой кастер → melee; оглушённый пропускает ход (BattleManager._begin_turn).

## Позиционирование (P11 BLOCK 4)
Стрелок по цели во 2-м ряду ПРИ ЖИВОМ прикрытии в 1-м: −0.15 hit.
Evasion цели: −0.30. Clamp [0.2, 0.95]. Melee во 2-й ряд при живом front — нельзя (P6).

## Скорость и авто-бой (P11 BLOCK 5)
Options → «Скорость анимаций боя»: 0.5x/1x/2x/4x — делит задержки и твины.
Кнопка «Авто» в бою: heal при HP<30%, готовая damage/heal-ability, иначе Attack
по слабейшему; Defend при HP<20%. Только Easy/Normal; ручное действие
выключает авто.

## UX (P11 BLOCK 6)
Лог — RichTextLabel с цветами (урон красный, лечение зелёный, промах серый,
статус оранжевый, способность фиолетовый; BBCode пользовательских строк
экранируется). Превью очереди «Далее: …» с пометкой оглушения. Туториал
первого боя (world_flags["tutorial_battle_seen"], один раз на профиль).

## Способности в баланс-математике
Способности — бонус ИГРОКА (не трогают врагов): BalanceSimulator n=100 (P11)
не сместил окна P9 — таблица в BALANCE.md «P11 Balance».
