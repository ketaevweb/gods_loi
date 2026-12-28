# class_name ForestBuilder — статический строитель лесной локации (P5):
# поляна, деревья, тропа, ручей, камни. Геометрия из landmarks; коллизии —
# только пол (деревья/камни проходимы-плейсхолдеры, решение P5: не мешают
# playtest-переходам; в P6 с врагами пересмотрим).
class_name ForestBuilder
extends RefCounted

const FLOOR_COLOR: Color = Color(0.28, 0.42, 0.24)
const PATH_COLOR: Color = Color(0.52, 0.4, 0.26)
const STREAM_COLOR: Color = Color(0.3, 0.55, 0.75)
const ROCK_COLOR: Color = Color(0.45, 0.45, 0.43)
const TREE_TRUNK_COLOR: Color = Color(0.34, 0.24, 0.14)
const TREE_CROWN_COLOR: Color = Color(0.18, 0.38, 0.16)


static func build(data: LocationData, root: Node3D) -> Array[OmniLight3D]:
        var lamps: Array[OmniLight3D] = []
        for landmark in data.landmarks:
                var type := String(landmark.get("type", ""))
                var pos := LocationData._vec3(landmark.get("position", [0, 0, 0]))
                var rot_y := deg_to_rad(float(landmark.get("rotation_y", 0.0)))
                match type:
                        "floor":
                                _add_flat(root, pos, _scale3(landmark), FLOOR_COLOR, true, rot_y)
                        "path", "stream":
                                _add_flat(root, pos, _scale3(landmark), PATH_COLOR if type == "path" else STREAM_COLOR, false, rot_y)
                        "tree":
                                _add_tree(root, pos, float(landmark.get("scale", 1.0)))
                        "rock":
                                _add_rock(root, pos, _scale3(landmark), rot_y)
                        _:
                                push_warning("ForestBuilder: неизвестный landmark '%s' — пропущен" % type)
        return lamps


static func _scale3(landmark: Dictionary) -> Vector3:
        var raw: Variant = landmark.get("scale", [1.0, 1.0, 1.0])
        if raw is Array:
                var arr: Array = raw
                if arr.size() >= 3:
                        return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
        return Vector3.ONE


## Плоский элемент (пол/тропа/ручей): бокс малой высоты; collide — коллизия.
## Как и в CastleBuilder: коллизия — ТОЛЬКО под StaticBody3D (баг P5).
static func _add_flat(root: Node3D, pos: Vector3, size: Vector3, color: Color,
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


## Дерево: цилиндр-ствол + сфера-крона (выше и уже замковых — «лесной» вид).
static func _add_tree(root: Node3D, pos: Vector3, tree_scale: float) -> void:
        var holder := Node3D.new()
        holder.position = pos
        root.add_child(holder)
        var trunk := MeshInstance3D.new()
        var trunk_mesh := CylinderMesh.new()
        trunk_mesh.top_radius = 0.16 * tree_scale
        trunk_mesh.bottom_radius = 0.3 * tree_scale
        trunk_mesh.height = 3.0 * tree_scale
        trunk_mesh.material = Assets.color_material(TREE_TRUNK_COLOR)
        trunk.mesh = trunk_mesh
        trunk.position = Vector3(0.0, 1.5 * tree_scale, 0.0)
        holder.add_child(trunk)
        var crown := MeshInstance3D.new()
        var crown_mesh := SphereMesh.new()
        crown_mesh.radius = 1.3 * tree_scale
        crown_mesh.height = 2.6 * tree_scale
        crown_mesh.material = Assets.color_material(TREE_CROWN_COLOR)
        crown.mesh = crown_mesh
        crown.position = Vector3(0.0, 3.9 * tree_scale, 0.0)
        holder.add_child(crown)


## Камень: приплюснутый серый бокс со случайным (детерминированным) поворотом.
static func _add_rock(root: Node3D, pos: Vector3, size: Vector3, rot_y: float) -> void:
        var holder := Node3D.new()
        holder.position = pos
        holder.rotation.y = rot_y
        root.add_child(holder)
        var mesh := Assets.placeholder_mesh(size, ROCK_COLOR)
        mesh.position = Vector3(0.0, size.y * 0.5, 0.0)
        holder.add_child(mesh)
