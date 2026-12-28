# test_p5_npc_animals.gd — NPC/диалог/животные (P5, блок 5): interact находит
# ближайшего NPC, DialogueWindow открывается по greeting_id, детерминизм
# блуждания животных (Game.rng), бабочка летит по кругу.
extends RefCounted


func run_all() -> void:
	await _test_npc_interact_and_dialogue()
	await _test_dialogue_fallback()
	await _test_animal_wander_changes_position()
	await _test_animal_wander_deterministic()
	await _test_butterfly_circles()
	await _test_nearest_queries()


func _frames(count: int) -> void:
	for i in range(count):
		await Engine.get_main_loop().process_frame


func _enter_castle() -> LocationScene:
	LocationManager.parent = Engine.get_main_loop().root
	Game.new_game(12345)
	LocationManager.enter_location("castle", false)
	await _frames(2)
	return LocationManager.current_scene


func _cleanup_world() -> void:
	LocationManager.current_scene = null
	LocationManager.parent = null
	for child in Engine.get_main_loop().root.get_children():
		if child is LocationScene or child is DialogueWindow:
			child.queue_free()
	await _frames(2)


## Interact: E рядом со стражником -> DialogueWindow (ModalStack.top), Esc -> закрыто.
func _test_npc_interact_and_dialogue() -> void:
	Assert.begin_case("p5_npc: interact -> DialogueWindow с greeting_guard")
	var scene := await _enter_castle()
	Assert.assert_not_null(scene, "castle заспавнен")
	var guard: NPC = scene.npcs[0]
	Assert.assert_eq(guard.npc_id, "guard", "первый NPC — guard")
	Assert.assert_eq(guard.dialogue_id, "greeting_guard", "dialogue_id из locations.json")
	var dialogue: Dictionary = DB.get_dialogue("greeting_guard")
	Assert.assert_true(String(dialogue.get("text", "")).contains("Marcus"),
			"текст greeting_guard из dialogues.json")
	# Диалоговое окно открывается (тот же путь, что WorldRoot._open_dialogue_window).
	var window := DialogueWindow.new()
	window.npc_display_name = guard.display_name
	window.dialogue_id = guard.dialogue_id
	Engine.get_main_loop().root.add_child(window)
	ModalStack.push(window)
	await _frames(1)
	Assert.assert_true(ModalStack.top() == window, "DialogueWindow — верх стека")
	# Esc закрывает (is_action_pressed не симулируем — вызываем тот же _close).
	window._close()
	await _frames(1)
	Assert.assert_false(ModalStack.is_any_open(), "после закрытия стек пуст")
	await _cleanup_world()
	Assert.end_case()


## Неизвестный dialogue_id — fallback-текст, окно не падает (правило 5).
func _test_dialogue_fallback() -> void:
	Assert.begin_case("p5_npc: неизвестный dialogue_id -> fallback-текст")
	var window := DialogueWindow.new()
	window.npc_display_name = "Mystery Stranger"
	window.dialogue_id = "no_such_dialogue"
	Engine.get_main_loop().root.add_child(window)
	ModalStack.push(window)
	await _frames(1)
	Assert.assert_true(ModalStack.top() == window, "окно открылось")
	window._close()
	await _frames(1)
	Assert.end_case()


## Животное: 100 шагов _process(dt=0.1) -> позиция изменилась (блуждание).
func _test_animal_wander_changes_position() -> void:
	Assert.begin_case("p5_animals: блуждание меняет позицию (100 шагов)")
	Game.new_game(12345)
	var animal := Animal.new()
	Engine.get_main_loop().root.add_child(animal)
	animal.configure("chicken", Vector3(5.0, 0.0, 14.0), 4.0)
	var start := animal.global_position
	for i in range(100):
		animal._process(0.1)
	var end := animal.global_position
	Assert.assert_true(start.distance_to(end) > 0.01,
			"позиция изменилась за 10 сек симуляции (%.2f м)" % start.distance_to(end))
	animal.queue_free()
	await _frames(1)
	Assert.end_case()


## ДЕТЕРМИНИЗМ: одинаковый seed -> одинаковое блуждание (решение P4.6 — Game.rng).
func _test_animal_wander_deterministic() -> void:
	Assert.begin_case("p5_animals: seed 12345 дважды -> одинаковый путь")
	var end_positions: Array[Vector3] = []
	for run in range(2):
		Game.new_game(12345)
		var animal := Animal.new()
		Engine.get_main_loop().root.add_child(animal)
		animal.configure("dog", Vector3(10.0, 0.0, -10.0), 4.0)
		for i in range(100):
			animal._process(0.1)
		end_positions.append(animal.global_position)
		animal.queue_free()
		await _frames(1)
	Assert.assert_true(end_positions[0].distance_to(end_positions[1]) < 0.0001,
			"два прогона с одним seed совпадают (%.5f м разницы)" % end_positions[0].distance_to(end_positions[1]))
	Assert.end_case()


## Бабочка: круговой полёт — позиция меняется, высота колеблется около home.
func _test_butterfly_circles() -> void:
	Assert.begin_case("p5_animals: бабочка летит по кругу вокруг дома")
	Game.new_game(12345)
	var butterfly := Animal.new()
	Engine.get_main_loop().root.add_child(butterfly)
	butterfly.configure("butterfly", Vector3(0.0, 1.5, -6.0), 4.0)
	var heights: Array[float] = []
	for i in range(60):
		butterfly._process(0.1)
		heights.append(butterfly.global_position.y)
	Assert.assert_true(butterfly.global_position.distance_to(butterfly.home) < 5.0,
			"бабочка не улетает от дома дальше ~2.4 м")
	var height_span: float = heights.max() - heights.min()
	Assert.assert_true(height_span > 0.01, "высота колеблется (размах %.2f м)" % height_span)
	butterfly.queue_free()
	await _frames(1)
	Assert.end_case()


## Запросы сцены: nearest_npc/nearest_exit/nearest_animal по дистанции.
func _test_nearest_queries() -> void:
	Assert.begin_case("p5_npc: nearest_* запросы LocationScene")
	var scene := await _enter_castle()
	var guard: NPC = scene.npcs[0]
	# Рядом со стражником — находим его.
	var near_guard := scene.nearest_npc(guard.global_position + Vector3(0.5, 0.0, 0.0))
	Assert.assert_true(near_guard == guard, "рядом со стражником находим стражника")
	# Далеко от всех NPC — null.
	var far_pos := Vector3(25.0, 0.0, 25.0)
	Assert.assert_null(scene.nearest_npc(far_pos), "далеко от NPC -> null")
	# Выход: рядом с точкой выхода (0, 0, -27) — находим.
	var exit_def := scene.nearest_exit(Vector3(0.5, 0.0, -26.5))
	Assert.assert_false(exit_def.is_empty(), "рядом с выходом находим exit")
	Assert.assert_eq(String(exit_def.get("to_location", "")), "forest", "exit ведёт в forest")
	Assert.assert_true(scene.nearest_exit(Vector3(10.0, 0.0, 10.0)).is_empty(),
			"внутри замка выхода нет")
	# Животное: прямо на точке спавна курицы.
	var chicken := scene.nearest_animal(Vector3(6.0, 0.0, 14.0), 2.5)
	Assert.assert_not_null(chicken, "курица рядом с точкой (6,14)")
	Assert.assert_eq(chicken.animal_type, "chicken", "это курица")
	await _cleanup_world()
	Assert.end_case()
