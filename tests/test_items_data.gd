# test_items_data.gd — валидация data/items.json и ссылочной целостности
# data/characters.json (замена зеркала check_p4 валидационной секции).
extends RefCounted

const ITEM_TYPES: Array[String] = [
	"weapon", "shield", "armor", "helmet", "boots", "gloves",
	"artifact", "potion", "ingredient", "food", "water", "misc",
]
const EQUIP_TYPES: Array[String] = [
	"weapon", "shield", "armor", "helmet", "boots", "gloves",
]


func run_all() -> void:
	_test_items_json()
	_test_itemdata_parsing()
	_test_characters_references()


func _test_items_json() -> void:
	Assert.begin_case("items.json: 58 записей (47 P4 + 11 P7: зелья/ингредиенты/alembic)")
	var table := DB.get_table("items")
	Assert.assert_eq(table.size(), 58, "записей в items.json")
	var bad_type: Array[String] = []
	var bad_weight: Array[String] = []
	var bad_damage: Array[String] = []
	var bad_slot: Array[String] = []
	var bad_stack: Array[String] = []
	for id in table:
		var entry: Dictionary = table[id]
		var item_type := String(entry.get("item_type", ""))
		if not ITEM_TYPES.has(item_type):
			bad_type.append(id)
		if float(entry.get("weight", 0.0)) <= 0.0:
			bad_weight.append(id)
		if item_type == "weapon":
			var dmg: Dictionary = entry.get("weapon_damage", {})
			if int(dmg.get("min", 0)) >= int(dmg.get("max", 0)):
				bad_damage.append(id)
		if EQUIP_TYPES.has(item_type):
			var slot := String(entry.get("equip_slot", ""))
			if slot.is_empty() or not Equipment.SLOT_ORDER.has(slot):
				bad_slot.append(id)
		if bool(entry.get("stackable", false)) and int(entry.get("max_stack", 1)) <= 1:
			bad_stack.append(id)
	Assert.assert_true(bad_type.is_empty(), "item_type вне множества: %s" % ", ".join(bad_type))
	Assert.assert_true(bad_weight.is_empty(), "weight <= 0: %s" % ", ".join(bad_weight))
	Assert.assert_true(bad_damage.is_empty(), "weapon_damage min >= max: %s" % ", ".join(bad_damage))
	Assert.assert_true(bad_slot.is_empty(), "некорректный equip_slot: %s" % ", ".join(bad_slot))
	Assert.assert_true(bad_stack.is_empty(), "stackable без max_stack>1: %s" % ", ".join(bad_stack))
	Assert.end_case()


func _test_itemdata_parsing() -> void:
	Assert.begin_case("ItemData.from_dict: известные поля разбираются")
	var sword := DB.get_item_data("iron_sword")
	Assert.assert_not_null(sword, "iron_sword существует")
	if sword != null:
		Assert.assert_eq(sword.item_type, "weapon", "iron_sword type")
		Assert.assert_approx(sword.weight, 3.0, 0.001, "iron_sword weight 3.0")
		Assert.assert_eq(sword.weapon_bonus_melee, 5, "iron_sword melee_bonus 5 (приёмочный тест P4)")
		Assert.assert_false(sword.two_handed, "iron_sword одноручный")
		Assert.assert_eq(sword.weapon_damage["min"], 8, "iron_sword dmg.min")
	var dagger := DB.get_item_data("dagger_of_shadows")
	Assert.assert_not_null(dagger, "dagger_of_shadows существует")
	if dagger != null:
		Assert.assert_true(dagger.soulbound, "dagger_of_shadows soul-bound")
	var axe := DB.get_item_data("battle_axe")
	Assert.assert_not_null(axe, "battle_axe существует")
	if axe != null:
		Assert.assert_true(axe.two_handed, "battle_axe двуручный")
	var bread := DB.get_item_data("bread")
	Assert.assert_not_null(bread, "bread существует")
	if bread != null:
		Assert.assert_true(bread.stackable, "bread stackable")
		Assert.assert_true(bread.max_stack > 1, "bread max_stack > 1")
		Assert.assert_approx(bread.food_value, 15.0, 0.001, "bread food_value 15")
		Assert.assert_true(bread.is_usable(), "bread usable")
	var ring := DB.get_item_data("ring_of_strength")
	Assert.assert_not_null(ring, "ring_of_strength существует")
	if ring != null:
		Assert.assert_eq(ring.item_type, "artifact", "ring type artifact")
		Assert.assert_eq(ring.stat_bonuses.get("str", 0), 2, "ring +2 str")
	# Неизвестный id -> null (правило 5: вызывающий обязан плейсхолдерить).
	Assert.assert_null(DB.get_item_data("no_such_item_xyz"), "неизвестный id -> null")
	Assert.assert_null(DB.get_item_data(""), "пустой id -> null")
	Assert.end_case()


func _test_characters_references() -> void:
	Assert.begin_case("characters.json: стартовое снаряжение/сумка ссылается на существующие items")
	var items := DB.get_table("items")
	var chars := DB.get_table("characters")
	Assert.assert_eq(chars.size(), 4, "4 стартовых персонажа")
	var broken: Array[String] = []
	for cid in chars:
		var c: Dictionary = chars[cid]
		var eq: Dictionary = c.get("starting_equipment", {})
		for slot in eq:
			var item_id := String(eq[slot])
			if not item_id.is_empty() and not items.has(item_id):
				broken.append("%s.eq.%s=%s" % [cid, slot, item_id])
		for entry in c.get("starting_inventory", []):
			var inv_id := String(entry.get("id", ""))
			if not inv_id.is_empty() and not items.has(inv_id):
				broken.append("%s.inv.%s" % [cid, inv_id])
		# soulbound_items — квестовые предметы (P8), в items.json их нет намеренно.
	Assert.assert_true(broken.is_empty(), "битые ссылки: %s" % ", ".join(broken))
	Assert.end_case()
