# ACCEPTANCE — ручной тест в Godot 4.7.2

Запуск: открыть `project.godot` в Godot 4.7.2 → дождаться импорта → F5.
Отмечать `[ ]` → `[x]`. Любое расхождение — записать в docs/STATUS.md («Известные проблемы»).

# Этап P2 — персонажи, статы, уровни, окно статистики

## A2. Регрессия P1 и запуск

- [ ] A2.1. Проект открывается без ошибок парсинга (Script-редактор чистый; warning про `str`-затенение в Character.gd — ожидаем, см. UNVERIFIED #1).
- [ ] A2.2. New Game → Output: `[TestBoot] ready, location=castle party=4`; WASD/мышь/Shift/Esc работают как в P1.
- [ ] A2.3. Внизу слева 4 портрета-квадрата с именами и HP/MP барами; активный (Vivien) с золотой рамкой. Внизу справа «100 Gold»; в текстовом HUD золота больше НЕТ.
- [ ] A2.4. In/Tab/Alt+F/Q/J/W/M/C не крашат игру (обработчики появятся в P3+).

## B2. Окно статистики (Alt+I)

- [ ] B2.1. Alt+I → окно «Vivien: lvl 1» на тёмной панели с золотой рамкой; курсор освобождён; мир продолжает отрисовываться.
- [ ] B2.2. Все разделы на месте: XP-бар с %, Health (красный), Mana (синий), Melee Power, Magic Power, Critical, Food/Water, Walk Speed, Status «—», Jobs (2 строки), справа Attributes и Defences с «—» для нулей, внизу Journal/Equipment/Preview.
- [ ] B2.3. Кнопки-заглушки печатают в Output и не крашат.
- [ ] B2.4. Alt+I повторно → окно закрылось, курсор снова захвачен, движение работает.
- [ ] B2.5. Alt+I → окно открыто → Esc: закрывается ОКНО, пауза НЕ включается. Ещё раз Esc → пауза. (UNVERIFIED #2)

## C2. Калибровка по мануалу (главный тест P2)

- [ ] C2.1. Esc → клик по портрету Ervin (рамка перешла) → Esc. HUD: «Ervin | …».
- [ ] C2.2. F9 ×13 (следить за Output: `[Game] debug_levelup: Ervin -> lvl …`). После 13 нажатий — lvl 14, статы ровно str 30 / dex 10 / int 18 / vit 45 / luck 21.
- [ ] C2.3. Alt+I → «Ervin: lvl 14»; цифры в допуске ±10% от мануала (стр. 9):
      Health 183/180, Mana 72/72, Melee Power 256/260, Magic Power 154/156,
      Critical 15% for x1.50, Food 65%, Water 88%, Walk Speed 68,
      Pierce 298/305, Crush 298/305, Fire 77/75, Poison 77/75, Ice/Death/Holy «—»,
      Mage job at level Apprentice, Fighter job at level Adept.
- [ ] C2.4. XP-бар показывает процент и растёт (xp копится от F9? — нет: F9 даёт уровень напрямую; процент можно проверить после add_hero_xp в P4).
- [ ] C2.5. (Альтернатива C2.2 без 13 нажатий) `Game.set_stats_for_test(14, 30, 10, 18, 45, 21)` — вызвать из любого debug-места; цифры совпадают.

## D2. Смена активного героя и синхронизация

- [ ] D2.1. Окно статов открыто → клик по Lyra → окно мгновенно показывает «Lyra: lvl 1» и её статы (сигнал active_character_changed).
- [ ] D2.2. Скорость героя изменилась: Ervin (walk 6.5→6.825 м/с) идёт быстрее Vivien (5.25 м/с).
- [ ] D2.3. F9 на Lyra: HP/MP бар портрета Lyra в PartyHUD вырастает; рамка остаётся на Lyra.

## E2. Save/load персонажей (F10/F11 — debug, UI слотов в P3)

- [ ] E2.1. На Ervin lvl 14: F10 → Output `debug_save slot 1 -> true`; в `user://saves/slot_1.json` появились поля hero_level/xp/str…/job_mage/job_fighter/food/water/growth_index.
- [ ] E2.2. F9 ×3 (lvl 17) → F11 → Output `debug_load slot 1 -> true`; Alt+I → снова «Ervin: lvl 14» с прежними статами и рангами.
- [ ] E2.3. Старый P1-сейв (если остался `user://saves/slot_1.json` формата P1): F11 → мир запускается, в Output ОДНО предупреждение «нет полей … — использованы дефолты», краша нет.

## F2. Чистота консоли

- [ ] F2.1. За всю сессию нет ошибок в Output/Errors (push_warning про дефолты старого сейва — допустим).
- [ ] F2.2. Численные проверки агента: check_p2.py 46/46 (калибровка ≤2.7%), check_p1.py 26/26, gdparse 15/15 — выполнены до передачи.

---

# Этап P1 — каркас (пройден пользователем, зафиксировано в STATUS.md)

- [x] P1: импорт без ошибок; autoload-порядок; меню (New Game/Load/Options/Exit); мир (пол/кубы/небо); WASD+мышь+Shift+Esc; HUD времени; user://settings.json и saves/; Errors чисто.
