# class_name LocationData — описание локации (P5).
# Источник данных — res://data/locations.json (формат {id: {...}}).
# Все векторные поля в JSON — массивы [x, y, z] / [x, y]; парсинг здесь,
# чтобы строители и сцена работали с типами Godot.
# to_dict/from_dict симметричны — поле используется тестами и будущими
# инструментами (генерация локаций, обмен с редактором).
class_name LocationData
extends Resource

var id: String = ""
var display_name: String = ""
var description: String = ""
var map_position: Vector2 = Vector2(0.5, 0.5)      # 0..1 на карте мира (мануал p.8)
var is_unlocked_by_default: bool = false
var spawn_point: Vector3 = Vector3.ZERO
var exits: Array[Dictionary] = []                  # {to_location, position, radius, label}
var npcs: Array[Dictionary] = []                   # {id, position, rotation_y, dialogue_id}
var enemies: Array[Dictionary] = []                # {id, count, positions} — заглушки боя (P6)
var animals: Array[Dictionary] = []                # {type, count, positions} — животные SE (p.4)
var landmarks: Array[Dictionary] = []              # {type, position, rotation_y, scale}
var ground_items: Array[Dictionary] = []           # {item_id, count, position} (P4 pickup живёт тут)
var chests: Array[Dictionary] = []                 # P7: {id, display_name, position, items} — сундуки
var spawn_yaw: float = 0.0                         # P7 (BLOCK 0.5): взгляд при спавне (рад)
var spawn_pitch: float = 0.0                       # P7: наклон камеры при спавне (рад)
var music_path: String = ""                        # нет файла — Audio игнорирует (правило 5)
var ambient_color: Color = Color(0.5, 0.6, 0.8)    # тёплый замок / холодный лес
var time_locked: bool = false                      # подземелья: время не идёт (решение P5)
var builder: String = "castle"                     # "castle" | "forest"


static func from_dict(raw: Dictionary) -> LocationData:
        var data := LocationData.new()
        data.id = String(raw.get("id", ""))
        data.display_name = String(raw.get("display_name", data.id))
        data.description = String(raw.get("description", ""))
        data.map_position = _vec2(raw.get("map_position", [0.5, 0.5]))
        data.is_unlocked_by_default = bool(raw.get("is_unlocked_by_default", false))
        data.spawn_point = _vec3(raw.get("spawn_point", [0, 0, 0]))
        data.exits = _dict_array(raw.get("exits", []))
        data.npcs = _dict_array(raw.get("npcs", []))
        data.enemies = _dict_array(raw.get("enemies", []))
        data.animals = _dict_array(raw.get("animals", []))
        data.landmarks = _dict_array(raw.get("landmarks", []))
        data.ground_items = _dict_array(raw.get("ground_items", []))
        data.chests = _dict_array(raw.get("chests", []))
        data.spawn_yaw = float(raw.get("spawn_yaw", 0.0))
        data.spawn_pitch = float(raw.get("spawn_pitch", 0.0))
        data.music_path = String(raw.get("music_path", ""))
        var ambient: Variant = raw.get("ambient_color", null)
        if ambient is Array and (ambient as Array).size() >= 3:
                data.ambient_color = Color(
                                float(ambient[0]), float(ambient[1]), float(ambient[2]))
        data.time_locked = bool(raw.get("time_locked", false))
        data.builder = String(raw.get("builder", "castle"))
        return data


func to_dict() -> Dictionary:
        return {
                "id": id,
                "display_name": display_name,
                "description": description,
                "map_position": [map_position.x, map_position.y],
                "is_unlocked_by_default": is_unlocked_by_default,
                "spawn_point": [spawn_point.x, spawn_point.y, spawn_point.z],
                "exits": exits,
                "npcs": npcs,
                "enemies": enemies,
                "animals": animals,
                "landmarks": landmarks,
                "ground_items": ground_items,
                "chests": chests,
                "spawn_yaw": spawn_yaw,
                "spawn_pitch": spawn_pitch,
                "music_path": music_path,
                "ambient_color": [ambient_color.r, ambient_color.g, ambient_color.b],
                "time_locked": time_locked,
                "builder": builder,
        }


static func _vec3(value: Variant) -> Vector3:
        var arr: Array = value if value is Array else []
        if arr.size() < 3:
                return Vector3.ZERO
        return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))


## P10: локализованное имя локации (Loc.d; en -> канон из locations.json).
func loc_name() -> String:
        return Loc.d("locations", id, "display_name", display_name)


## P10: локализованное описание.
func loc_description() -> String:
        return Loc.d("locations", id, "description", description)


static func _vec2(value: Variant) -> Vector2:
        var arr: Array = value if value is Array else []
        if arr.size() < 2:
                return Vector2.ZERO
        return Vector2(float(arr[0]), float(arr[1]))


## JSON-массив -> Array[Dictionary]; не-словари пропускаются с warning.
static func _dict_array(value: Variant) -> Array[Dictionary]:
        var result: Array[Dictionary] = []
        if not (value is Array):
                return result
        for entry in value:
                if entry is Dictionary:
                        result.append(entry)
                else:
                        push_warning("LocationData: элемент списка не Dictionary — пропущен")
        return result
