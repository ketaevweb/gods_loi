# test_save_load.gd — полный цикл F10/F11 через реальный SaveSystem:
# save -> мусорим состояние -> load -> восстановление; миграция старого сейва
# P1-P3 (без inventory/equipment) с дефолтами.
extends RefCounted


func run_all() -> void:
	await _test_roundtrip()
	await _test_old_save_migration()


func _test_roundtrip() -> void:
	Assert.begin_case("save_load: слот 2 — save/мусор/load восстанавливает состояние")
	var ch := Game.party[0]
	ch.add_to_inventory("iron_sword", 1)  # +3.0 kg — вес-гейт пройден
	var pre_gold := Game.gold
	var pre_level := ch.hero_level
	var pre_day := Game.day
	Assert.assert_eq(ch.inventory.count_item("iron_sword"), 1, "pre: iron_sword в сумке")
	Assert.assert_true(SaveSystem.save_slot(2), "save_slot(2)")
	# Мусорим: золото, уровень, сумка, время.
	Game.add_gold(-50)
	ch.level_up_hero()
	ch.drop_from_inventory("iron_sword", 1)
	Game.advance_time(300)
	Assert.assert_true(Game.gold != pre_gold or ch.hero_level != pre_level, "состояние испорчено")
	# Загрузка.
	Assert.assert_true(SaveSystem.load_slot(2), "load_slot(2)")
	var loaded := Game.party[0]
	Assert.assert_eq(Game.gold, pre_gold, "gold восстановлен")
	Assert.assert_eq(Game.day, pre_day, "day восстановлен")
	Assert.assert_eq(loaded.hero_level, pre_level, "hero_level восстановлен")
	Assert.assert_eq(loaded.inventory.count_item("iron_sword"), 1, "инвентарь восстановлен")
	Assert.assert_eq(loaded.equipment.get_equipped("weapon"), "sword_rusty", "экипировка восстановлена")
	Assert.assert_eq(loaded.data.id, "vivien", "это тот же персонаж")
	# Чистим за собой слот теста.
	SaveSystem.delete_slot(2)
	Assert.assert_false(SaveSystem.slot_exists(2), "слот 2 удалён после теста")
	await _two_frames()
	Assert.end_case()


## Старый сейв (P1-P3): поля inventory/equipment отсутствуют -> дефолты
## (пустая сумка + стартовое снаряжение), игра не падает; warning — ручная
## проверка Output (документировано в TESTING.md).
func _test_old_save_migration() -> void:
	Assert.begin_case("save_load: старый сейв без inventory/equipment -> дефолты")
	# Готовим реальный сейв и вырезаем поля (эмуляция P1-P3).
	Assert.assert_true(SaveSystem.save_slot(3), "save_slot(3) как основа")
	var text := FileAccess.get_file_as_string(SaveSystem._slot_path(3))
	var parsed: Variant = JSON.parse_string(text)
	Assert.assert_true(parsed is Dictionary, "сейв разобран")
	if not (parsed is Dictionary):
		Assert.end_case()
		return
	var data: Dictionary = parsed
	var party: Array = data.get("game", {}).get("party", [])
	for entry in party:
		entry.erase("inventory")
		entry.erase("equipment")
	var file := FileAccess.open(SaveSystem._slot_path(3), FileAccess.WRITE)
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	# Мусорим состояние до загрузки, чтобы убедиться, что load полностью пересобирает.
	Game.add_gold(777)
	Game.advance_time(500)
	# Загружаем «старый» сейв.
	Assert.assert_true(SaveSystem.load_slot(3), "load_slot(3) старого формата")
	var ch := Game.party[0]
	Assert.assert_not_null(ch, "персонаж пересобран")
	if ch != null:
		Assert.assert_eq(ch.inventory.count_item("bread"), 0, "сумка пуста (дефолт миграции)")
		Assert.assert_eq(ch.equipment.get_equipped("weapon"), "sword_rusty", "стартовое снаряжение")
		Assert.assert_true(ch.max_hp > 0, "статы пересчитаны")
	SaveSystem.delete_slot(3)
	Assert.assert_false(SaveSystem.slot_exists(3), "слот 3 удалён после теста")
	await _two_frames()
	Assert.end_case()


func _two_frames() -> void:
	# Дать queue_free от пересоздания партии отработать без шума в exit-кадре.
	await Engine.get_main_loop().process_frame
	await Engine.get_main_loop().process_frame
