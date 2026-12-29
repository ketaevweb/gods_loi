# Autoload LocationManager — переходы между локациями и автосейв (P5).
# Правила проекта: без class_name; обращение по имени LocationManager.
# Порядок autoload (project.godot): ..., Game, ModalStack, LocationManager,
# BlackBox, SaveSystem, ... — manager создаёт сцены в рантайме, ссылки на
# BlackBox/SaveSystem валидны к моменту первого enter_location.
#
# АВТОСЕЙВ (мануал p.7 «every time you appear in a new location» — решение P5):
#   - вызывается на КАЖДЫЙ enter_location с is_from_load == false (в т.ч.
#     возврат в уже посещённую локацию — «появился» = каждый переход);
#   - при загрузке сейва (is_from_load == true) автосейв НЕ вызывается —
#     иначе бесконечный цикл «load -> autosave -> перезапись загруженного».
extends Node

var current_scene: LocationScene = null
var parent: Node = null                     # куда add_child (ставит WorldRoot/Main)
var unlocked_locations: Array[String] = []


func enter_location(id: String, is_from_load: bool = false) -> bool:
        var raw: Dictionary = DB.get_location(id)
        if raw.is_empty():
                push_warning("LocationManager: локация '%s' не найдена в locations.json" % id)
                return false
        if parent == null or not is_instance_valid(parent):
                push_warning("LocationManager: parent не назначен — локация '%s' не построена" % id)
                return false
        var data := LocationData.from_dict(raw)
        data.id = id
        # Прежняя сцена: free + отсоединение сигналов (обработчики живут на сцене).
        if current_scene != null and is_instance_valid(current_scene):
                current_scene.queue_free()
                current_scene = null
        var scene := LocationScene.new()
        scene.name = "LocationScene_" + id
        parent.add_child(scene)
        scene.build(data)
        current_scene = scene
        # Сигналы: выход -> новый переход; NPC/животные слушает WorldRoot.
        scene.exit_triggered.connect(_on_exit_triggered)
        # Игрок на спавн (если уже назначен; WorldRoot ставит сразу после build).
        if scene.player != null:
                scene.player.global_position = scene.get_spawn_point()
        # Состояние Game.
        Game.current_location = id
        # unlocked_locations — источник истины Game.world_flags (сериализуется
        # с сейвом): подстраховка на входе (основные точки — Game.new_game/
        # deserialize), затем текущая локация считается открытой.
        sync_from_flags()
        if not unlocked_locations.has(id):
                unlock_location(id)
        # Переход занимает время (решение P5: 10 игровых минут на реальный ПЕРЕХОД;
        # при загрузке сейва игрок уже «в» локации — время из сейва не трогаем).
        if not is_from_load:
                Game.advance_time(10)
        Events.location_changed.emit(id)
        BlackBox.log("location.enter", {"id": id, "from_load": is_from_load})
        # P8: reach-objectives активных квестов (вход в локацию — событие квеста).
        QuestManager.on_location_entered(id)
        # Автосейв: НЕ при загрузке (см. шапку файла). Флаг загрузки из Game гасим.
        Game._loading_from_save = false
        if not is_from_load:
                if SaveSystem.autosave():
                        BlackBox.log("autosave", {"reason": "location_enter", "id": id, "slot": SaveSystem.AUTOSAVE_SLOT})
        return true


func unlock_location(id: String) -> void:
        if not unlocked_locations.has(id):
                unlocked_locations.append(id)
                # Флаги — источник истины (едут с сейвом): синхронно с мутацией списка.
                serialize_state()
                BlackBox.log("location.unlock", {"id": id})


func get_unlocked_locations() -> Array[String]:
        return unlocked_locations.duplicate()


func is_unlocked(id: String) -> bool:
        return unlocked_locations.has(id)


# ---------- Сериализация (решение P5: список — в Game.world_flags) ----------

func serialize_state() -> void:
        Game.world_flags["unlocked_locations"] = unlocked_locations.duplicate()


func deserialize_state(d: Dictionary) -> void:
        unlocked_locations.clear()
        var raw: Variant = d.get("unlocked_locations", [])
        if raw is Array:
                for entry in raw:
                        var loc := String(entry)
                        if not loc.is_empty():
                                unlocked_locations.append(loc)


## Игра — источник истины (world_flags едут с сейвом): подтянуть список.
## Вызывается из Game.new_game() и Game.deserialize() — список всегда
## соответствует флагам ДО первого enter_location (иначе serialize_state
## из Game.serialize затирал бы флаги пустым списком — баг, пойманный
## тестом фикстур P5).
func sync_from_flags() -> void:
        var raw: Variant = Game.world_flags.get("unlocked_locations", null)
        if raw is Array:
                deserialize_state(Game.world_flags)


# ---------- Внутреннее ----------

func _on_exit_triggered(to_location_id: String) -> void:
        # Переход только через выход в мире (решение P5, как в оригинале):
        # клик по карте мира НЕ телепортирует.
        enter_location(to_location_id, false)
