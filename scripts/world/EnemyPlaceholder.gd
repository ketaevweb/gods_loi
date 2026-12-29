# class_name EnemyPlaceholder — враг на карте мира (P6; преемник заглушки P5).
# Плейсхолдер-модель по EnemyData (цвет/размер из enemies.json) + Label3D.
# Интеракция E → WorldRoot.start_battle_for_enemy() (бой — отдельная сцена).
# После победы узел удаляется из LocationScene; при повторном входе в локацию
# враги респавнятся из locations.json (решение P6 — поведение «как в RPG»;
# персистентность убитых — P8, world_flags).
class_name EnemyPlaceholder
extends Node3D

var enemy_id: String = ""
var display_name: String = ""
var interact_radius: float = 2.2


func setup(id: String, name_override: String = "") -> void:
        enemy_id = id
        var raw: Dictionary = DB.get_enemy(id)
        var size := Vector3(0.6, 0.4, 0.9)
        var color := Color(0.45, 0.25, 0.2)
        if raw.is_empty():
                push_warning("EnemyPlaceholder: враг '%s' не найден в enemies.json — плейсхолдер по умолчанию" % id)
                display_name = id.capitalize()
        else:
                display_name = Loc.d("enemies", id, "display_name", String(raw.get("display_name", id))) \
                                if name_override.is_empty() else name_override
                var data := EnemyData.from_dict(raw)
                size = data.model_size
                color = data.model_color
        var mesh := Assets.placeholder_mesh(size, color)
        mesh.position = Vector3(0.0, size.y * 0.5, 0.0)
        add_child(mesh)
        var label := Label3D.new()
        label.text = Loc.t("%s — E: battle") % display_name
        label.position = Vector3(0.0, size.y + 0.5, 0.0)
        label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        label.pixel_size = 0.01
        label.font_size = 18
        label.outline_size = 6
        label.modulate = Color(0.95, 0.6, 0.55)
        add_child(label)
        add_to_group("enemies")
