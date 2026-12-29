# class_name LocationScene — живая локация (P5): среда, геометрия строителя,
# выходы, NPC, враги-заглушки, животные, предметы на земле, день/ночь.
# Владелец ввода — WorldRoot (решение P5: единая точка _unhandled_input
# сохраняет дисциплину Esc-иерархии P3/P4); сцена даёт запросы nearest_* и
# СИГНАЛЫ exit_triggered / npc_interacted / animal_interacted.
class_name LocationScene
extends Node3D

signal exit_triggered(to_location_id: String)
signal npc_interacted(npc_id: String)
signal animal_interacted(node: Node3D)
signal enemy_interacted(node: EnemyPlaceholder)  # P6: интеракция E с врагом -> бой

var location_data: LocationData
var player: CharacterBody3D = null       # назначает WorldRoot после сборки
var world_env: WorldEnvironment = null
var env: Environment = null
var sun: DirectionalLight3D = null
var lamps: Array[OmniLight3D] = []
var npcs: Array[NPC] = []
var chests_spawned: Array[Chest] = []             # P7: сундуки локации (BLOCK 0.4)
var animals: Array[Animal] = []
var enemies_spawned: Array[Node3D] = []          # P6: EnemyPlaceholder вместо заглушек
var exits: Array[Dictionary] = []        # {area, to_location, radius, label}


## Собрать локацию по данным DB. Безопасно вызывать до add_child.
func build(data: LocationData) -> void:
        location_data = data
        _build_environment()
        _build_geometry()
        _build_exits()
        _build_npcs()
        _build_enemies()
        _build_animals()
        _build_ground_items()
        _build_chests()
        # P8: метки квестодателей «!»/«?» над NPC по состоянию квестов
        # (сцена передаётся явно — current_scene ещё не назначен при build).
        QuestManager.update_npc_markers(self)


func get_spawn_point() -> Vector3:
        return location_data.spawn_point if location_data != null else Vector3.ZERO


func _process(_delta: float) -> void:
        # День/ночь пересчитывается каждый кадр (дёшево: несколько присваиваний).
        if location_data != null and not location_data.time_locked:
                DayNight.apply(sun, env, lamps, Game.time_minutes)


# ---------- Сборка ----------

func _build_environment() -> void:
        var sky_material := ProceduralSkyMaterial.new()
        var sky := Sky.new()
        sky.sky_material = sky_material
        env = Environment.new()
        env.background_mode = Environment.BG_SKY
        env.sky = sky
        # Ambient управляется формулами DayNight (цвет/энергия по времени).
        env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
        env.ambient_light_color = DayNight.AMBIENT_DAY
        env.ambient_light_energy = 1.0
        env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
        world_env = WorldEnvironment.new()
        world_env.environment = env
        add_child(world_env)
        sun = DirectionalLight3D.new()
        sun.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
        sun.shadow_enabled = true
        add_child(sun)


func _build_geometry() -> void:
        match location_data.builder:
                "castle":
                        lamps = CastleBuilder.build(location_data, self)
                "forest":
                        lamps = ForestBuilder.build(location_data, self)
                _:
                        push_warning("LocationScene: неизвестный builder '%s' — пустая поляна" % location_data.builder)
                        lamps = []


func _build_exits() -> void:
        for exit_def in location_data.exits:
                var pos := LocationData._vec3(exit_def.get("position", [0, 0, 0]))
                var radius := float(exit_def.get("radius", 3.0))
                var label_text := String(exit_def.get("label", ""))
                var to_location := String(exit_def.get("to_location", ""))
                var area := Area3D.new()
                area.position = pos
                var shape := CollisionShape3D.new()
                var sphere := SphereShape3D.new()
                sphere.radius = radius
                shape.shape = sphere
                area.add_child(shape)
                add_child(area)
                if not label_text.is_empty():
                        var label := Label3D.new()
                        label.text = label_text
                        label.position = pos + Vector3(0.0, 2.4, 0.0)
                        label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
                        label.pixel_size = 0.01
                        label.font_size = 26
                        label.outline_size = 8
                        label.modulate = Color(0.95, 0.85, 0.5)
                        add_child(label)
                exits.append({
                        "area": area,
                        "to_location": to_location,
                        "radius": radius,
                        "label": label_text,
                })


func _build_npcs() -> void:
        for npc_def in location_data.npcs:
                var npc := NPC.new()
                npc.setup(
                                String(npc_def.get("id", "")),
                                Loc.d("npcs", String(npc_def.get("id", "?")), "display_name",
                                                String(npc_def.get("display_name", String(npc_def.get("id", "?"))))),
                                String(npc_def.get("dialogue_id", "")))
                npc.position = LocationData._vec3(npc_def.get("position", [0, 0, 0]))
                npc.rotation = Vector3(0.0, deg_to_rad(float(npc_def.get("rotation_y", 0.0))), 0.0)
                # P7: NPC может быть торговцем/мастером (trader_id из traders.json).
                npc.set_trader(String(npc_def.get("trader_id", "")))
                add_child(npc)
                npcs.append(npc)


