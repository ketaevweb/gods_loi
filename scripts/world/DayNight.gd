# class_name DayNight — формулы дня/ночи (P5, мануал p.8: рассвет 06:00,
# сумерки после 19:00). Все функции ЧИСТЫЕ (без состояния) — юнит-тест
# проверяет конкретные часы, LocationScene применяет значения к сцене.
#
# ФОРМУЛЫ (документированы с примерами, требование промпта P5 3.1):
#   t = Game.time_minutes / 1440.0  (0 = полночь, 0.25 = 06:00, 0.5 = 12:00,
#       0.75 = 18:00, 0.7917 = 19:00 сумерки).
#   day_p = clamp((t - 0.25) / 0.5, 0, 1) — прогресс светового дня:
#       0 в 06:00 (рассвет), 0.5 в 12:00 (полдень), 1 в 18:00.
#   sun.rotation.x = -(20° + 70° * sin(PI * day_p)):
#       06:00 -> -20° (низко), 12:00 -> -90° (зенит), 18:00 -> -20°.
#   sun energy: день 0.8 + 0.2 * sin(PI * day_p) (рассвет 0.8, полдень 1.0);
#       ночь — 0.15.
#   sun color: полдень тёплый белый (1, 0.95, 0.85); на рассвете/закате
#       оранжевый (1, 0.7, 0.4) — смесь по (1 - sin(PI * day_p)); ночью
#       тёмно-синий (0.4, 0.5, 0.8).
#   ambient sky color: ночь (0.1, 0.12, 0.25), день (0.5, 0.6, 0.8) —
#       смесь по day_p; ambient_energy: ночь 0.3, рассвет ~0.545, полдень 1.0
#       (кривая 0.35 + 0.65 * sin — рассвет не «чёрный», скриншоты P5).
#   Фонари: ночь (с 19:00 до 06:00) -> включены.
class_name DayNight
extends RefCounted

const SUN_ELEV_DAWN_DEG: float = 20.0   # над горизонтом на рассвете (угол величиной); 10° давало почти чёрную сцену (скользящий свет — поймано скриншотами P5)
const SUN_ELEV_SPAN_DEG: float = 70.0   # ход до зенита: 10° + 70° = 80° в полдень
const ENERGY_DAWN: float = 0.8
const ENERGY_NOON: float = 1.0
const ENERGY_NIGHT: float = 0.15
const COLOR_NOON: Color = Color(1.0, 0.95, 0.85)
const COLOR_DAWN: Color = Color(1.0, 0.7, 0.4)
const COLOR_NIGHT: Color = Color(0.4, 0.5, 0.8)
const AMBIENT_NIGHT: Color = Color(0.1, 0.12, 0.25)
const AMBIENT_DAY: Color = Color(0.5, 0.6, 0.8)
const AMBIENT_ENERGY_NIGHT: float = 0.3
const AMBIENT_ENERGY_DAY: float = 1.0


## Прогресс светового дня 06:00..18:00 -> 0..1 (вне окна — зажим).
static func day_progress(time_minutes: int) -> float:
        var t := float(time_minutes) / 1440.0
        return clampf((t - 0.25) / 0.5, 0.0, 1.0)


## Ночь ли в ПЕРЕДАННОЕ время (формулы чистые — не читают Game.time_minutes;
## пороги те же, что Game.is_night(): < 06:00 или >= 19:00).
@warning_ignore("integer_division")
static func is_night_time(time_minutes: int) -> bool:
        var hour := (time_minutes / 60) % 24
        return hour < Game.DAWN_HOUR or hour >= Game.NIGHT_START_HOUR


## Угол солнца по X (радианы). Примеры: 360 -> -20°; 720 -> -90°; 1080 -> -20°.
static func sun_rotation_x(time_minutes: int) -> float:
        var day_p := day_progress(time_minutes)
        var deg := SUN_ELEV_DAWN_DEG + SUN_ELEV_SPAN_DEG * sin(PI * day_p)
        return deg_to_rad(-deg)


## Энергия солнца. Примеры: 360 -> 0.8; 720 -> 1.0; 1380 (23:00) -> 0.15.
static func sun_energy(time_minutes: int) -> float:
        if is_night_time(time_minutes):
                return ENERGY_NIGHT
        var day_p := day_progress(time_minutes)
        return ENERGY_DAWN + (ENERGY_NOON - ENERGY_DAWN) * sin(PI * day_p)


## Цвет солнца: рассвет/закат оранжевый, полдень тёплый белый, ночь синеет.
static func sun_color(time_minutes: int) -> Color:
        if is_night_time(time_minutes):
                return COLOR_NIGHT
        var warmth := 1.0 - sin(PI * day_progress(time_minutes))
        return COLOR_NOON.lerp(COLOR_DAWN, warmth * warmth)


## Цвет ambient (неба). 06:00 -> 0.5+ тёплый, 23:00 -> тёмно-синий.
static func ambient_color(time_minutes: int) -> Color:
        if is_night_time(time_minutes):
                return AMBIENT_NIGHT
        return AMBIENT_NIGHT.lerp(AMBIENT_DAY, sin(PI * day_progress(time_minutes)))


## Энергия ambient: 0.3 ночью, ~0.545 на рассвете, 1.0 в полдень
## (раньше рассвет давал 0.33 — сцена почти чёрная, поймано скриншотами P5).
static func ambient_energy(time_minutes: int) -> float:
        if is_night_time(time_minutes):
                return AMBIENT_ENERGY_NIGHT
        var day_p := day_progress(time_minutes)
        var day_curve := sin(PI * day_p)
        return AMBIENT_ENERGY_NIGHT + (AMBIENT_ENERGY_DAY - AMBIENT_ENERGY_NIGHT) \
                        * (0.35 + 0.65 * day_curve)


## Применить текущее состояние ко дню/ночи сцены.
## sun/env — DirectionalLight3D/Environment; lamps — массив OmniLight3D.
static func apply(sun: DirectionalLight3D, env: Environment, lamps: Array[OmniLight3D], time_minutes: int) -> void:
        if sun != null:
                sun.rotation.x = sun_rotation_x(time_minutes)
                sun.light_energy = sun_energy(time_minutes)
                sun.light_color = sun_color(time_minutes)
        if env != null:
                env.ambient_light_color = ambient_color(time_minutes)
                env.ambient_light_energy = ambient_energy(time_minutes)
        var night := is_night_time(time_minutes)
        for lamp in lamps:
                if lamp != null and is_instance_valid(lamp):
                        lamp.visible = night
