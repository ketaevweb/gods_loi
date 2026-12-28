# class_name CharacterPreviewModel — плейсхолдер-модель героя для 3D-превью.
# Используется InventoryWindow (стр. 11: 3D-preview слева) и PreviewWindow
# (стр. 11 Preview: «вид реального персонажа»). Капсула цвета портрета
# (data.portrait_color) + цветные боксы на местах надетых слотов; слот пуст —
# бокса нет. Обновляется при equip/unequip (вызов rebuild по inventory_changed).
# Реальные GLB-модели (data.model_path) подключатся на P5+ — правило 5 проекта.
class_name CharacterPreviewModel
extends Node3D

# Геометрия и цвет бокса по слоту (одна карта на оба окна — решение P4).
const SLOT_BOXES: Dictionary = {
	"weapon": {"offset": Vector3(0.42, 1.0, 0.1), "size": Vector3(0.14, 0.62, 0.14), "color": Color(0.85, 0.3, 0.25)},
	"shield": {"offset": Vector3(-0.45, 1.05, 0.05), "size": Vector3(0.08, 0.5, 0.36), "color": Color(0.55, 0.58, 0.62)},
	"armor": {"offset": Vector3(0.0, 1.1, 0.0), "size": Vector3(0.6, 0.62, 0.4), "color": Color(0.3, 0.45, 0.75)},
	"helmet": {"offset": Vector3(0.0, 1.66, 0.0), "size": Vector3(0.42, 0.28, 0.42), "color": Color(0.25, 0.35, 0.6)},
	"boots": {"offset": Vector3(0.0, 0.16, 0.0), "size": Vector3(0.4, 0.28, 0.34), "color": Color(0.5, 0.38, 0.25)},
	"gloves": {"offset": Vector3(0.44, 1.0, 0.0), "size": Vector3(0.14, 0.2, 0.16), "color": Color(0.62, 0.5, 0.35)},
	"artifact1": {"offset": Vector3(-0.28, 1.45, 0.24), "size": Vector3(0.12, 0.12, 0.12), "color": Color(0.75, 0.62, 0.25)},
	"artifact2": {"offset": Vector3(0.28, 1.45, 0.24), "size": Vector3(0.12, 0.12, 0.12), "color": Color(0.72, 0.45, 0.8)},
}


## Полностью пересобрать модель под персонажа (null -> пустая капсула-заглушка).
func rebuild(ch: Character) -> void:
	for child in get_children():
		child.queue_free()
	if ch == null:
		return
	var capsule := MeshInstance3D.new()
	var capsule_mesh := CapsuleMesh.new()
	capsule_mesh.radius = 0.3
	capsule_mesh.height = 1.7
	capsule.mesh = capsule_mesh
	capsule.material_override = Assets.color_material(ch.data.portrait_color)
	capsule.position = Vector3(0.0, 0.9, 0.0)
	add_child(capsule)
	for slot in ch.equipment.SLOT_ORDER:
		var item_id := ch.equipment.get_equipped(String(slot))
		if item_id.is_empty():
			continue
		var def: Dictionary = SLOT_BOXES.get(String(slot), {})
		if def.is_empty():
			continue
		var box := Assets.placeholder_mesh(def["size"], def["color"])
		box.position = def["offset"]
		add_child(box)
