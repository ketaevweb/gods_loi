# class_name Equipment — надетое снаряжение: 8 слотов (мануал p.10-11 Equipment).
# Решения P4 (зафиксированы в docs/STATUS.md):
#   1) artifact -> ЛЮБОЙ из artifact1/artifact2 (preferred_slot); две одинаковые
#      вещи могут быть в обоих слотах при наличии двух копий;
#   2) двуручное оружие + надетый щит: щит снимается АВТОМАТИЧЕСКИ с возвратом
#      в инвентарь (Character.equip_from_inventory); надеть щит ПОВЕРХ двуручного
#      нельзя (can_equip -> false);
#   3) soul-bound: нельзя надеть из инвентаря и нельзя снять (мануал p.11);
#      soulbound_items из CharacterData — дополнительный список id.
# Сериализация: slots -> Dictionary slot->item_id — совпадает с форматом "equipment"
# сейвов P2/P3 (старые сейвы читаются без миграции формата).
class_name Equipment
extends RefCounted

const SLOT_ORDER: Array[String] = [
	"weapon", "shield", "armor", "helmet", "boots", "gloves", "artifact1", "artifact2",
]
const SLOT_LABELS: Dictionary = {
	"weapon": "Weapon",
	"shield": "Shield",
	"armor": "Armor",
	"helmet": "Helmet",
	"boots": "Boots",
	"gloves": "Gloves",
	"artifact1": "Artifact I",
	"artifact2": "Artifact II",
}

var slots: Dictionary = {}  # slot -> item_id или ""


func _init() -> void:
	for slot in SLOT_ORDER:
		slots[slot] = ""


## Проверка совместимости слота и предмета (БЕЗ auto-unequip щита — он в Character).
func can_equip(item: ItemData, slot: String) -> bool:
	if item == null or not slots.has(slot):
		return false
	if item.soulbound:
		return false  # soul-bound нельзя надеть из инвентаря (решение P4)
	if item.item_type == "artifact":
		if slot != "artifact1" and slot != "artifact2":
			return false
	elif item.equip_slot != slot:
		return false
	# Щит поверх двуручного оружия запрещён (двуручное занимает обе руки).
	if item.item_type == "shield":
		var weapon_id := String(slots.get("weapon", ""))
		if not weapon_id.is_empty():
			var weapon := DB.get_item_data(weapon_id)
			if weapon != null and weapon.two_handed:
				return false
	return true


func equip(item_id: String, slot: String) -> bool:
	if not slots.has(slot) or String(item_id).is_empty():
		return false
	slots[slot] = item_id
	return true


## Снимает предмет из слота; soul-bound или пустой слот -> "" (снять нельзя).
func unequip(slot: String) -> String:
	var item_id := String(slots.get(slot, ""))
	if item_id.is_empty():
		return ""
	var item := DB.get_item_data(item_id)
	if item != null and item.soulbound:
		return ""
	slots[slot] = ""
	return item_id


func get_equipped(slot: String) -> String:
	return String(slots.get(slot, ""))


## Слот по умолчанию для предмета: artifact -> первый свободный из artifact1/2,
## оба заняты -> artifact1 (старый предмет вернётся в инвентарь). Решение P4.
func preferred_slot(item: ItemData) -> String:
	if item == null:
		return ""
	if item.item_type == "artifact":
		if String(slots.get("artifact1", "")).is_empty():
			return "artifact1"
		if String(slots.get("artifact2", "")).is_empty():
			return "artifact2"
		return "artifact1"
	return item.equip_slot


## Агрегат бонусов надетых предметов (точка интеграции recalc_stats, P4).
## {"stats": {...}, "defences": {...}, "melee_bonus": int, "magic_bonus": int}.
func get_all_bonuses() -> Dictionary:
	var stats: Dictionary = {}
	var defences: Dictionary = {}
	var melee := 0
	var magic := 0
	for slot in SLOT_ORDER:
		var item_id := String(slots.get(slot, ""))
		if item_id.is_empty():
			continue
		var item := DB.get_item_data(item_id)
		if item == null:
			continue
		for stat in item.stat_bonuses:
			stats[String(stat)] = int(stats.get(String(stat), 0)) + int(item.stat_bonuses[stat])
		for def_type in item.defence_bonuses:
			defences[String(def_type)] = int(defences.get(String(def_type), 0)) + int(item.defence_bonuses[def_type])
		melee += item.weapon_bonus_melee
		magic += item.weapon_bonus_magic
	return {"stats": stats, "defences": defences, "melee_bonus": melee, "magic_bonus": magic}


## Вес НАДЕТОГО (входит в Load вместе с сумкой — решение P4, см. Inventory).
func get_total_weight() -> float:
	var total := 0.0
	for slot in SLOT_ORDER:
		var item_id := String(slots.get(slot, ""))
		if item_id.is_empty():
			continue
		var item := DB.get_item_data(item_id)
		if item != null:
			total += item.weight
	return total


## Есть ли надетый предмет с soul-bound флагом или из списка data.soulbound_items.
func is_slot_soulbound(slot: String, character_data: CharacterData) -> bool:
	var item_id := String(slots.get(slot, ""))
	if item_id.is_empty():
		return false
	if character_data != null and character_data.soulbound_items.has(item_id):
		return true
	var item := DB.get_item_data(item_id)
	return item != null and item.soulbound


func to_dict() -> Dictionary:
	return slots.duplicate(true)


static func from_dict(d: Dictionary) -> Equipment:
	var eq := Equipment.new()
	for slot in SLOT_ORDER:
		eq.slots[slot] = String(d.get(slot, ""))
	return eq
