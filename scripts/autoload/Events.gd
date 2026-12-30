# Autoload Events — глобальная шина сигналов.
# Правила проекта: у автозагрузок нет class_name; обращение по имени Events.
# Никакой логики — только объявление сигналов.
extends Node

# Мир и время
signal location_changed(location_id: String)
signal time_changed(hour: int, minute: int, day: int)

# Экономика и инвентарь
signal gold_changed(gold: int)
signal inventory_changed()

# Квесты и диалоги
signal quest_updated(quest_id: String)
# P8: квест завершён (тост в мире, обновление окон); display_name для текста.
signal quest_completed(quest_id: String, display_name: String)
# P8: запись в журнал (JournalWindow обновляется без переоткрытия).
signal journal_updated()
signal dialogue_started(npc_id: String)

# Бой
signal battle_started(enemies: Array)
signal battle_ended(result: String)

# Заклинания (P7: каст вне боя из SpellbookWindow, изучение у NPC; target_id
# пуст при self-касте, "learn" — сигнал изучения)
signal spell_cast(spell_id: String, caster_id: String, target_id: String)

# Прогресс персонажей
signal xp_gained(character_id: String, amount: int)
signal level_up(character_id: String, new_level: int)
# P12: ручное распределение очка характеристики (LevelUpWindow allocate_point)
signal stat_allocated(character_id: String, stat: String)
# P12: выбран перк при level-up (LevelUpWindow -> Character.choose_perk)
signal perk_chosen(character_id: String, perk_id: String)

# Смена активного персонажа партии (клик по портрету, смены в бою)
signal active_character_changed(index: int)

# Система и настройки
signal settings_changed()
signal game_loaded()
