# class_name Chest — сундук локации (P7, BLOCK 0.4: замена P4-тестовых предметов
# на земле; атмосферный объект и точка лута для будущих квестов P8).
# Взаимодействие: E рядом — WorldRoot находит ближайший через
# LocationScene.nearest_chest; лут уходит активному герою (weight-гейт),
# «открыт» пишется в Game.world_flags["chests_opened"] — переживает сейв/лоад.
# Визуал: плейсхолдер-бокс (дерево) + Label3D «— E: open» (правило 5 проекта).
class_name Chest
extends Node3D

const INTERACT_RADIUS: float = 2.2

var chest_id: String = ""
var display_name: String = "Chest"
var items: Array[Dictionary] = []        # [{item_id, count}] — лут первого открытия
var interact_radius: float = INTERACT_RADIUS
var opened: bool = false

const COLOR_CLOSED := Color(0.45, 0.32, 0.16)
const COLOR_OPENED := Color(0.3, 0.24, 0.14)


func _ready() -> void:
        add_to_group("chests")
        _build_visuals()


func setup(id: String, name_text: String, loot: Array[Dictionary]) -> void:
        chest_id = id
        display_name = name_text
        items = loot
        if is_inside_tree():
                _build_visuals()


## Полный ключ открытости — уникален по локации (chest_id задаётся в locations.json).
func flag_key() -> String:
        return "%s#%s" % [Game.current_location, chest_id]


func _build_visuals() -> void:
        var body := StaticBody3D.new()
        var shape := CollisionShape3D.new()
        var box := BoxShape3D.new()
        box.size = Vector3(0.9, 0.6, 0.6)
        shape.shape = box
        shape.position = Vector3(0.0, 0.3, 0.0)
        body.add_child(shape)
        var color := COLOR_OPENED if opened else COLOR_CLOSED
        var visual := Assets.placeholder_mesh(Vector3(0.9, 0.6, 0.6), color)
        visual.position = Vector3(0.0, 0.3, 0.0)
        body.add_child(visual)
        add_child(body)
        var label := Label3D.new()
        label.name = "InfoLabel"
        label.text = "%s — E: %s" % [display_name, "opened" if opened else "open"]
        label.position = Vector3(0.0, 1.0, 0.0)
        label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        label.pixel_size = 0.01
        label.font_size = 18
        label.outline_size = 6
        label.modulate = Color(0.9, 0.85, 0.6) if not opened else Color(0.6, 0.6, 0.6)
        add_child(label)


## Открытие: лут в инвентарь активного героя. Возвращает список непоместившегося
## (сундук остаётся «открытым», недоставленное теряется — как loot в бою, решение
## P7 по аналогии с BattleManager.lost_loot).
func open_for(character: Character) -> Array[Dictionary]:
        var lost: Array[Dictionary] = []
        if not opened:
                opened = true
                Game.world_flags["chests_opened"] = Game.world_flags.get("chests_opened", [])
                var opened_list: Array = Game.world_flags["chests_opened"]
                if not opened_list.has(flag_key()):
                        opened_list.append(flag_key())
                BlackBox.log("chest.open", {"chest": chest_id, "location": Game.current_location})
        for entry in items:
                var item_id := String(entry.get("item_id", ""))
                var count := int(entry.get("count", 1))
                if character.add_to_inventory(item_id, count):
                        BlackBox.log("chest.loot", {"chest": chest_id, "item": item_id, "count": count, "ok": true})
                else:
                        lost.append({"item_id": item_id, "count": count})
                        push_warning("Chest: инвентарь полон — '%s' x%d потеряно" % [item_id, count])
                        BlackBox.log("chest.loot", {"chest": chest_id, "item": item_id, "ok": false})
        _build_visuals()  # перекрасить + подпись "opened"
        return lost
