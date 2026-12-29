# GodsSign — анимированный процедурный знак богов (P9, BLOCK 5) за заголовком
# главного меню. ОКТАГРАММА (восьмиконечная звезда — отсылка к фэнтези-миру
# Беллариона) + расходящиеся лучи; вращение медленное, детерминизм не задет
# (визуальная анимация, не геймплей). Никакого чужого арта (правило 5) —
# только примитивы _draw.
extends Node2D

const RADIUS: float = 120.0
const RAY_LENGTH: float = 52.0
const RAY_COUNT: int = 12
const GOLD: Color = Color(0.9, 0.82, 0.55, 0.9)
const GOLD_DIM: Color = Color(0.62, 0.55, 0.35, 0.8)

var _time: float = 0.0


func _process(delta: float) -> void:
        _time += delta
        queue_redraw()


func _draw() -> void:
        var center := Vector2.ZERO
        # Медленное вращение внешней октаграммы.
        var spin := _time * 0.35
        # Лучи вокруг (8 основных + 4 диагональных малых).
        for i in range(RAY_COUNT):
                var angle := TAU * float(i) / float(RAY_COUNT) + spin
                var dir := Vector2(cos(angle), sin(angle))
                var length := RAY_LENGTH if i % 3 == 0 else RAY_LENGTH * 0.6
                var from := center + dir * (RADIUS * 0.55)
                var to := center + dir * (RADIUS * 0.55 + length)
                draw_line(from, to, GOLD_DIM, 2.0)
                # Затухающая точка на конце луча.
                draw_circle(to, 2.2, GOLD)
        # Внешний и внутренний круги.
        draw_arc(center, RADIUS, 0.0, TAU, 64, GOLD_DIM, 1.6, true)
        draw_arc(center, RADIUS * 0.55, 0.0, TAU, 48, GOLD_DIM, 1.2, true)
        # Октаграмма: два квадрата, повёрнутые на 45° друг к другу.
        _draw_square(center, RADIUS * 0.78, spin)
        _draw_square(center, RADIUS * 0.78, spin + PI * 0.25)
        # Ядро: малый круг + точка.
        draw_arc(center, RADIUS * 0.16, 0.0, TAU, 24, GOLD, 2.0, true)
        draw_circle(center, 3.0, GOLD)


## Квадрат (рамка) радиуса r, повёрнутый на angle, — как полилиния.
func _draw_square(center: Vector2, r: float, angle: float) -> void:
        var points: PackedVector2Array = PackedVector2Array()
        for i in range(5):
                var a := angle + PI * 0.25 + TAU * float(i % 4) / 4.0
                points.append(center + Vector2(cos(a), sin(a)) * r)
        for i in range(4):
                draw_line(points[i], points[i + 1], GOLD, 1.8, true)
