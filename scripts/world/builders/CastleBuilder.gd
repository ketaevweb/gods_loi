# class_name CastleBuilder — статический строитель замка по landmarks из
# locations.json (P5, мануал p.8: стены, ворота, башни, донжон, красные знамёна,
# фонари, деревья, трава). Только геометрия: NPC/врагов/животных/выходы спавнит
# LocationScene. Стены/пол — с коллизией (игрок не проходит сквозь стены),
# знамёна/трава/створки ворот — визуальные.
class_name CastleBuilder
extends RefCounted

const FLOOR_COLOR: Color = Color(0.36, 0.42, 0.33)
const WALL_COLOR: Color = Color(0.55, 0.53, 0.48)
const GATE_COLOR: Color = Color(0.4, 0.3, 0.18)
const TOWER_COLOR: Color = Color(0.5, 0.48, 0.44)
const KEEP_COLOR: Color = Color(0.52, 0.5, 0.46)
const ROOF_COLOR: Color = Color(0.35, 0.22, 0.16)
const BANNER_COLOR: Color = Color(0.7, 0.15, 0.12)
const LAMP_POST_COLOR: Color = Color(0.25, 0.2, 0.15)
const LAMP_LIGHT_COLOR: Color = Color(1.0, 0.85, 0.6)
const TREE_TRUNK_COLOR: Color = Color(0.4, 0.28, 0.16)
const TREE_CROWN_COLOR: Color = Color(0.25, 0.45, 0.2)
const GRASS_COLOR: Color = Color(0.3, 0.5, 0.26)


## Построить геометрию локации в root. Возвращает список OmniLight3D фонарей
## (для day/night — дублируется группой "lamps").
static func build(data: LocationData, root: Node3D) -> Array[OmniLight3D]:
        var lamps: Array[OmniLight3D] = []
        for landmark in data.landmarks:
                var type := String(landmark.get("type", ""))
                var pos := LocationData._vec3(landmark.get("position", [0, 0, 0]))
                var rot_y := deg_to_rad(float(landmark.get("rotation_y", 0.0)))
                match type:
                        "floor":
                                _add_box(root, pos, _scale3(landmark), FLOOR_COLOR, true, rot_y)
                        "wall":
                                _add_box(root, pos, _scale3(landmark), WALL_COLOR, true, rot_y)
                        "gate":
                                _add_box(root, pos, _scale3(landmark), GATE_COLOR, false, rot_y)
                        "tower":
                                _add_cylinder(root, pos, _scale3(landmark), TOWER_COLOR, true)
                        "keep":
                                _add_box(root, pos, _scale3(landmark), KEEP_COLOR, true, rot_y)
                        "roof":
                                _add_box(root, pos, _scale3(landmark), ROOF_COLOR, false, rot_y)
                        "banner":
                                _add_banner(root, pos, _scale3(landmark), rot_y)
                        "lamp":
                                lamps.append(_add_lamp(root, pos, _scale3(landmark)))
                        "tree":
                                _add_tree(root, pos, float(landmark.get("scale", 1.0)))
                        "grass_border":
                                _add_box(root, pos, _scale3(landmark), GRASS_COLOR, false, rot_y)
                        _:
                                push_warning("CastleBuilder: неизвестный landmark '%s' — пропущен" % type)
        return lamps


# ---------- Помощники ----------

static func _scale3(landmark: Dictionary) -> Vector3:
        var raw: Variant = landmark.get("scale", [1.0, 1.0, 1.0])
        if raw is Array:
                var arr: Array = raw
                if arr.size() >= 3:
                        return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
                if arr.size() == 1:
                        return Vector3.ONE * float(arr[0])
        return Vector3.ONE * float(raw)


## Бокс-плейсхолдер; collide — со StaticBody3D/BoxShape3D (стены/пол/донжон).
## ВАЖНО (баг P5, пойман скриншотами): CollisionShape3D обязан быть ребёнком
## СТАТИЧЕСКОГО ТЕЛА — под обычным Node3D коллизия НЕ работает, и игрок
## проваливается сквозь пол (в headless-тестах не видно — только визуально).
static func _add_box(root: Node3D, pos: Vector3, size: Vector3, color: Color,
                collide: bool, rot_y: float = 0.0) -> void:
        var holder: Node3D = StaticBody3D.new() if collide else Node3D.new()
        holder.position = pos
        holder.rotation.y = rot_y
        root.add_child(holder)
        var mesh := Assets.placeholder_mesh(size, color)
        holder.add_child(mesh)
        if collide:
                var shape := CollisionShape3D.new()
                var box := BoxShape3D.new()
                box.size = size
                shape.shape = box
                holder.add_child(shape)


