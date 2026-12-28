# Compass — компас в правом верхнем углу (мануал p.8: компас справа сверху).
# НЕ модальный: HUD-слой layer=2 рядом с PartyHUD. Рисование — Control._draw.
#
# НАВИГАЦИЯ: heading = -player_yaw (обёрнут в -PI..PI). yaw=0 -> игрок смотрит
# на -Z = «север», N в центре компаса. yaw=+PI/2 -> взгляд на запад (W),
# N уходит ВПРАВО (базис: facing W, right = -Z) — проверено тестом.
# Метка цели (жёлтая стрелка на exit) — P8; сейчас N/E/S/W + вращение.
class_name Compass
extends CanvasLayer

const PANEL_SIZE: Vector2 = Vector2(180.0, 40.0)
const MARGIN: Vector2 = Vector2(14.0, 10.0)
const FOV: float = 1.6  # видимая дуга компаса (радиан, ±~92°)

## Текущий yaw игрока (ставит WorldRoot в _process; без него — N в центре).
var player_yaw: float = 0.0

var _panel: Control
var _font: Font


func _ready() -> void:
	layer = 2
	_panel = Control.new()
	_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.custom_minimum_size = PANEL_SIZE
	_panel.position = Vector2(-PANEL_SIZE.x - MARGIN.x, MARGIN.y)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.draw.connect(_redraw)
	add_child(_panel)
	_font = ThemeDB.fallback_font


func _process(_delta: float) -> void:
	_panel.queue_redraw()


## Направление взгляда игрока относительно «севера» (-Z), радианы -PI..PI.
func heading() -> float:
	return wrapf(-player_yaw, -PI, PI)


## Смещение метки светового румба от центра компаса (радианы -PI..PI):
## 0 — метка в центре (мы смотрим на неё); > 0 — справа; < 0 — слева.
func marker_offset(cardinal_angle: float) -> float:
	return wrapf(cardinal_angle - heading(), -PI, PI)


func _redraw() -> void:
	_panel.draw_rect(Rect2(Vector2.ZERO, PANEL_SIZE), Color(0.05, 0.08, 0.09, 0.8))
	_panel.draw_rect(Rect2(Vector2.ZERO, PANEL_SIZE), Color(0.62, 0.55, 0.35), false, 1.0)
	var center := Vector2(PANEL_SIZE.x * 0.5, PANEL_SIZE.y * 0.5)
	var half_width := PANEL_SIZE.x * 0.5 - 14.0
	# Румбы: N = север (-Z), E = восток (+X), S = юг (+Z), W = запад (-X).
	var cardinals := [
		{"angle": 0.0, "text": "N", "color": Color(0.95, 0.85, 0.5)},
		{"angle": PI * 0.5, "text": "E", "color": Color(0.85, 0.85, 0.85)},
		{"angle": PI, "text": "S", "color": Color(0.85, 0.85, 0.85)},
		{"angle": -PI * 0.5, "text": "W", "color": Color(0.85, 0.85, 0.85)},
	]
	for cardinal in cardinals:
		var offset := marker_offset(float(cardinal["angle"]))
		if absf(offset) > FOV:
			continue
		var x := center.x + (offset / FOV) * half_width
		var color: Color = cardinal["color"]
		_panel.draw_string(_font, Vector2(x - 6.0, center.y + 7.0), String(cardinal["text"]),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 18, color)
	# Центральная игла — куда смотрит игрок.
	_panel.draw_line(Vector2(center.x, 4.0), Vector2(center.x, PANEL_SIZE.y - 4.0),
			Color(0.95, 0.85, 0.5), 2.0)
