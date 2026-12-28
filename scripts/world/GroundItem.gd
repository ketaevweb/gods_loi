# class_name GroundItem — предмет, лежащий на земле (мануал стр. 10 INVENTORY:
# «при переполнении новый предмет падает на землю»; drop — вытаскиванием за
# пределы окна, в ремейке P4 — через RMB-меню инвентаря, решение зафиксировано).
# Плейсхолдер: цветной бокс по типу предмета + Label3D с именем над боксом.
# Подбор: TestBoot ловит interact (E), ищет ближайший GroundItem в радиусе
# pickup_radius и вызывает Character.add_to_inventory; при переполнении предмет
# ОСТАЁТСЯ на земле (push_warning «Инвентарь полон»).
class_name GroundItem
extends Node3D

const BOX_SIZE: float = 0.5
const LIFT_HEIGHT: float = 0.5   # бокс висит на 0.5 м над точкой спавна
const LABEL_HEIGHT: float = 1.05

var item_id: String = ""
var count: int = 1
var pickup_radius: float = 2.0   # радиус подбора игроком (interact, E)
var _built: bool = false


func _ready() -> void:
	add_to_group("ground_items")
	if not item_id.is_empty():
		_build_visuals()


## Позиционирует и настраивает предмет. Можно вызывать ДО add_child (тогда
## визуал построит _ready) или ПОСЛЕ (визуал строится сразу).
func spawn_at(position: Vector3, new_item_id: String, new_count: int) -> void:
	item_id = new_item_id
	count = maxi(new_count, 1)
	if is_inside_tree():
		global_position = position
	else:
		self.position = position
	if is_inside_tree() and not _built:
		_build_visuals()


func _build_visuals() -> void:
	_built = true
	var item := DB.get_item_data(item_id)
	var color := Color(0.5, 0.5, 0.5)
	var display_name := item_id
	if item != null:
		color = ItemData.color_for_type(item.item_type)
		display_name = item.display_name
	# Бокс-плейсхолдер (реальные модели предметов — P5+).
	var mesh := Assets.placeholder_mesh(Vector3.ONE * BOX_SIZE, color)
	mesh.position = Vector3(0.0, LIFT_HEIGHT, 0.0)
	add_child(mesh)
	# Вывеска с именем — ориентир при тестировании подбора.
	var label := Label3D.new()
	label.text = "%s x%d" % [display_name, count] if count > 1 else display_name
	label.position = Vector3(0.0, LIFT_HEIGHT + LABEL_HEIGHT, 0.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.01
	label.font_size = 22
	label.outline_size = 8
	label.modulate = Color(1.0, 1.0, 1.0, 1.0)
	add_child(label)
	# Зона пересечения (r=0.5) — под будущий клик-подбор, сейчас подбор по E.
	var area := Area3D.new()
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.5
	shape.shape = sphere
	area.add_child(shape)
	add_child(area)
