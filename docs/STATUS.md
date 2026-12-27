# STATUS — Gods LoI SE Remake

Этап: **P2 (персонажи, статы, уровни, окно статистики)** · Дата: 2026-12-27 · Движок: Godot 4.7.2, GDScript, Forward+

## Итоги приёмки P1 (зафиксировано в базе)

- UNVERIFIED #1 закрыт: редактор 4.7.2 принял `config/features=PackedStringArray("4.7", "Forward Plus")` и **сам удалил секцию `[rendering]`** (метод берётся из features-тега) — проект хранит редакторскую версию project.godot.
- UNVERIFIED #2 закрыт: редактор переписал `Main.tscn` с `uid` и создал `*.uid` для скриптов — приняты как канонические.
- Правка пользователя: `mouse_sens` 0.25 → **0.02** (чувствительность мыши).
- Правка пользователя `_speed: float = 0.1` в TestBoot была только начальным значением поля (в `_ready()` всегда перезаписывалось) — в P2 заменено на `FALLBACK_SPEED = 5.0`.

## Что сделано (P2)

- **scripts/core/CharacterData.gd** (`class_name CharacterData`, extends Resource) — шаблон героя: базовые статы, base_hp/base_mp, base_walk_speed, growth_hp/mp_per_level (на P2 = 0), `growth_stat_points_per_level` + `growth_cycle` (правило распределения очков), job_defs (rank_thresholds/rank_names/start_xp/xp_sources), starting_equipment, soulbound_items, portrait_path/portrait_color/model_path; `from_dict`/`to_dict`.
- **scripts/core/StatsFormula.gd** (`class_name StatsFormula`) — все формулы с примером расчёта Ervin lvl 14 в комментарии; калибровка по стр. 9 мануала (см. таблицу ниже).
- **scripts/core/Character.gd** (`class_name Character`) — живой герой: level/xp/hp/mp/str/dex/int_stat/vit/luck/food/water/walk_speed, job_mage/job_fighter {level, xp, rank}, equipment (item_id-строки), statuses; `recalc_stats()` через StatsFormula + точка расширения `_equipment_bonuses()` (пока нули); `add_hero_xp` (Events.xp_gained, авто-уровни), `level_up_hero` (+полное лечение — задокументировано), `add_job_xp` (ранг из порогов), heal/spend_mana/restore_mana, `to_dict`/`from_dict` (совместим со старым сейвом P1: ключи «level», дефолты с push_warning).
- **data/characters.json** — 4 героя (vivien/ervin/lyra/kael) со всеми полями CharacterData; Ervin подобран так, что base + 13 уровней дают **точно** статы мануала (30/10/18/45/21).
- **Game.gd** — `party: Array[Character]`; `make_character()` из DB; `get_active_character() -> Character`; `set_active` эмитит новый сигнал `Events.active_character_changed`; `serialize/deserialize` через to_dict/from_dict (неизвестный id → push_warning, пропуск); отладка: `debug_levelup()` (F9) и `set_stats_for_test(level, str, dex, int, vit, luck)`.
- **Events.gd** — добавлен сигнал `active_character_changed(index)`.
- **scripts/ui/StatsWindow.gd** — окно статистики по скриншоту стр. 9: заголовок «Ervin: lvl 14», XP-бар с %, Health/Mana бары, Melee/Magic Power, Critical % for xN, Food/Water, Walk Speed, Status (пусто — «—»), Jobs (mage/fighter), правая колонка Str/Dex/Int/Vit/Luck + Defences (нули — «—»), кнопки Journal/Equipment/Preview (print-заглушки). Alt+I открывает/закрывает; Esc закрывает только открытое окно (перехват через `set_input_as_handled`); обновление по xp_gained/level_up/inventory_changed/active_character_changed/game_loaded.
- **scripts/ui/PartyHUD.gd** — 4 портрета внизу слева (текстура по portrait_path, иначе цветной квадрат), HP/MP бары, клик = `Game.set_active` (только при видимом курсоре — защита от случайных смен), активный с золотой рамкой; «100 Gold» внизу справа по Events.gold_changed. Золото убрано из текстового HUD (не дублируется).
- **TestBoot.gd** — PartyHUD (layer 2) + StatsWindow (layer 3) как дети мира; F9 → `Game.debug_levelup()`; F10/F11 → debug save/load слота 1 (UI слотов — P3); скорость из `Character.walk_speed` (обновляется при смене героя и level up).
- **Settings.gd** — добавлены debug_save (F10) / debug_load (F11).
- Проверки: `check_p1.py` 26/26 (обновлён под редакторскую нормализацию rendering и существование Character), `check_p2.py` 46/46 (численная калибровка + структура), gdparse 15/15.

## Калибровка по мануалу (стр. 9, Ervin lvl 14; вход: str 30, dex 10, int 18, vit 45, luck 21)

| Показатель | Мануал | Формула P2 | Получено | Отклонение |
|---|---|---|---|---|
| max_hp = vit×3 + lvl×2 + 20 | ≈180 | 45×3+14×2+20 | **183** | +1.7% |
| max_mp = int×2.5 + lvl + 13 | ≈72 | 18×2.5+14+13 | **72** | 0% |
| melee = str×5.5 + dex×2 + lvl×4 + weapon + 15 | ≈260 | 165+20+56+0+15 | **256** | −1.5% |
| magic = int×7 + lvl×2 + focus | ≈156 | 126+28+0 | **154** | −1.3% |
| crit = 0.13 + luck×0.001 | 15% | 0.13+0.021 | **15.1%** | +0.7% |
| crit multiplier | ×1.50 | константа | **×1.50** | 0% |
| pierce/crush = vit×5 + str×1.5 + lvl×2 + armor | ≈305 | 225+45+28 | **298** | −2.3% |
| fire/poison = (vit+lvl)×1.3 + armor | ≈75 | (45+14)×1.3 | **77** | +2.7% |
| ice/death/holy | — | нет источников | **0 («—»)** | 0% |
| walk units = round(walk_speed×10), base 6.5 | ≈68 | 6.5×1.05=6.825 | **68** | 0% |