## Враги — P6: EnemyPlaceholder с данными enemies.json (цвет/размер/имя).
## Интеракция E -> сигнал enemy_interacted -> WorldRoot запускает бой.
func _build_enemies() -> void:
        for enemy_def in location_data.enemies:
                var positions: Array = enemy_def.get("positions", [])
                for raw_pos in positions:
                        var pos := LocationData._vec3(raw_pos)
                        var enemy := EnemyPlaceholder.new()
                        add_child(enemy)
                        enemy.setup(String(enemy_def.get("id", "enemy")))
                        enemy.position = pos
                        enemies_spawned.append(enemy)


func _build_animals() -> void:
        for animal_def in location_data.animals:
                var type := String(animal_def.get("type", "chicken"))
                var positions: Array = animal_def.get("positions", [])
                for raw_pos in positions:
                        var pos := LocationData._vec3(raw_pos)
                        var animal := Animal.new()
                        add_child(animal)
                        animal.configure(type, pos, 4.0)
                        animals.append(animal)


## P7 (BLOCK 0.4): сундуки из locations.json. Открытость переживает сейв
## (Game.world_flags.chests_opened) — восстановление здесь при (пере)строении.
func _build_chests() -> void:
        var opened_list: Array = Game.world_flags.get("chests_opened", [])
        for chest_def in location_data.chests:
                var chest := Chest.new()
                add_child(chest)
                var loot: Array[Dictionary] = []
                for entry in chest_def.get("items", []):
                        if entry is Dictionary:
                                loot.append({"item_id": String(entry.get("item_id", "")),
                                                "count": int(entry.get("count", 1))})
                chest.setup(String(chest_def.get("id", "chest")),
                                String(chest_def.get("display_name", "Chest")), loot)
                chest.position = LocationData._vec3(chest_def.get("position", [0, 0, 0]))
                var key := "%s#%s" % [location_data.id, chest.chest_id]
                if opened_list.has(key):
                        chest.opened = true
                chests_spawned.append(chest)


## Ближайший закрытый ИЛИ открытый сундук в радиусе interact (E открывает заново
## только лут-часть; открытый сундук больше не даёт предметов — открытость
## проверяет сам Chest.open_for: items выдаются один раз за игру).
func nearest_chest(from_position: Vector3, radius: float = 2.4) -> Chest:
        var best: Chest = null
        var best_dist := radius
        for chest in chests_spawned:
                if not is_instance_valid(chest):
                        continue
                var dist := from_position.distance_to(chest.global_position)
                if dist <= chest.interact_radius and dist < best_dist:
                        best_dist = dist
                        best = chest
        return best


func _build_ground_items() -> void:
        for item_def in location_data.ground_items:
                var ground := GroundItem.new()
                add_child(ground)
                ground.spawn_at(LocationData._vec3(item_def.get("position", [0, 0, 0])),
                                String(item_def.get("item_id", "")), int(item_def.get("count", 1)))


# ---------- Запросы для WorldRoot (интеракция E) ----------

## Ближайший NPC в радиусе его interact_radius (или null).
func nearest_npc(from_position: Vector3) -> NPC:
        var best: NPC = null
        var best_dist := INF
        for npc in npcs:
                if not is_instance_valid(npc):
                        continue
                var dist := npc.global_position.distance_to(from_position)
                if dist <= npc.interact_radius and dist < best_dist:
                        best_dist = dist
                        best = npc
        return best


## Выход в радиусе триггера (или null) — данные выхода со списком exits.
func nearest_exit(from_position: Vector3) -> Dictionary:
        for exit_def in exits:
                var area: Area3D = exit_def.get("area")
                if area == null or not is_instance_valid(area):
                        continue
                var radius := float(exit_def.get("radius", 3.0))
                if area.global_position.distance_to(from_position) <= radius:
                        return exit_def
        return {}


## Ближайшее животное в радиусе подсказки (или null).
func nearest_animal(from_position: Vector3, radius: float = 2.5) -> Animal:
        var best: Animal = null
        var best_dist := INF
        for animal in animals:
                if not is_instance_valid(animal):
                        continue
                var dist := animal.global_position.distance_to(from_position)
                if dist <= radius and dist < best_dist:
                        best_dist = dist
                        best = animal
        return best


## P6: ближайший живой враг в радиусе интеракции (или null).
func nearest_enemy(from_position: Vector3, radius: float = 2.5) -> EnemyPlaceholder:
        var best: EnemyPlaceholder = null
        var best_dist := INF
        for node in enemies_spawned:
                var enemy := node as EnemyPlaceholder
                if enemy == null or not is_instance_valid(enemy):
                        continue
                var dist := enemy.global_position.distance_to(from_position)
                if dist <= enemy.interact_radius and dist < best_dist:
                        best_dist = dist
                        best = enemy
        return best


## P6: враг побеждён — убрать с карты (вызывает WorldRoot после victory).
func remove_enemy(enemy: EnemyPlaceholder) -> void:
        enemies_spawned.erase(enemy)
        if is_instance_valid(enemy):
                enemy.queue_free()
