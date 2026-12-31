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

const FAST_TRAVEL_MINUTES: int = 240  # P13: 4 игровых часа на переход (решение P13)

var current_scene: LocationScene = null
var parent: Node = null                     # куда add_child (ставит WorldRoot/Main)
var unlocked_locations: Array[String] = []


func enter_location(id: String, is_from_load: bool = false, travel_minutes: int = 10) -> bool:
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
        # P13 BLOCK 2: посещённые локации (fast travel) — вход фиксируется в
        # world_flags (едут с сейвом). При загрузке сейва локация из сейва —
        # уже посещённая (deserialize ставит default [current_location]).
        add_visited(id)
        # Переход занимает время (решение P5: 10 игровых минут на реальный ПЕРЕХОД;
        # fast travel — FAST_TRAVEL_MINUTES, параметр travel_minutes; при загрузке
        # сейва игрок уже «в» локации — время из сейва не трогаем).
        if not is_from_load:
                Game.advance_time(travel_minutes)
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


# ---------- P13 BLOCK 2: посещённые локации и fast travel ----------

## Фиксирует посещение локации (idempotent), зеркало — Game.world_flags.
func add_visited(id: String) -> void:
        var visited: Array = Game.world_flags.get("visited_locations", [])
        if visited.has(id):
                return
        visited.append(id)
        Game.world_flags["visited_locations"] = visited
        BlackBox.log("location.visited", {"id": id})


func is_visited(id: String) -> bool:
        var visited: Variant = Game.world_flags.get("visited_locations", null)
        return visited is Array and (visited as Array).has(id)


## P13 BLOCK 2: можно ли fast travel в `to`. reason: "" | "already_here" |
## "not_visited" | "not_unlocked" | "unknown" | "in_battle" | "modal_open".
## ignore_modal — окно-инициатор (WorldMapWindow сам модал: его НЕ считаем
## блокирующим); null — строгая проверка (тесты).
func can_fast_travel(to: String, ignore_modal: Node = null) -> Dictionary:
        if Game.in_battle:
                return {"ok": false, "reason": "in_battle"}
        if DB.get_location(to).is_empty():
                return {"ok": false, "reason": "unknown"}
        if to == Game.current_location:
                return {"ok": false, "reason": "already_here"}
        # Порядок решений P13: семантика цели (already_here/not_visited) важнее
        # состояния окна — карта показывает «Вы здесь» независимо от других модалов.
        if ModalStack.is_any_open() and ModalStack.top() != ignore_modal:
                return {"ok": false, "reason": "modal_open"}
        if not is_unlocked(to):
                return {"ok": false, "reason": "not_unlocked"}
        if not is_visited(to):
                return {"ok": false, "reason": "not_visited"}
        return {"ok": true, "reason": ""}


## P13 BLOCK 2: быстрый переход в ПОСЕЩЁННУЮ локацию: 4 игровых часа,
## автосейв (enter_location, is_from_load=false) — мануал p.7. Время —
## ЕДИНСТВЕННАЯ цена (решение P13: припасы не тратим отдельно — расход
## еды/воды идёт через advance_time, см. QOL.md).
func fast_travel(to: String, ignore_modal: Node = null) -> bool:
        var check := can_fast_travel(to, ignore_modal)
        if not bool(check.get("ok", false)):
                BlackBox.log("fast_travel.blocked", {"to": to, "reason": String(check.get("reason", "?"))})
                return false
        var from := Game.current_location
        # Время тратит enter_location(travel_minutes=FAST_TRAVEL_MINUTES) —
        # ОДИН раз (двойной advance_time = 8 часов — баг, пойманный при ревью).
        var ok := enter_location(to, false, FAST_TRAVEL_MINUTES)
        if ok:
                BlackBox.log("fast_travel", {"from": from, "to": to, "hours": int(FAST_TRAVEL_MINUTES / 60)})
        return ok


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