Все отклонения ≤ 2.7% (допуск ±10%). Зеркало формул и тест — `/home/z/my-project/scripts/check_p2.py`.

## Проектные решения P2 (задокументированы по требованию промпта)

1. **Распределение очков статов**: мануал p.12 — ручные «free points»; P2 — авто по `growth_cycle` (1 очко/уровень), `free_stat_points` копится если cycle пуст; ручной UI — будущий этап. Для точных статов есть `Game.set_stats_for_test(14, 30, 10, 18, 45, 21)`.
2. **Как получены статы мануала у Ervin**: base (21/10/18/41/21) + cycle из 13 шагов [str×9, vit×4] → на 14 уровне точно (30/10/18/45/21). F9×13 с уровня 1 даёт тот же результат.
3. **Ранги профессий**: xp-пороги [0,100,300,700] / [Apprentice, Adept, Expert, Master] (по промпту); у Ervin fighter start_xp=100 → «Adept», mage start_xp=0 → «Apprentice» — совпадает со скриншотом. В мануале p.13 ранги покупаются у мастеров — подключим на этапе мастеров.
4. **Полное hp/mp при level up** (упрощение; лечение в мануале — лагерь p.10).
5. **Кривая xp**: xp_to_next(L) = 60×L^1.35 (таблиц в мануале нет).
6. **Стартовые food/water 65/88** — как на скриншоте; расход пока не реализован.
7. **Клик по портрету** работает только при видимом курсоре (пауза/окно статов) — при захваченной мыши клики шли бы «из центра».
8. **F10/F11 debug save/load** — отладочные клавиши для проверки сериализации; UI слотов сознательно не тронут (P3).

## Что НЕ сделано (план)

- Options-экран (p.6) и Esc-меню p.7 (continue/load/save/options/exit) со слотами — **P3**.
- Расход food/water, лагерь (ALT+C), компас, edge scroll, footsteps, post process — опции хранятся, логика позже.
- Ручное распределение очков статов, shop/мастера профессий (p.13), снаряжение с эффектами, статусы, бой (P4+), инвентарь (Item-класс), квесты/диалоги/NPC/локации.

## Известные проблемы / ограничения

- Portrait/model пути (`res://assets/...`) — плейсхолдеры: файлов нет, PartyHUD падает на цветные квадраты (правило 5), `Assets.load_tex` вернёт null.
- `Character.str` затеняет глобальный `str()` (editor warning ожидаем; глобальная str() внутри класса не вызывается).
- max_* в сейве игнорируются при загрузке (пересчёт по текущим формулам) — при правке формул сейвы не рассинхронизируются, но «замороженные» на момент сохранения значения не восстанавливаются.
- Проверочные скрипты лежат вне репозитория: `/home/z/my-project/scripts/check_p1.py`, `check_p2.py` (агентская среда).

## UNVERIFIED_API (проверить в Godot 4.7.2 при первом запуске P2)

| # | Файл:место | Сомнение | Что проверить / альтернатива |
|---|---|---|---|
| 1 | `Character.gd` (поле `str`) | Затенение глобальной функции — editor warning `SHADOWED_GLOBAL_IDENTIFIER`, не ошибка | Проверить, что это warning, не error; альтернатива — переименовать в `str_stat` (ключи сериализации «str» не менять) |
| 2 | `StatsWindow.gd` перехват Esc/Alt+I | Порядок `_unhandled_input` между CanvasLayer-ребёнком и TestBoot; `Viewport.set_input_as_handled()` | Alt+I открывает без паузы мира; Esc при открытом окне закрывает окно и НЕ ставит паузу; альтернатива — перенести оба действия в TestBoot |
| 3 | `StatsWindow.gd`/`PartyHUD.gd` ProgressBar override «background»/«fill» | Имена theme-стилей должны совпадать с темой 4.7 | Бары видны с цветной заливкой; иначе задать через Theme ресурс |
| 4 | `PartyHUD.gd` якорь HBox PRESET_BOTTOM_LEFT + grow BEGIN | Контейнер растёт вверх от нижней границы, не уезжает за экран | Слоты видимы целиком; иначе — фиксированные offsets |
| 5 | `CharacterData.gd` Color.from_string | Существует с 4.0; некорректная строка → fallback | Портреты-заглушки имеют цвета из JSON |
| 6 | `StatsWindow.gd` ch.get(«str») через STAT_FIELDS | Несуществующее свойство вернуло бы null → ошибка формата | Окно открывается без ошибок в Output |
| 7 | `Game.gd` typed `Array[Character]` + from_dict | Класс Character резолвится через class_name в autoload | Партия создаётся, `[TestBoot] ready ... party=4` |

## Следующее по плану (P3)

- Options-экран по мануалу p.6 (все опции + controls/mouse sensitivity) и Esc-меню p.7 (continue/load/save/options/exit) со слотами SaveSystem (список list_saves уже готов).
- Компас + edge scroll; убрать debug F10/F11 из подсказки при появлении UI сейвов.
