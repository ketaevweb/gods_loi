#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""P10/P12: генератор + валидатор res://locale/strings_ru.json и res://locale/data_ru.json.

Источники:
  - STRINGS (этот файл) — UI-литералы EN -> RU (ключ = английская строка,
    как в Loc.t).
  - Переводы данных ITEMS/ENEMIES/... — для data_ru.json
    (ключ "<table>.<id>.<field>", как в Loc.d).
  - data/*.json — канон: скрипт сверяет, что у каждой записи есть перевод,
    и ругается на пропуски (полнота = критерий приёмки P10).

P12 добавил (контракт BLOCK 0.1):
  - Статический скан scripts/**/*.gd: каждый литеральный Loc.t("...") и
    Loc.d("table", "id", "field") должен присутствовать в strings_ru.json /
    data_ru.json. Динамические ключи (переменные, f-строки) статически
    непроверяемы — их покрывают проверка полноты data/*.json и runtime-тест
    test_p10_loc (Loc.missing_keys()).
  - Проверка drift: файлы на диске должны совпадать с генератом (ключи из
    словарей не должны быть правлены/удалены в JSON в обход генератора;
    значения-заглушки "TODO: ..." разрешены).
  - Режимы:
      python3 checks/gen_locale.py               — перегенерить + валидировать (exit 0/1)
      python3 checks/gen_locale.py --check       — только валидация, без записи
      python3 checks/gen_locale.py --fill-missing — перегенерить; недостающие
          ключи кода записать заглушками "TODO: ..." (временная мера: при
          следующем дефолтном прогоне заглушки из словарей пропадут и
          пропуск снова будет обнаружен — реальные переводы вносить в
          словари ЭТОГО файла, не править JSON руками).

Запуск: python3 checks/gen_locale.py (из корня репо; пути — от __file__)
Выход:  locale/strings_ru.json, locale/data_ru.json
"""
import json
import os
import re
import sys

_here = os.path.dirname(os.path.abspath(__file__))
_candidate = os.path.normpath(os.path.join(_here, ".."))
if os.path.isfile(os.path.join(_candidate, "project.godot")):
    ROOT = _candidate  # скрипт живёт в репо (checks/)
else:
    ROOT = os.path.normpath(os.path.join(_here, "..", "gods-loi-remake"))  # legacy: внешняя копия
DATA_DIR = os.path.join(ROOT, "data")
LOCALE_DIR = os.path.join(ROOT, "locale")

# ---------------------------------------------------------------------------
# UI-строки (Loc.t) — ключ = английский литерал в коде.
# ---------------------------------------------------------------------------
STRINGS = {
    # MainMenu / EscMenu / SaveLoad
    "New Game": "Новая игра",
    "Load": "Загрузить",
    "Options": "Настройки",
    "Exit": "Выход",
    "Fan remake prototype": "Фан-ремейк (прототип)",
    "Vivien": "Вивьен",
    "Paused": "Пауза",
    "Continue": "Продолжить",
    "Save": "Сохранить",
    "Save game": "Сохранение игры",
    "Load game": "Загрузка игры",
    "Save or Load": "Сохранение / Загрузка",
    "Back": "Назад",
    "Autosave": "Автосейв",
    "Slot %d": "Слот %d",
    "Empty": "Пусто",
    "%s | %s | day %d": "%s | %s | день %d",
    "Delete": "Удалить",
    "Autosave slot — writes automatically (p.7)": "Слот автосейва — записывается автоматически (стр. 7)",
    # Options
    "Gameplay": "Геймплей",
    "Post process effect": "Пост-обработка",
    "Battle camera animation": "Анимация камеры боя",
    "Scroll on screen border": "Прокрутка у края экрана",
    "Footsteps sound": "Звук шагов",
    "Audio": "Звук",
    "Music volume": "Громкость музыки",
    "SFX volume": "Громкость эффектов",
    "Voice volume": "Громкость голоса",
    "Video": "Видео",
    "Brightness": "Яркость",
    "Difficulty": "Сложность",
    "Controls": "Управление",
    "Mouse sensitivity": "Чувствительность мыши",
    "Controls...": "Управление...",
    "Easy": "Лёгкая",
    "Normal": "Обычная",
    "Hard": "Сложная",
    "Language": "Язык",
    # Help
    "Help — Controls": "Справка — Управление",
    "World": "Мир",
    "Windows (manual p.8)": "Окна (мануал, стр. 8)",
    "Combat (manual p.14)": "Бой (мануал, стр. 14)",
    "Tips": "Советы",
    "Debug (development only)": "Отладка (только в разработке)",
    "W A S D / Arrows — move": "W A S D / стрелки — движение",
    "Mouse — look; Right button — rotate camera": "Мышь — обзор; правая кнопка — вращение камеры",
    "Shift — run": "Shift — бег",
    "E / Left button — interact (NPC, chests, exits, pickups)": "E / левая кнопка — взаимодействие (NPC, сундуки, выходы, предметы)",
    "Esc — menu / close windows": "Esc — меню / закрытие окон",
    "I / Tab — inventory;  Alt+I — character stats": "I / Tab — инвентарь;  Alt+I — статистика персонажа",
    "Alt+M — local map;  Alt+W — world map": "Alt+M — локальная карта;  Alt+W — карта мира",
    "Alt+Q — quest log;  Alt+J — journal": "Alt+Q — журнал квестов;  Alt+J — дневник",
    "Alt+C — camp;  Alt+F — formation (world)": "Alt+C — лагерь;  Alt+F — формация (в мире)",
    "F1 — this help": "F1 — эта справка",
    "Attack / Skill / Item / Defend / Flee — action menu": "Атака / Навык / Предмет / Защита / Побег — меню действий",
    "Alt+F — formation IN battle: move heroes between rows": "Alt+F — формация В БОЮ: переставляйте героев между рядами",
    "Front row takes melee hits; back row deals -50% melee": "Первый ряд принимает удары в ближнем бою; второй ряд наносит -50% урона в ближнем бою",
    "(bows and staffs attack from back without penalty)": "(луки и посохи бьют из второго ряда без штрафа)",
    "Esc — toggle battle menu": "Esc — открыть/закрыть боевое меню",
    "Save regularly (Esc -> Save). Autosave happens when you enter a new location.": "Сохраняйтесь чаще (Esc -> Сохранить). Автосейв срабатывает при входе в новую локацию.",
    "Camping (Alt+C) restores HP/MP fully but consumes food and water -": "Лагерь (Alt+C) полностью восстанавливает HP/MP, но тратит еду и воду —",
    "stock up at Elena's before long trips. You cannot rest without supplies.": "запасайтесь у Елены перед долгими походами. Без припасов отдохнуть нельзя.",
    "Sell loot to Elena, brew potions with Mira, learn spells from Magister Orlof.": "Продавайте добычу Елене, варите зелья с Мирой, изучайте заклинания у магистра Орлофа.",
    "F9 — level up;  F10 — save slot 2;  F11 — load slot 2;  F12 — +1 hour": "F9 — новый уровень;  F10 — сейв слот 2;  F11 — загрузка слота 2;  F12 — +1 час",
    "Close (Esc)": "Закрыть (Esc)",
    # Stats
    "XP": "Опыт",
    "Health": "Здоровье",
    "Mana": "Мана",
    "Melee Power": "Сила ближнего боя",
    "Magic Power": "Сила магии",
    "Critical": "Крит",
    "Food": "Еда",
    "Water": "Вода",
    "Walk Speed": "Скорость",
    "Status": "Статус",
    "Jobs": "Профессии",
    "Attributes": "Атрибуты",
    "Defences": "Защиты",
    "Journal": "Журнал",
    "Equipment": "Экипировка",
    "Equipment — %s": "Снаряжение — %s",
    "%s %d/%d": "%s %d/%d",
    # P12 BLOCK 1: LevelUpWindow + Options (распределение очков).
    "%s reached level %d!": "%s достиг уровня %d!",
    "Attribute points: %d": "Очки характеристик: %d",
    "Distribute all points first.": "Сначала распределите все очки.",
    "Done": "Готово",
    "Attribute distribution": "Распределение характеристик",
    "Automatic (by growth)": "Автоматически (по росту)",
    "Manual (free points)": "Вручную (свободные очки)",
    # P12 BLOCK 2: секция перков в LevelUpWindow.
    "Perk": "Перк",
    # P12 BLOCK 3: колонки карьерного дерева (ранги Apprentice..Master уже есть).
    "Mage": "Маг",
    "Fighter": "Воин",
    "Archer": "Лучник",
    "Preview": "Просмотр",
    "Spellbook": "Книга заклинаний",
    "Alchemy": "Алхимия",
    "%s: lvl %d": "%s: ур. %d",
    "%d%% for x%.2f": "%d%% ×%.2f",
    "Mage job at level %s": "Маг: %s",
    "Fighter job at level %s": "Воин: %s",
    "Str": "Сила",
    "Dex": "Ловкость",
    "Int": "Интеллект",
    "Vit": "Выносливость",
    "Luck": "Удача",
    "Pierce": "Колющий",
    "Crush": "Дробящий",
    "Fire": "Огонь",
    "Poison": "Яд",
    "Ice": "Лёд",
    "Death": "Смерть",
    "Holy": "Свет",
    "Apprentice": "Ученик",
    "Adept": "Адепт",
    "Expert": "Эксперт",
    "Master": "Мастер",
    # Equipment slots
    "Weapon": "Оружие",
    "Shield": "Щит",
    "Armor": "Броня",
    "Helmet": "Шлем",
    "Boots": "Сапоги",
    "Gloves": "Перчатки",
    "Artifact I": "Артефакт I",
    "Artifact II": "Артефакт II",
    " (soul-bound)": " (привязан к душе)",
    "Soul-bound: cannot be removed": "Привязан к душе: нельзя снять",
    "Unequip": "Снять",
    # Inventory
    "Load: 0.0 kg / 0.0 kg": "Вес: 0.0 / 0.0 кг",
    "Load: %.1f kg / %.1f kg": "Вес: %.1f / %.1f кг",
    "LMB drag — rotate model": "ЛКМ + перетаскивание — вращение",
    "LMB — select, RMB — actions": "ЛКМ — выбор, ПКМ — действия",
    "RMB — menu, Esc — close": "ПКМ — меню, Esc — закрыть",
    "Close": "Закрыть",
    "Equip (%s)": "Надеть (%s)",
    "Use": "Использовать",
    "Split half": "Разделить пополам",
    "Drop": "Выбросить",
    "Properties": "Свойства",
    "??? (unknown item)": "??? (неизвестный предмет)",
    # Preview
    "LMB drag — rotate, mouse wheel — zoom": "ЛКМ + перетаскивание — вращение, колесо мыши — зум",
    # Spellbook
    "Spellbook — %s: lvl %d (Mage %s)": "Книга заклинаний — %s: ур. %d (Маг %s)",
    "Spellbook — no active hero": "Книга заклинаний — нет активного героя",
    "Known spells": "Известные заклинания",
    "Learnable at Magister Orlof": "Можно изучить у Магистра Орлофа",
    "Talk to Magister Orlof in the castle to learn these spells.": "Поговорите с магистром Орлофом в замке, чтобы изучить их.",
    "(no spells known — visit Magister Orlof)": "(заклинаний нет — изучите у Магистра Орлофа)",
    "Cast": "Применить",
    "Info": "Инфо",
    "%s  (%s, %d MP)": "%s  (%s, %d МП)",
    "needs %s — %d gold": "нужен ранг %s — %d з.",
    "%s: cast %s": "%s: применено «%s»",
    " — healed +%d HP": " — лечение +%d HP",
    " — %s active until battle end": " — «%s» активно до конца боя",
    " — %s revived": " — «%s» возвращён в бой",
    "Cannot cast: %s": "Нельзя применить: %s",
    "(broken data)": "(битые данные)",
    # Spell schools / blockers
    "fire": "огонь",
    "ice": "лёд",
    "poison": "яд",
    "death": "смерть",
    "holy": "свет",
    "arcane": "тайная",
    "unknown spell '%s'": "неизвестное заклинание «%s»",
    "spell not known": "заклинание не изучено",
    "needs %s rank": "нужен ранг %s",
    "needs hero level %d": "нужен уровень героя %d",
    "not enough mana (%d/%d)": "не хватает маны (%d/%d)",
    "battle only": "только в бою",
    "no fallen ally": "нет павшего союзника",
    "unsupported utility target": "неподдерживаемая цель",
    # Alchemy
    "Alchemy — %s: lvl %d (Mage %s)": "Алхимия — %s: ур. %d (Маг %s)",
    "Alchemy — no active hero": "Алхимия — нет активного героя",
    "Craft": "Сварить",
    "Success! Created: %s": "Успех! Создано: %s",
    "Failed! Ingredients lost: %s": "Провал! Ингредиенты потеряны: %s",
    "Craft failed: %s": "Ошибка крафта: %s",
    "unknown recipe": "неизвестный рецепт",
    "requirements not met": "условия не выполнены",
    "consume failed": "не удалось израсходовать ингредиенты",
    "missing ingredients / full inventory / rank too low": "нет ингредиентов / инвентарь полон / ранг мал",
    # Trade / Learn
    "Trade — %s": "Торговля — %s",
    "Your gold: %d   |   Trader gold: %d": "Ваше золото: %d   |   Золото торговца: %d",
    "Buy": "Купить",
    "Sell": "Продать",
    "%d g": "%d з.",
    "not enough gold": "не хватает золота",
    "inventory full": "инвентарь полон",
    "not in assortment": "нет в ассортименте",
    "trader does not buy this type or has not enough gold": "торговец не покупает этот тип или у него мало золота",
    "%s: %s x%d for %d g": "%s: %s x%d за %d з.",
    "%s refused: %s": "%s отменено: %s",
    "Learn spells — %s (Mage %s)": "Изучение заклинаний — %s (Маг %s)",
    "Learn — no active hero": "Обучение — нет активного героя",
    "Your gold: %d": "Ваше золото: %d",
    "Learn (%d g)": "Изучить (%d з.)",
    "Learn": "Обучение",
    "no hero": "нет героя",
    "already known": "уже изучено",
    "needs gold %d (have %d)": "нужно золото %d (есть %d)",
    # Dialogue
    "Trade": "Торговля",
    "Hello, I am %s.": "Привет, я %s.",
    "Next": "Далее",
    # Quest window
    "Quests": "Квесты",
    "In Progress": "В процессе",
    "Completed": "Выполнены",
    "No completed quests yet.": "Завершённых квестов пока нет.",
    "No quests in progress. Talk to the castle folk - work finds the willing.": "Активных квестов нет. Поговорите с жителями замка — работа сама найдёт желающих.",
    "%d completed.": "Выполнено: %d.",
    "%d in progress.": "В процессе: %d.",
    "MAIN QUEST": "ОСНОВНОЙ КВЕСТ",
    "Side quest": "Побочный квест",
    "Kill %s: %d/%d": "Убить: %s — %d/%d",
    "Collect %s: %d/%d": "Собрать: %s — %d/%d",
    "Talk to %s: %d/%d": "Поговорить: %s — %d/%d",
    "Reach %s: %d/%d": "Дойти до: %s — %d/%d",
    "Defeat %s and take %s: %d/%d": "Победить и забрать: %s — %s — %d/%d",
    "Completed: %s": "Завершён: %s",
    # Journal
    "Vivien records most of her dialogues.": "Вивьен записывает большую часть своих разговоров.",
    "All": "Все",
    "Dialogue": "Диалоги",
    "Quest": "Квесты",
    "Event": "События",
    "The journal is empty. Talk to the castle folk - Vivien writes down what matters.": "Журнал пуст. Поговорите с жителями замка — Вивьен записывает всё важное.",
    "%d of %d entries.": "Записей: %d из %d.",
    "dialogue": "диалог",
    "quest": "квест",
    "event": "событие",
    "note": "заметка",
    "Day ?, ??:??": "День ?, ??:??",
    "Day %d, %02d:%02d": "День %d, %02d:%02d",
    # Managers / world
    "Quest started: %s": "Квест начат: %s",
    "Level up: %s reached level %d.": "Новый уровень: %s достигает %d уровня.",
    "Spoke with %s.": "Разговор с %s.",
    "Day %d begins.": "День %d начался.",
    "Rested at %s until Day %d, 06:00.": "Отдых в %s — до Дня %d, 06:00.",
    "Quest completed: %s": "Квест завершён: %s",
    "%s — E: battle": "%s — E: бой",
    "E — %s": "E — %s",
    "inspect": "осмотр",
    "open": "открыть",
    "Chest": "Сундук",
    "Storage chest": "Сундук",
    # Local map
    "Local Map — %s": "Локальная карта — %s",
    "Traders/Persons": "Торговцы/Персоны",
    "LMB — add note, Esc — close": "ЛКМ — заметка, Esc — закрыть",
    "Note text:": "Текст заметки:",
    # World map
    "World Map": "Карта мира",
    "Hover — info. Travel only through exits in the world (the yellow rune marks your location). Esc — close.": "Наведите курсор — информация. Переход только через выходы в мире (жёлтая руна — ваше местоположение). Esc — закрыть.",
    "Forest ->": "Лес →",
    "Castle ->": "Замок →",
    # Camp
    "Camp": "Лагерь",
    "Rest": "Отдых",
    "Cancel (Esc)": "Отмена (Esc)",
    "You sleep until morning (06:00).": "Вы будете спать до утра (06:00).",
    "It's not night yet. Sleep anyway until the next morning (06:00)?": "Ещё не ночь. Всё равно спать до следующего утра (06:00)?",
    "HP: %d/%d -> %d/%d, MP: %d/%d -> %d/%d (per alive hero).": "Здоровье: %d/%d -> %d/%d, Мана: %d/%d -> %d/%d (на живого героя).",
    "Will consume: %d food, %d water (%d alive heroes).": "Будет потрачено: %d еды, %d воды (%d живых героев).",
    "No one can rest.": "Отдыхать некому.",
    "Supplies: %d food, %d water.": "Припасы: %d еды, %d воды.",
    "Not enough food — need %d, have %d. Visit a trader.": "Недостаточно еды — нужно %d, есть %d. Загляните к торговцу.",
    "Not enough water — need %d, have %d. Visit a trader.": "Недостаточно воды — нужно %d, есть %d. Загляните к торговцу.",
    # Battle
    "Round 1": "Раунд 1",
    "Round %d — Turn: %s": "Раунд %d — Ход: %s",
    "Battle actions": "Действия",
    "Attack": "Атака",
    "Skill": "Навык",
    "Item": "Предмет",
    "Defend": "Защита",
    "Flee": "Побег",
    "Formation": "Формация",
    "Formation (ALT+F)": "Формация (ALT+F)",
    "Front row: melee take hits. Back row: -50% melee damage (bows/staffs full).": "Первый ряд: принимает удары в ближнем бою. Второй ряд: -50% урона в ближнем бою (луки/посохи — полная сила).",
    "Close (ALT+F/Esc)": "Закрыть (ALT+F/Esc)",
    "front": "первый ряд",
    "back": "второй ряд",
    "Move to Back": "Во второй ряд",
    "Move to Front": "В первый ряд",
    "Defeat...": "Поражение...",
    "Escaped!": "Побег удался!",
    "Victory!": "Победа!",
    "Your party has fallen.": "Ваш отряд пал.",
    "Continue — load the last autosave; New Game — start over.": "Продолжить — загрузить последний автосейв; Новая игра — начать заново.",
    "You escaped from the battle.": "Вы сбежали из боя.",
    "The enemy remains at its place.": "Враг остаётся на месте.",
    "Hero XP: ": "Опыт героев: ",
    "Job XP (Fighter/Mage): ": "Опыт профессий (Воин/Маг): ",
    "Gold: +%d": "Золото: +%d",
    "Loot: —": "Добыча: —",
    "Loot: ": "Добыча: ",
    "Inventory full — lost %s x%d": "Инвентарь полон — потеряно %s x%d",
    "LEVEL UP: %s -> %d": "НОВЫЙ УРОВЕНЬ: %s -> %d",
    "Choose spell": "Выберите заклинание",
    "Choose item (applied to self)": "Выберите предмет (применится к себе)",
    "Choose target": "Выберите цель",
    "%s (%s, %d MP, power %d%s)": "%s (%s, %d MP, сила %d%s)",
    " CRIT!": " КРИТ!",
    "%s attacks %s — MISS": "%s атакует %s — промах",
    "%s hits %s for %d%s": "%s бьёт %s на %d%s",
    "%s casts %s: %s returns to the fight": "%s применяет %s: %s возвращается в бой",
    "%s casts %s: %s affected": "%s применяет %s: подействовало на %s",
    "%s casts %s: heals self +%d": "%s применяет %s: лечение +%d",
    "%s casts %s — MISS": "%s применяет %s — промах",
    "%s casts %s: %s (total %d)": "%s применяет %s: %s (всего %d)",
    "%s casts %s: %s takes %d%s": "%s применяет %s: %s получает %d%s",
    "%s uses %s (+%d HP)": "%s использует %s (+%d HP)",
    "%s defends (+50%% defences)": "%s защищается (+50%% к защитам)",
    "%s escapes the battle!": "%s сбегает из боя!",
    "%s fails to flee!": "%s не смог сбежать!",
    "%s acts": "%s действует",
    # HUD / compass
    "%d Gold": "%d золота",
    "%s | %02d:%02d, день %d (%s) | %d Gold": "%s | %02d:%02d, День %d (%s) | %d золота",
    "N": "С",
    "E": "В",
    "S": "Ю",
    "W": "З",
    # ItemData.properties_text (окно Properties)
    "Type": "Тип",
    "Weight": "Вес",
    "kg": "кг",
    "Value": "Цена",
    "Stack": "Стак",
    "yes": "да",
    "no": "нет",
    "max": "макс",
    "Soul-bound": "Привязан к душе",
    "Damage": "Урон",
    "Two-handed": "Двуручное",
    "Melee bonus": "Бонус ближнего боя",
    "Magic bonus": "Бонус магии",
    "Equips to": "Надевается в",
    "Cures": "Излечивает",
    "Bonuses (equipped)": "Бонусы (надетое)",
    "Ingredient of": "Ингредиент для",
    "Tags": "Теги",
    "def": "защ",
    # SpellData.effect_text
    "damage %d (%s)": "урон %d (%s)",
    "heal %d": "лечение %d",
    "buff %s for %d rounds": "бафф %s на %d раунд.",
    "buff +50% defences for %d rounds": "бафф +50% защит на %d раунд.",
    "debuff -%d%% defences for %d rounds": "дебафф -%d%% защит на %d раунд.",
    "revive fallen ally (%d%% HP)": "поднять павшего союзника (%d%% HP)",
    "utility": "утилита",
    # Прочие служебные строки
    "  row: back": "  ряд: второй",
    "%s x%d": "%s x%d",
    "%s  (%s)": "%s  (%s)",
    "Cannot rest in this place.": "В этом месте отдыхать нельзя.",
    "trader does not buy this type": "торговец не покупает этот тип",
    "nothing to sell": "нечего продавать",
    "not enough trader gold": "у торговца не хватает золота",
    "%s — %s (travel through exits in the world)": "%s — %s (переход только через выходы в мире)",
    "invalid action": "недопустимое действие",
    # BattleManager invalid-причины уже русские (P6) — identity-ключи гасят warning.
    "нет живой цели": "нет живой цели",
    "неизвестное заклинание '%s'": "неизвестное заклинание «%s»",
    "не хватает маны": "не хватает маны",
    "предмет недоступен": "предмет недоступен",
    "неизвестный тип действия": "неизвестный тип действия",
    # P11: боевые способности и статусы
    "Abilities": "Способности",
    "ready": "готово",
    "in %d turns": "через %d ход.",
    "choose target": "выбрать цель",
    "Auto": "Авто",
    "Next: %s": "Далее: %s",
    " (stunned)": " (оглушён)",
    "First battle": "Первый бой",
    "Got it": "Понятно",
    "Battle animation speed": "Скорость анимаций боя",
    "Slow (0.5x)": "Медленно (0.5x)",
    "Normal (1x)": "Обычно (1x)",
    "Fast (2x)": "Быстро (2x)",
    "Very fast (4x)": "Очень быстро (4x)",
    "Attack — choose a target and strike": "Attack — выбрать цель и ударить",
    "Skill — spells and abilities (mana/cooldown)": "Skill — заклинания и способности (мана/кулдаун)",
    "Defend — +50% defences until your next turn": "Defend — защита +50% до следующего хода",
    "Item — use a potion or food": "Item — использовать зелье/еду",
    "%s uses %s: heals self +%d": "%s применяет %s: лечение +%d",
    "%s uses %s: %s affected": "%s применяет %s: %s подействовало",
    "%s uses %s: %s (total %d)": "%s применяет %s: %s (всего %d)",
    "%s uses %s: %s takes %d": "%s применяет %s: %s получает %d",
    "stunned": "оглушение",
    "silenced": "немота",
    "bleeding": "кровотечение",
    "regeneration": "регенерация",
    "taunt": "насмешка",
    "shield_wall": "стена щитов",
    "arcane_surge": "всплеск магии",
    "mana_shield": "щит маны",
    "evasion": "уклонение",
    # Животные SE (Label3D в мире, P10.1)
    "Chicken": "Курица",
    "Dog": "Собака",
    "Mouse": "Мышь",
    "Snake": "Змея",
    "Rat": "Крыса",
    # Intro
    "Skip intro": "Пропустить",
    "Begin": "Начать",
}

INTRO_SCREENS = {
    "Bellarion, world of the gods.\n\nAfter Xarax was murdered, the gods waged war\nfor the empty throne.\n\nBrother turned against brother,\nand the Lands of Infinity burned.":
        "Белларион, мир богов.\n\nПосле убийства Ксаракса боги начали войну\nза опустевший трон.\n\nБрат восстал на брата,\nи Земли Бесконечности запылали.",
    "Mortagorn, God of Darkness, forged the death crystals.\n\nNo shield could stop them.\n\nKingdoms fell — and the war of gods\ndevoured the world itself.":
        "Мортаргорн, бог Тьмы, выковал кристаллы смерти.\n\nНи один щит не мог их остановить.\n\nПали королевства — и война богов\nпожрала сам мир.",
    "Arswaargh, God of Fire, shaped Vivien\nfrom his own astral body\nand sent her to Antasion.\n\nHer trial is the Ultimate Challenge.\nHer path begins now.":
        "Арсваарг, бог Огня, слепил Вивьен\nиз собственного астрального тела\nи отправил её в Антазион.\n\nЕё испытание — Предельное Испытание.\nЕё путь начинается сейчас.",
}
STRINGS.update(INTRO_SCREENS)

# ---------------------------------------------------------------------------
# Данные (Loc.d): ключ "<table>.<id>.<field>" -> RU.
# ---------------------------------------------------------------------------
ITEMS = {
    "sword_rusty": ("Ржавый меч", "Стёртый клинок, прошедший слишком много рук. Всё ещё кусается."),
    "short_sword": ("Короткий меч", "Простой, но надёжный клинок ополчения."),
    "iron_sword": ("Железный меч", "Кованое железо — основа снаряжения любого солдата."),
    "iron_dagger": ("Железный кинжал", "Быстрый, тихий и легко скрывается в рукаве."),
    "dagger_of_shadows": ("Кинжал Теней", "Клинок с душевной связью; отвечает лишь руке, что его избрала."),
    "iron_axe": ("Железный топор", "Топор лесоруба, жаждущий иной работы."),
    "battle_axe": ("Боевой топор", "Тяжёлый двуручный топор; размахивая им, о щите не подумаешь."),
    "wooden_club": ("Дубовая дубина", "Ветка с умыслом. Грубо, но мнёт броню."),
    "war_hammer": ("Боевой молот", "Двуручный молот, превращающий латы в тазы."),
    "bow_short": ("Короткий лук", "Верный спутник егеря: лёгкий, быстрый, честный."),
    "hunting_bow": ("Охотничий лук", "Рекурсивный лук для тихой охоты — и громких споров."),
    "apprentice_staff": ("Посох ученика", "Фокус из резного ясеня для магов первого года."),
    "mage_staff": ("Посох мага", "Двуручный посох, гудящий заимствованным звёздным светом."),
    "wooden_shield": ("Деревянный щит", "Уколотая сосна и кожа. Останавливает большую часть того, что должна."),
    "iron_shield": ("Железный щит", "Клёпаный железный щит; тяжёл, как обещание."),
    "leather_cuirass": ("Кожаный панцирь", "Вываренная кожа на груди и спине."),
    "leather_vest": ("Кожаная куртка", "Лёгкий дорожный доспех для тех, кто бегает чаще, чем дерётся."),
    "mage_robe": ("Мантия мага", "Многослойная ткань, простроченная тихими оберегами."),
    "chain_mail": ("Кольчуга", "Сплетённые кольца, не боящиеся клинков."),
    "plate_armor": ("Латный доспех", "Полная сталь. Сама ходьба в нём — упражнение."),
    "leather_cap": ("Кожаная шапка", "Лучше, чем ничего — в большинстве дней."),
    "iron_helmet": ("Железный шлем", "Простой конический шлем с наносником."),
    "leather_boots": ("Кожаные сапоги", "Крепкие дорожные сапоги, полуразношенные."),
    "iron_boots": ("Железные сапоги", "Подкованные ступни; грязные дороги теряют аргументы."),
    "leather_gloves": ("Кожаные перчатки", "Хват на ладонях, костяшки под защитой."),
    "amulet_of_focus": ("Амулет сосредоточения", "Тихий кристалл, что укрепляет разум."),
    "ring_of_strength": ("Кольцо силы", "Железный ободок с гравировкой быка."),
    "minor_heal_potion": ("Малое лечебное зелье", "Восстанавливает 25 HP. На вкус — железо и мёд."),
    "heal_potion": ("Лечебное зелье", "Восстанавливает 60 HP. Штатное полевое снадобье."),
    "minor_mana_potion": ("Малое зелье маны", "Восстанавливает 20 MP. Синее, горькое, незаменимое."),
    "antidote": ("Противоядие", "Излечивает яд. Держи по одному в каждом сапоге."),
    "fire_resist_potion": ("Зелье огнестойкости", "Укрывает горло пепельным теплом. Эффект приходит с боевой магией (P6)."),
    "herb_bloodroot": ("Кровнокорень", "Листья с красными прожилками для лечебных настоек."),
    "herb_moonshade": ("Лунотень", "Листья с серебристой изнанкой, собранные в сумерках."),
    "mushroom_glowcap": ("Светлюшка", "Слабо светящаяся шляпка; в отваре вспыхивает, как она."),
    "rat_tail": ("Крысиный хвост", "Алхимики настаивают, что он полезен. Крыса с ними не согласна."),
    "wolf_pelt": ("Волчья шкура", "Густой зимний мех, готовый к выделке."),
    "bandit_coin": ("Счастливая монета разбойника", "Чеканена не королевством; потрачена не честной рукой."),
    "crystal_shard": ("Осколок кристалла", "Щепка чего-то большего и более древнего."),
    "snake_venom": ("Змеиный яд", "Молочно-зелёная капля; противоядие начинается отсюда."),
    "bread": ("Хлеб", "Восстанавливает 15% Еды. Плотный, как оселок."),
    "dried_meat": ("Вяленое мясо", "Восстанавливает 35% Еды. Требует жевания."),
    "waterskin_small": ("Малая фляга", "Восстанавливает 25% Воды."),
    "waterskin_full": ("Полная фляга", "Восстанавливает 50% Воды."),
    "lockpick": ("Отмычка", "Тонкая сталь для тонких шансов."),
    "torch": ("Факел", "Смолистая тряпка на палке. Проигрывает ночной спор."),
    "key_rusty": ("Ржавый ключ", "Однажды открыл дверь; помнит какую."),
    "greater_heal_potion": ("Большое лечебное зелье", "Восстанавливает 80 HP. Шедевр алхимика."),
    "mana_potion": ("Зелье маны", "Восстанавливает 60 MP. На вкус — молния и мята."),
    "strength_potion": ("Зелье силы", "Боевой отвар: +сила на 3 раунда. Боевой эффект придёт с баффами предметов (P9)."),
    "poison_coating": ("Ядовитая смазка", "Обработка оружия: +урон ядом на 3 удара (эффект с P9)."),
    "trail_ration": ("Дорожный паёк", "Восстанавливает 30% Еды. Травы скрывают крысу."),
    "herb_salve": ("Травяная мазь", "Восстанавливает 15 HP и излечивает яд. Горькая зелёная паста."),
    "ice_resist_potion": ("Зелье ледостойкости", "Тёплое с первого глотка. Боевой эффект придёт с P9."),
    "elixir_of_luck": ("Эликсир удачи", "Удача в бутылке. Его обещание всё ещё разливается по бутылкам (P9)."),
    "warrior_brew": ("Отвар воина", "Восстанавливает 20 HP; храбрость включена без доплаты."),
    "holy_water": ("Святая вода", "Восстанавливает 20 HP. Нежить находит её невежливой."),
    "alembic": ("Аламбик", "Портативный набор алхимика. Крафт вдали от скамьи Миры придёт с P9."),
}

ENEMIES = {
    "rat": ("Гигантская крыса", "Грязный грызун, рыщущий по замковому двору. Его укус может загноиться (яд)."),
    "wolf": ("Серый волк", "Стайный охотник Гринвуда. Быстр и свиреп."),
    "bandit": ("Дорожный разбойник", "Изгой с ржавым клинком. Носит украденную монету."),
    "skeleton": ("Скелет-воин", "Кости, поднятые тёмными обрядами. Магия смерти едва вредит ему."),
    "mortagorn_cleric": ("Клирик Мортаргорна", "Клирик культа смерти с тёмным кристаллом. Ни физическая, ни магическая защита не спасала от его магии смерти (мануал, стр. 11)."),
    "boar": ("Дикий кабан", "Лесной кабан. Его мясо хорошо вялится в дорожный паёк."),
    "bear": ("Пещерный медведь", "Огромный медведь. Толстая шкура отбивает клинки и дубины."),
}

SPELLS = {
    "death_bolt": ("Стрела смерти", "Стрела магии смерти Мортаргорна. Обычные защиты против неё бессильны (мануал, стр. 11)."),
    "fire_bolt": ("Огненная стрела", "Небольшой огненный снаряд. Может поджечь цель."),
    "ice_shard": ("Ледяной осколок", "Зазубренный осколок льда, брошенный во врага."),
    "heal": ("Исцеление", "Святой свет затягивает раны кастера."),
    "magic_missile": ("Магическая стрела", "Дротик чистой тайной силы, который не промахивается."),
    "poison_cloud": ("Ядовитое облако", "Душащее зелёное облако отравляет всех врагов."),
    "curse": ("Проклятие", "Тёмное слово, ослабляющее защиту врага на 20%."),
    "bless": ("Благословение", "Святое благословение: +20% к силе ближнего боя и магии всему отряду."),
    "shield": ("Щит", "Тайный барьер повышает защиты кастера на 50%."),
    "chain_lightning": ("Цепная молния", "Молния проходит через всех врагов на поле."),
    "greater_heal": ("Великое исцеление", "Мощная молитва, закрывающая тяжёлые раны."),
    "resurrection": ("Воскрешение", "Возвращает павшего союзника с половиной здоровья."),
}

CHARACTERS = {"vivien": "Вивьен", "ervin": "Эрвин", "lyra": "Лира", "kael": "Каэль"}

TRADERS = {"trader_elena": "Торговка Елена", "alchemist_mira": "Алхимик Мира", "magister_orlof": "Магистр Орлоф"}

RECIPES = {
    "r_minor_heal_potion": "Малое лечебное зелье",
    "r_heal_potion": "Лечебное зелье",
    "r_greater_heal_potion": "Большое лечебное зелье",
    "r_minor_mana_potion": "Малое зелье маны",
    "r_mana_potion": "Зелье маны",
    "r_antidote": "Противоядие",
    "r_fire_resist_potion": "Зелье огнестойкости",
    "r_ice_resist_potion": "Зелье ледостойкости",
    "r_strength_potion": "Зелье силы",
    "r_poison_coating": "Ядовитая смазка",
    "r_herb_salve": "Травяная мазь",
    "r_trail_ration": "Дорожный паёк",
    "r_warrior_brew": "Отвар воина",
    "r_holy_water": "Святая вода",
    "r_elixir_of_luck": "Эликсир удачи",
    "r_bread_toasting": "Поджаренный хлеб",
}

QUESTS = {
    "quest_rats_in_cellar": {
        "display_name": "Крысы в подвале",
        "description": "Алхимик Мира попросила очистить склад от крыс.",
        "journal_entry_on_start": "Квест начат: Крысы в подвале — Мира попросила вычистить крыс из замкового склада.",
        "journal_entry_on_complete": "Квест завершён: Крысы в подвале. На складе теперь тихо.",
        "stage_0_description": "Убей крыс на замковом дворе.",
        "stage_1_description": "Вернись к алхимику Мире.",
        "on_complete_0_journal": "Склад Замка Олденфорд теперь тих.",
    },
    "quest_ingredients_for_mira": {
        "display_name": "Ингредиенты для алхимика",
        "description": "Мире нужны свежие травы для её скамьи: три кровнокорня и две светлюшки.",
        "journal_entry_on_start": "Квест начат: Ингредиенты для алхимика — собери 3 кровнокорня и 2 светлюшки для Миры.",
        "journal_entry_on_complete": "Квест завершён: Ингредиенты для алхимика. Скамья Миры снова гудит.",
        "stage_0_description": "Собери 3 кровнокорня и 2 светлюшки.",
        "stage_1_description": "Отнеси травы алхимику Мире.",
        "on_complete_0_journal": "Трав хватит на следующее варево Миры.",
    },
    "quest_guard_request": {
        "display_name": "Просьба стражника",
        "description": "Стражнику Маркусу нужна волчья шкура из Гринвуда на зимний плащ для дочери.",
        "journal_entry_on_start": "Квест начат: Просьба стражника — принеси волчью шкуру из леса стражнику Маркусу.",
        "journal_entry_on_complete": "Квест завершён: Просьба стражника. У дочери Маркуса будет зимний плащ.",
        "stage_0_description": "Добудь волчью шкуру в лесу.",
        "stage_1_description": "Вернись к стражнику Маркусу.",
        "on_complete_0_journal": "Волчья шкура — хватит на зимний плащ.",
    },
    "quest_pale_crystal": {
        "display_name": "Бледный кристалл",
        "description": "Магистр Орлоф рассказал о клирике Мортаргорна у опушки леса. Его осколок кристалла может хранить зацепку.",
        "journal_entry_on_start": "Квест начат: Бледный кристалл — Магистру Орлофу нужен осколок кристалла клирика Мортаргорна.",
        "journal_entry_on_complete": "Квест завершён: Бледный кристалл. Осколок теперь покоится в замковой библиотеке.",
        "stage_0_description": "Поговори с магистром Орлофом о клирике.",
        "stage_1_description": "Победи клирика Мортаргорна в лесу и забери его осколок кристалла.",
        "stage_2_description": "Верни осколок кристалла магистру Орлофу.",
        "on_complete_0_journal": "Магистр отметил лесную дорогу на моей карте.",
        "on_complete_1_journal": "Бледный осколок кристалла тихо гудит в моей сумке.",
    },
}

LOCATIONS = {
    "castle": ("Замок Олденфорд", "Стартовый замок: стены, надвратные башни, донжон, красные знамёна, фонари, деревья и травяная кромка. Четыре NPC, крысы и животные SE."),
    "forest": ("Окраина Гринвуда", "Лесная поляна: деревья, валуны, грунтовая тропа и ручей. Здесь живёт отшельник; рыщут волки, ползают змеи, порхают бабочки."),
}

NPCS = {
    "guard": "Стражник Маркус",
    "trader": "Торговка Елена",
    "orlof": "Магистр Орлоф",
    "mira": "Алхимик Мира",
    "hermit": "Отшельник Старый Фен",
}

# Творительный падеж (для «Разговор с ...» в журнале): ключ
# "npcs.<id>.display_name_instrumental" (P10, грамматика русского).
NPCS_INSTRUMENTAL = {
    "guard": "Стражником Маркусом",
    "trader": "Торговкой Еленой",
    "orlof": "Магистром Орлофом",
    "mira": "Алхимиком Мирой",
    "hermit": "Отшельником Старым Феном",
}

# Общие фразы диалогов: EN-текст -> RU-текст (один перевод на уникальную строку).
DIALOGUE_TEXTS = {
    "Mind the fumes, dear. Those cellar rats have chewed through three of my ingredient sacks. Kill five of them in the courtyard and I will owe you a favor.":
        "Осторожно, пары, дорогой. Эти подвальные крысы прогрызли три моих мешка с ингредиентами. Убей пятерых во дворе, и я буду должна тебе услугу.",
    "Consider it done.": "Считай, что уже сделано.",
    "Why the cellar?": "Почему в подвале?",
    "Goodbye": "До свидания",
    "The storage lies under the courtyard. Rats spoil herbs faster than damp, and damp spoils faster than fire.":
        "Склад лежит под двором. Крысы губят травы быстрее сырости, а сырость — быстрее огня.",
    "Back": "Назад",
    "Any rats left in the cellar? The sacks will not mend themselves.":
        "В подвале ещё остались крысы? Мешки сами себя не заштопают.",
    "Working on it.": "Работаю над этим.",
    "The storage is quiet now? Wonderful. Since you are here: my bench is starving. Bring me three bloodroot and two glowcaps - Elena sells bloodroot, and glowcaps grow near the forest.":
        "На складе теперь тихо? Чудесно. Раз уж ты здесь: моя скамья страдает без припасов. Принеси мне три кровнокорня и две светлюшки — кровнокорень продаёт Елена, а светлюшки растут возле леса.",
    "I will gather them.": "Я соберу их.",
    "What for?": "Для чего?",
    "Bloodroot for tinctures, glowcaps for light elixirs. The craft needs both, and my jars are empty.":
        "Кровнокорень — для настоек, светлюшки — для светящихся эликсиров. Ремеслу нужны оба, а мои банки пусты.",
    "Have you brought my herbs? Three bloodroot and two glowcaps - no substitutes.":
        "Ты принёс мои травы? Три кровнокорня и две светлюшки — без замен.",
    "Still gathering.": "Ещё собираю.",
    "My bench is humming again. Thank you, dear. Come by any time - the craft always needs another pair of hands.":
        "Моя скамья снова гудит. Спасибо, дорогой. Заглядывай в любое время — ремеслу всегда нужна ещё одна пара рук.",
    "Any luck with that pelt? The wolves of Greenwood carry fine hides - and sharper teeth.":
        "Есть удача с той шкурой? У волков Гринвуда отменные шкуры — и зубы поострее.",
    "A fine cloak my daughter shall have. Thank you, traveller. The watch owes you one.":
        "Прекрасный плащ будет у моей дочери. Спасибо, путник. Стража будет должна тебе услугу.",
    "Here is the pelt.": "Вот шкура.",
    "Marcus takes the pelt with both hands and inspects the fur. 'Perfect. She will be warm this winter.'":
        "Маркус обеими руками берёт шкуру и осматривает мех. «Отлично. Этой зимой она не замёрзнет».",
    "Glad to help.": "Рад помочь.",
    "Hail, traveller. I am Marcus of the castle watch. The forest road is open, but wolves prowl past the gate at dusk.":
        "Приветствую, путник. Я Маркус, стражник замка. Лесная дорога открыта, но в сумерках за воротами рыщут волки.",
    "Who are you?": "Кто ты?",
    "Any work for me?": "Есть работа для меня?",
    "Marcus of the castle watch, twenty years at the gate. I have seen traders, pilgrims and too many wolves.":
        "Маркус, стражник замка, двадцать лет у ворот. Я видел торговцев, паломников и слишком много волков.",
    "Wolves have been prowling the forest road; I need a pelt for the winter cloak of my daughter. Bring me one wolf pelt and the watch will pay.":
        "Волки рыщут у лесной дороги; моей дочери нужен зимний плащ. Принеси одну волчью шкуру, и стража заплатит.",
    "I will bring the pelt.": "Я принесу шкуру.",
    "Why a pelt?": "Зачем шкура?",
    "There is matter graver than lessons, student. A cleric of Mortagorn camps at the forest edge, clutching a pale crystal shard. Defeat him, bring me the shard, and the library will reward you.":
        "Есть дела важнее уроков, ученик. Клирик Мортаргорна разбил лагерь у опушки леса, сжимая бледный осколок кристалла. Победи его, принеси мне осколок — и библиотека вознаградит тебя.",
    "I will defeat the cleric.": "Я одолею клирика.",
    "Who is Mortagorn?": "Кто такой Мортаргорн?",
    "Mortagorn - the death-god whose clerics carry crystals of death. The old pages say neither physical nor magical protection turned their bolts easily. Strike first, and strike hard.":
        "Мортаргорн — бог смерти, чьи клирики носят кристаллы смерти. Старые страницы говорят: ни физическая, ни магическая защита не отводила их стрел легко. Бей первым — и бей сильно.",
    "The cleric still walks the forest edge. Mind his death bolt - and mind your wounded. Magic is a ladder, but battles are a knife's edge.":
        "Клирик всё ещё бродит у опушки. Берегись его стрелы смерти — и береги раненых. Магия — лестница, но битва — лезвие ножа.",
    "You have done the castle a great service. This shard will keep me busy for months - the pages of the War of Gods grow shorter every year, and every shard is a page.":
        "Ты сослужил замку великую службу. Этот осколок займёт меня на месяцы — страницы Войны Богов с каждым годом становятся короче, и каждый осколок — страница.",
    "Here is the shard.": "Вот осколок.",
    "Orlof lifts the shard with tongs and sets it into a lead coffer. 'Cold. Old. Exactly as the pages promise.'":
        "Орлоф поднимает осколок щипцами и опускает в свинцовый ларец. «Холодный. Древний. Точно как обещают страницы».",
    "Farewell, magister.": "Прощайте, магистр.",
    "Ah, a student walks in. I am Magister Orlof, keeper of the castle's arcane library. For honest gold I will teach what your rank can hold - no more, no less.":
        "А, пришёл ученик. Я магистр Орлоф, хранитель тайной библиотеки замка. За честное золото я обучу тому, что выдержит твой ранг — ни больше, ни меньше.",
    "Mortagorn, the death-god. His clerics bear pale crystals, and the pages of the War of Gods tell of Bellarion and Xarax before him. Read, student - memory is the cheapest armor.":
        "Мортаргорн, бог смерти. Его клирики носят бледные кристаллы, а страницы Войны Богов рассказывают о Белларионе и Ксараксе до него. Читай, ученик, — память самая дешёвая броня.",
    "Mira's rats, eh? Steady work if you can stomach the smell. Mind the big one by the east wall - it ate half my cheese display.":
        "Крысы Миры, ага? Стабильная работа, если запах не смутит. Берегись большой у восточной стены — она съела половину моей сырной витрины.",
    "Welcome to my stall, adventurer. I am Elena. Potions, provisions, a blade or two - and I pay fair coin for whatever you haul back from the wilds.":
        "Добро пожаловать в мою лавку, искатель приключений. Я Елена. Зелья, припасы, пара клинков — и я плачу честную монету за всё, что ты принесёшь из глуши.",
    "Elena, trader third generation. My mother sold to the garrison, my grandmother to the king's steward - and I sell to whoever brings coin or pelts.":
        "Елена, торговка в третьем поколении. Мать торговала с гарнизоном, бабушка — с королевским дворецким, а я торгую с тем, кто принесёт монету или шкуры.",
    "Not from me, dear. But Alchemist Mira has been cursing the rats in her storage all week - talk to her if you want steady coin.":
        "Не у меня, дорогой. Но алхимик Мира всю неделю проклинает крыс на своём складе — поговори с ней, если хочешь постоянный заработок.",
    "Few walk this far, stranger. I am Old Fen, hermit of the Greenwood. The wolves grow bold and the deer grow few. Rest by my fire, but do not wander north after dark.":
        "Сюда мало кто доходит, странник. Я Старый Фен, отшельник Гринвуда. Волки становятся смелее, оленей всё меньше. Отдохни у моего костра, но не броди на север после темноты.",
    "Why so bold?": "Отчего такая смелость?",
    "Bold? The pale ones walked here last moon - folk in dark robes, murmuring to a crystal. Since then the forest holds its breath.":
        "Смелее? Бледные приходили в прошлом месяце — люди в тёмных одеждах шептались с кристаллом. С тех пор лес затаил дыхание.",
    "Mind the fumes, dear. I am Mira, the castle alchemist. My bench is yours if you bring herbs - bloodroot, moonshade, glowcaps.":
        "Осторожно, пары, дорогой. Я Мира, алхимик замка. Моя скамья к твоим услугам, если принесёшь травы — кровнокорень, лунотень, светлюшки.",
    "Nothing right now, dear. Though the rats in the storage grow bolder by the day...":
        "Пока ничего, дорогой. Хотя крысы на складе день ото дня всё смелее...",
}


def load_table(name):
    path = os.path.join(DATA_DIR, f"{name}.json")
    with open(path, "r", encoding="utf-8") as fh:
        return json.load(fh)


ABILITIES = {
    "power_strike": ("Сильный удар", "Вымеренный тяжёлый удар: урон в ближнем бою ×1.5 одному врагу."),
    "cleave": ("Размах", "Широкий замах: урон ×0.8 каждому врагу в переднем ряду."),
    "taunt": ("Насмешка", "Провоцирует всех врагов: 2 раунда они обязаны атаковать носителя."),
    "shield_wall": ("Стена щитов", "Оборона: защиты ×2 на 1 раунд."),
    "second_wind": ("Второе дыхание", "Лечит 20% максимального HP. Один раз за бой."),
    "arcane_surge": ("Всплеск магии", "Следующее заклинание за 2 раунда наносит +30% урона."),
    "mana_shield": ("Щит маны", "Барьер поглощает следующие 50 урона."),
    "aimed_shot": ("Прицельный выстрел", "Стрелковый урон ×1.3 с +25% к шансу крита."),
    "volley": ("Залп", "Две стрелы: урон ×0.7 двум случайным врагам."),
    "evasion": ("Уклонение", "-30% к шансу попасть по носителю на 1 раунд."),
}

# P12 BLOCK 2: перки (имя + описание) — ключ = id из perks.json.
PERKS = {
    "sharp_edge": ("Острая кромка", "+10% к урону в ближнем бою."),
    "iron_skin": ("Железная кожа", "+15% к максимальному запасу здоровья."),
    "brutal_strike": ("Жестокий удар", "«Сильный удар» наносит +10% урона."),
    "heavy_hand": ("Тяжёлая рука", "+15% к урону в ближнем бою (складывается с «Острой кромкой»)."),
    "swift_foot": ("Быстрая нога", "+10% к скорости передвижения."),
    "bulwark": ("Оплот", "+15% к защитам от колющего и дробящего урона."),
    "arcane_focus": ("Магический фокус", "+10% к магической силе."),
    "spell_power": ("Сила чар", "+15% к магической силе (складывается с «Магическим фокусом»)."),
    "spell_power_2": ("Глубокий источник", "+10% к магической силе. Требует «Магический фокус»."),
    "mana_pool": ("Запас маны", "+20% к максимальному запасу маны."),
    "ley_line": ("Линия силы", "+5 маны в начале каждого раунда боя."),
    "precise_shot": ("Точный выстрел", "+15% к урону из лука."),
    "eagle_eye": ("Глаз орла", "+5% к шансу критического удара."),
    "sniper": ("Снайпер", "«Прицельный выстрел» наносит +20% урона."),
    "dodge_master": ("Мастер уклонения", "Уклонение во втором ряду сильнее: шанс стрелка попасть снижен на 0.25 вместо 0.15."),
    "keen_eye": ("Зоркий глаз", "+3% к шансу критического удара (складывается с «Глазом орла»)."),
    "alchemist": ("Алхимик", "+10% к шансу успеха алхимии."),
    "trader": ("Торговец", "Цены покупки -10%, цены продажи +10%."),
    "scholar": ("Книжник", "+5% опыта из всех источников."),
    "tough": ("Крепкий", "+10% к максимальному запасу здоровья (складывается с «Железной кожей»)."),
}


def build_data_ru():
    """Собирает data_ru.json и проверяет полноту. Возвращает (dict, problems)."""
    out = {}
    problems = []

    def put(key, value):
        out[key] = value

    items = load_table("items")
    for it in items:
        iid = it["id"]
        tr = ITEMS.get(iid)
        if tr is None:
            problems.append(f"items.{iid}: нет перевода")
            continue
        put(f"items.{iid}.display_name", tr[0])
        if it.get("description"):
            put(f"items.{iid}.description", tr[1])

    enemies = load_table("enemies")
    for en in enemies:
        eid = en["id"]
        tr = ENEMIES.get(eid)
        if tr is None:
            problems.append(f"enemies.{eid}: нет перевода")
            continue
        put(f"enemies.{eid}.display_name", tr[0])
        if en.get("description"):
            put(f"enemies.{eid}.description", tr[1])

    spells = load_table("spells")
    for sp in spells:
        sid = sp["id"]
        tr = SPELLS.get(sid)
        if tr is None:
            problems.append(f"spells.{sid}: нет перевода")
            continue
        put(f"spells.{sid}.display_name", tr[0])
        if sp.get("description"):
            put(f"spells.{sid}.description", tr[1])

    for ch in load_table("characters"):
        cid = ch["id"]
        if cid not in CHARACTERS:
            problems.append(f"characters.{cid}: нет перевода")
        else:
            put(f"characters.{cid}.display_name", CHARACTERS[cid])

    for tr in load_table("traders"):
        tid = tr["id"]
        if tid not in TRADERS:
            problems.append(f"traders.{tid}: нет перевода")
        else:
            put(f"traders.{tid}.display_name", TRADERS[tid])

    for rc in load_table("recipes"):
        rid = rc["id"]
        if rid not in RECIPES:
            problems.append(f"recipes.{rid}: нет перевода")
        else:
            put(f"recipes.{rid}.display_name", RECIPES[rid])

    quests = load_table("quests")
    for qid, q in quests.items():
        tr = QUESTS.get(qid)
        if tr is None:
            problems.append(f"quests.{qid}: нет перевода")
            continue
        for field in ("display_name", "description", "journal_entry_on_start", "journal_entry_on_complete"):
            if q.get(field):
                put(f"quests.{qid}.{field}", tr[field])
        for i, stage in enumerate(q.get("stages", [])):
            put(f"quests.{qid}.stage_{i}_description", tr[f"stage_{i}_description"])
            oc_journal = (stage.get("on_complete", {}) or {}).get("journal", "")
            if oc_journal:
                put(f"quests.{qid}.on_complete_{i}_journal", tr[f"on_complete_{i}_journal"])

    locations = load_table("locations")
    for lid, loc in locations.items():
        tr = LOCATIONS.get(lid)
        if tr is None:
            problems.append(f"locations.{lid}: нет перевода")
            continue
        put(f"locations.{lid}.display_name", tr[0])
        if loc.get("description"):
            put(f"locations.{lid}.description", tr[1])

    for nid, name in NPCS.items():
        put(f"npcs.{nid}.display_name", name)

    # P11: способности (имя + описание) и статусы.
    for ab_id, (ab_name, ab_desc) in ABILITIES.items():
        put(f"abilities.{ab_id}.display_name", ab_name)
        put(f"abilities.{ab_id}.description", ab_desc)

    # P12: перки (имя + описание).
    perks = load_table("perks")
    for pk in perks:
        pid = pk["id"]
        tr = PERKS.get(pid)
        if tr is None:
            problems.append(f"perks.{pid}: нет перевода")
            continue
        put(f"perks.{pid}.display_name", tr[0])
        put(f"perks.{pid}.description", tr[1])
    for st in ["stunned", "silenced", "bleeding", "regeneration", "taunt",
               "shield_wall", "arcane_surge", "mana_shield", "evasion"]:
        ru = STRINGS.get(st)
        if ru:
            put(f"statuses.{st}.description", ru)
    for nid, name in NPCS_INSTRUMENTAL.items():
        put(f"npcs.{nid}.display_name_instrumental", name)

    dialogues = load_table("dialogues")
    for did, dlg in dialogues.items():
        nodes = dlg.get("nodes", {})
        for nid, node in nodes.items():
            if nid == "__meta__" or not isinstance(node, dict):
                continue
            text = node.get("text", "")
            if text:
                ru = DIALOGUE_TEXTS.get(text)
                if ru is None:
                    problems.append(f"dialogues.{did}.{nid}.text: нет перевода: {text[:60]}...")
                else:
                    put(f"dialogues.{did}.node.{nid}.text", ru)
            for j, opt in enumerate(node.get("options") or []):
                otext = opt.get("text", "")
                if not otext:
                    continue
                ru = DIALOGUE_TEXTS.get(otext)
                if ru is None:
                    problems.append(f"dialogues.{did}.{nid}.option_{j}: нет перевода: {otext}")
                else:
                    put(f"dialogues.{did}.node.{nid}.option_{j}", ru)

    return out, problems


def write_json(path: str, obj: dict) -> None:
    with open(path, "w", encoding="utf-8") as fh:
        json.dump(obj, fh, ensure_ascii=False, indent="\t", sort_keys=True)
        fh.write("\n")


def read_json(path: str) -> dict:
    if not os.path.isfile(path):
        return {}
    with open(path, "r", encoding="utf-8") as fh:
        return json.load(fh)


def _is_stub(value) -> bool:
    return isinstance(value, str) and value.startswith("TODO:")


def scan_code_usage(strings: dict, data: dict):
    """Статический скан scripts/**/*.gd (контракт P12 BLOCK 0.1).

    Возвращает (missing_t, missing_d, scanned):
      missing_t — [(file, key)] литеральных Loc.t, которых нет в strings;
      missing_d — [(file, "table.id.field")] литеральных Loc.d, которых нет в data.
    """
    rx_t = re.compile(r'Loc\.t\(\s*"([^"]+)"')
    rx_d = re.compile(r'Loc\.d\(\s*"([^"]+)"\s*,\s*"([^"]+)"\s*,\s*"([^"]+)"')
    scripts_dir = os.path.join(ROOT, "scripts")
    missing_t, missing_d, scanned = [], [], 0
    for dirpath, _dirs, files in os.walk(scripts_dir):
        for fn in sorted(files):
            if not fn.endswith(".gd"):
                continue
            scanned += 1
            path = os.path.join(dirpath, fn)
            with open(path, "r", encoding="utf-8") as fh:
                lines = fh.readlines()
            # Комменты-строки не сканируем (самоописание API в Loc.gd и пр.).
            text = "".join(ln for ln in lines if not ln.lstrip().startswith("#"))
            for m in rx_t.finditer(text):
                key = m.group(1)
                if key not in strings:
                    missing_t.append((os.path.relpath(path, ROOT), key))
            for m in rx_d.finditer(text):
                dotted = f"{m.group(1)}.{m.group(2)}.{m.group(3)}"
                if dotted not in data:
                    missing_d.append((os.path.relpath(path, ROOT), dotted))
    return missing_t, missing_d, scanned


def validate(strings: dict, data: dict):
    """Полная валидация без записи. Возвращает список проблем (строки)."""
    problems = []
    built, data_problems = build_data_ru()
    problems.extend(data_problems)
    # Drift: сгенерированные ключи должны совпадать с диском (заглушки TODO разрешены).
    for key, value in built.items():
        disk = data.get(key)
        if disk is None:
            problems.append(f"drift data_ru: {key} есть в генераторе, нет на диске — перегенерите")
        elif disk != value and not _is_stub(disk):
            problems.append(f"drift data_ru: {key} на диске правлен в обход генератора")
    for key, value in STRINGS.items():
        disk = strings.get(key)
        if disk is None:
            problems.append(f"drift strings_ru: {key!r} есть в генераторе, нет на диске — перегенерите")
        elif disk != value and not _is_stub(disk):
            problems.append(f"drift strings_ru: {key!r} на диске правлен в обход генератора")
    # Статический скан кода.
    missing_t, missing_d, scanned = scan_code_usage(strings, data)
    for path, key in missing_t:
        problems.append(f"Loc.t({key!r}) из {path}: нет в strings_ru.json")
    for path, dotted in missing_d:
        problems.append(f"Loc.d({dotted!r}) из {path}: нет в data_ru.json")
    print(f"Скано кода: {scanned} .gd-файлов, Loc.t литералов без перевода: {len(missing_t)}, Loc.d: {len(missing_d)}")
    return problems


def main():
    args = sys.argv[1:]
    mode_check = "--check" in args
    mode_fill = "--fill-missing" in args
    strings_path = os.path.join(LOCALE_DIR, "strings_ru.json")
    data_path = os.path.join(LOCALE_DIR, "data_ru.json")

    if mode_check:
        problems = validate(read_json(strings_path), read_json(data_path))
    else:
        os.makedirs(LOCALE_DIR, exist_ok=True)
        write_json(strings_path, STRINGS)
        data_ru, problems = build_data_ru()
        if mode_fill:
            # Заглушки для недостающих литералов кода (временная мера, см. docstring).
            missing_t, missing_d, _scanned = scan_code_usage(STRINGS, data_ru)
            added = 0
            for _path, key in missing_t:
                STRINGS[key] = f"TODO: {key}"
                added += 1
            for _path, dotted in missing_d:
                data_ru[dotted] = f"TODO: {dotted}"
                added += 1
            if added:
                print(f"--fill-missing: добавлено заглушек: {added} (заменить реальными переводами в словарях генератора)")
        write_json(data_path, data_ru)
        write_json(strings_path, STRINGS)
        print(f"strings_ru.json: {len(STRINGS)} ключей")
        print(f"data_ru.json: {len(data_ru)} ключей")
        if not problems:
            print("Полнота: OK (все записи data/*.json переведены)")

    if problems:
        print("ПРОБЛЕМЫ ПОЛНОТЫ:")
        for p in problems:
            print("  -", p)
        sys.exit(1)
    if mode_check:
        print("Проверка: OK (полнота + drift + код-юзадж)")


if __name__ == "__main__":
    main()


