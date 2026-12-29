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
var display_name: String = ""   # локализуется в setup (P10)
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
        # P10: имя сундука локализуется на точке создания (канон в def).
        display_name = Loc.t(name_text)
        items = loot
        if is_inside_tree():
                _build_visuals()


## Полный ключ открытости — уникален по локации (chest_id задаётся в locations.json).
func flag_key() -> String:
        return "%s#%s" % [Game.current_location, chest_id]


func _build_visuals() -> void:
        # Пересборка (setup после _ready в LocationScene._build_chests): старые
        # узлы сносим — иначе остаются дубли меток с текстом "Chest" по умолчанию
        # (поймано тестом test_p8_microfixes: get_node("NameLabel") брал ПЕРВУЮ,
        # устаревшую метку).
        for child_name in ["Body", "NameLabel", "InfoLabel"]:
                var old := get_node_or_null(NodePath(child_name))
                if old != null:
                        remove_child(old)
                        old.queue_free()
        var body := StaticBody3D.new()
        body.name = "Body"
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
        # ФИКС P8 (BLOCK 0.1): НАЗВАНИЕ и ПОДСКАЗКА — ДВА Label3D на разных
        # высотах. Претензия приёмки P7: один совмещённый Label3D выглядел как
        # наложение «Storage chest» + «E — open». Название на Y+0.6 (крупно,
        # золотое), подсказка на Y+1.05 (мельче, серо-золотая) — читается по
        # отдельности под любым углом.
        var name_label := Label3D.new()
        name_label.name = "NameLabel"
        name_label.text = display_name if not display_name.is_empty() else Loc.t("Chest")
        name_label.position = Vector3(0.0, 0.6, 0.0)
        name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        name_label.pixel_size = 0.01
        name_label.font_size = 20
        name_label.outline_size = 6
        name_label.modulate = Color(0.95, 0.85, 0.55) if not opened else Color(0.6, 0.58, 0.52)
        add_child(name_label)
        var hint_label := Label3D.new()
        hint_label.name = "InfoLabel"
        hint_label.text = Loc.t("E — %s") % (Loc.t("inspect") if opened else Loc.t("open"))
        hint_label.position = Vector3(0.0, 1.05, 0.0)
        hint_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        hint_label.pixel_size = 0.01
        hint_label.font_size = 14
        hint_label.outline_size = 5
        hint_label.modulate = Color(0.85, 0.8, 0.6) if not opened else Color(0.55, 0.55, 0.5)
        add_child(hint_label)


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