static func _add_cylinder(root: Node3D, pos: Vector3, size: Vector3, color: Color, collide: bool) -> void:
        var holder: Node3D = StaticBody3D.new() if collide else Node3D.new()
        holder.position = pos
        root.add_child(holder)
        var mesh_instance := MeshInstance3D.new()
        var mesh := CylinderMesh.new()
        mesh.top_radius = size.x
        mesh.bottom_radius = size.x
        mesh.height = size.y
        mesh_instance.mesh = mesh
        mesh_instance.material_override = Assets.color_material(color)
        holder.add_child(mesh_instance)
        if collide:
                var shape := CollisionShape3D.new()
                var cyl := CylinderShape3D.new()
                cyl.radius = size.x
                cyl.height = size.y
                shape.shape = cyl
                holder.add_child(shape)


## Знамя: вертикальный красный QuadMesh (двусторонний — видно с обеих сторон).
static func _add_banner(root: Node3D, pos: Vector3, size: Vector3, rot_y: float) -> void:
        var holder := Node3D.new()
        holder.position = pos
        holder.rotation.y = rot_y
        root.add_child(holder)
        var quad := QuadMesh.new()
        quad.size = Vector2(size.x, size.y)
        var mesh_instance := MeshInstance3D.new()
        mesh_instance.mesh = quad
        var mat := Assets.color_material(BANNER_COLOR)
        mat.cull_mode = BaseMaterial3D.CULL_DISABLED
        mesh_instance.material_override = mat
        holder.add_child(mesh_instance)


## Фонарь: тёмный столб + тёплая «лампа» + OmniLight3D (группа lamps).
static func _add_lamp(root: Node3D, pos: Vector3, size: Vector3) -> OmniLight3D:
        var holder := Node3D.new()
        holder.position = pos
        root.add_child(holder)
        var post := Assets.placeholder_mesh(size, LAMP_POST_COLOR)
        post.position = Vector3(0.0, size.y * 0.5, 0.0)
        holder.add_child(post)
        var bulb := Assets.placeholder_mesh(Vector3(0.3, 0.3, 0.3), LAMP_LIGHT_COLOR)
        bulb.position = Vector3(0.0, size.y + 0.15, 0.0)
        holder.add_child(bulb)
        var light := OmniLight3D.new()
        light.position = Vector3(0.0, size.y + 0.4, 0.0)
        light.light_color = LAMP_LIGHT_COLOR
        light.light_energy = 1.2
        light.omni_range = 8.0
        light.shadow_enabled = false
        light.visible = false  # день: фонари выключены (DayNight включает)
        holder.add_child(light)
        light.add_to_group("lamps")
        return light


## Дерево: ствол-цилиндр + крона-сфера.
static func _add_tree(root: Node3D, pos: Vector3, tree_scale: float) -> void:
        var holder := Node3D.new()
        holder.position = pos
        root.add_child(holder)
        var trunk := MeshInstance3D.new()
        var trunk_mesh := CylinderMesh.new()
        trunk_mesh.top_radius = 0.18 * tree_scale
        trunk_mesh.bottom_radius = 0.25 * tree_scale
        trunk_mesh.height = 2.2 * tree_scale
        trunk_mesh.material = Assets.color_material(TREE_TRUNK_COLOR)
        trunk.mesh = trunk_mesh
        trunk.position = Vector3(0.0, 1.1 * tree_scale, 0.0)
        holder.add_child(trunk)
        var crown := MeshInstance3D.new()
        var crown_mesh := SphereMesh.new()
        crown_mesh.radius = 1.1 * tree_scale
        crown_mesh.height = 2.2 * tree_scale
        crown_mesh.material = Assets.color_material(TREE_CROWN_COLOR)
        crown.mesh = crown_mesh
        crown.position = Vector3(0.0, 2.9 * tree_scale, 0.0)
        holder.add_child(crown)
