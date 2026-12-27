# class_name StatsFormula — статические формулы статов персонажа.
# КАЛИБРОВКА ПО МАНУАЛУ (стр. 9, скриншот «Ervin: lvl 14»):
#   вход: level=14, str=30, dex=10, int=18, vit=45, luck=21, бонусы = 0
#   цель: max_hp≈180, max_mp≈72, melee≈260, magic≈156, crit 15% x1.50,
#         pierce/crush≈305, fire/poison≈75, ice/death/holy=0, walk units≈68
#   приоритет точности при конфликте: HP > Melee > Magic > Defences > Walk
# Все функции содержат пример расчёта для Ervin lvl 14; отклонения задокументированы.
# Числовая проверка зеркалится в /home/z/my-project/scripts/check_p2.py (агентский
# self-check без запуска Godot) — при правке формул синхронизировать зеркало.
class_name StatsFormula
extends RefCounted

const CRIT_BASE: float = 0.13        # базовый шанс крита
const CRIT_PER_LUCK: float = 0.001   # luck влияет слабо: +0.1% за очко (решение P2)
const CRIT_MIN: float = 0.05
const CRIT_MAX: float = 0.50
const CRIT_MULTIPLIER: float = 1.50  # множитель крита, константа (стр. 9: x1.50)

const PHYS_DEF_TYPES: Array[String] = ["pierce", "crush"]
const ELEM_DEF_TYPES: Array[String] = ["fire", "poison"]
const ZERO_DEF_TYPES: Array[String] = ["ice", "death", "holy"]  # нет источников на P2
const ALL_DEF_TYPES: Array[String] = ["pierce", "crush", "fire", "poison", "ice", "death", "holy"]


## max_hp = vit*3 + level*2 + 20 (+base_hp-бонусы считаются в Character.recalc_stats).
## Пример (Ervin lvl 14, vit 45): 45*3 + 14*2 + 20 = 183; цель 180 -> отклонение +1.7%.
static func calc_max_hp(level: int, vit: int) -> int:
	return int(round(vit * 3.0 + level * 2.0 + 20.0))


## max_mp = int*2.5 + level + 13.
## Пример (Ervin lvl 14, int 18): 18*2.5 + 14 + 13 = 72; цель 72 -> отклонение 0%.
## (21/72 на скриншоте — текущее значение маны, не формула; max именно 72.)
static func calc_max_mp(level: int, int_stat: int) -> int:
	return int(round(int_stat * 2.5 + level * 1.0 + 13.0))


## melee_power = str*5.5 + dex*2 + level*4 + weapon_bonus + 15.
## Пример (Ervin lvl 14: str 30, dex 10, weapon 0): 165 + 20 + 56 + 0 + 15 = 256;
## цель 260 -> отклонение -1.5%. dex добавляет точность/урон «в стрелковом»
## (мануал p.12), здесь небольшой вклад в ближний бой.
static func calc_melee_power(str: int, dex: int, level: int, weapon_bonus: int) -> int:
	return int(round(str * 5.5 + dex * 2.0 + level * 4.0 + weapon_bonus + 15.0))


## magic_power = int*7 + level*2 + focus_bonus.
## Пример (Ervin lvl 14, int 18, focus 0): 126 + 28 = 154; цель 156 -> отклонение -1.3%.
static func calc_magic_power(int_stat: int, level: int, focus_bonus: int) -> int:
	return int(round(int_stat * 7.0 + level * 2.0 + focus_bonus))


## crit_chance = 0.13 + luck*0.001, clamp [0.05 .. 0.50].
## РЕШЕНИЕ: luck влияет слабо (+0.1% за очко), т.к. в мануале p.12 luck — только
## «шанс крита», точной формулы нет, а на скриншоте 15% при luck 21.
## Пример (Ervin lvl 14, luck 21): 0.13 + 0.021 = 0.151 -> показываем 15%.
static func calc_crit_chance(luck: int) -> float:
	return clampf(CRIT_BASE + luck * CRIT_PER_LUCK, CRIT_MIN, CRIT_MAX)


## Множитель крита — константа из скриншота (стр. 9: x1.50).
static func calc_crit_multiplier() -> float:
	return CRIT_MULTIPLIER


## Защиты по типам (мануал, стр. 9: Pierce/Crush/Fire/Poison/Ice/Death/Holy).
## pierce/crush: vit*5 + str*1.5 + level*2 + armor_bonus.
##   Пример (Ervin lvl 14: vit 45, str 30): 225 + 45 + 28 = 298; цель 305 -> -2.3%.
## fire/poison: (vit + level) * 1.3 + armor_bonus (сопротивление стихиям слабее).
##   Пример: (45 + 14) * 1.3 = 76.7 -> 77; цель 75 -> +2.7%.
## ice/death/holy: 0 — на скриншоте «—», брони с этими защитами в P2 нет.
static func calc_defence(def_type: String, vit: int, str: int, level: int, armor_bonus: int) -> int:
	if PHYS_DEF_TYPES.has(def_type):
		return int(round(vit * 5.0 + str * 1.5 + level * 2.0 + armor_bonus))
	if ELEM_DEF_TYPES.has(def_type):
		return int(round((vit + level) * 1.3 + armor_bonus))
	return 0


## Скорость ходьбы в м/с: base * (1 + dex*0.005) * (1 - armor_penalty).
## Пример (Ervin: base 6.5, dex 10, penalty 0): 6.5 * 1.05 = 6.825 м/с.
## StatsWindow показывает units = round(walk_speed * 10): 68.25 -> 68 — совпадает
## со «Walk Speed: 68» на скриншоте стр. 9.
static func calc_walk_speed(base: float, dex: int, armor_penalty: float) -> float:
	return base * (1.0 + dex * 0.005) * (1.0 - clampf(armor_penalty, 0.0, 0.9))
