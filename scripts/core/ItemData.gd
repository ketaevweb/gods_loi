# class_name ItemData — неизменяемое описание предмета (Resource).
# Источник данных — res://data/items.json (массив записей, DB индексирует по "id").
# Мануал: p.10 INVENTORY (вес, стаки, RMB-свойства), p.11 Equipment (soul-bound),
# p.12 (Str = melee power + переносимый вес).
# Отсутствующие в JSON поля заполняются дефолтами — записи можно делать краткими.
# Иконка: res://assets/icons/items/{id}.png; модели: res://assets/models/items/{id}.glb —
# файлов пока нет, UI использует цветной плейсхолдер (правило 5, Assets.exists/load_tex).
class_name ItemData
extends Resource

# Допустимые типы (фиксация P4; расширяется только через правку списка).
const VALID_TYPES: Array[String] = [
	"weapon", "shield", "armor", "helmet", "boots", "gloves",
	"artifact", "potion", "ingredient", "food", "water", "misc",
]
# Подтипы оружия (только для item_type == "weapon").
const WEAPON_SUBTYPES: Array[String] = ["", "dagger", "sword", "axe", "mace", "bow", "staff"]
# Слоты экипировки ( Equipment.SLOT_ORDER; artifact -> artifact1/artifact2, решение P4).
const EQUIP_SLOTS: Array[String] = [
	"weapon", "shield", "armor", "helmet", "boots", "gloves", "artifact1", "artifact2",
]
# Цвет плейсхолдера-иконки по типу (решение P4: weapon=красный, armor=синий,
# potion=зелёный, ingredient=жёлтый, food=оранжевый, misc=серый — промпт P4).
const TYPE_COLORS: Dictionary = {
	"weapon": Color(0.85, 0.3, 0.25),
	"shield": Color(0.55, 0.58, 0.62),
	"armor": Color(0.3, 0.45, 0.75),
	"helmet": Color(0.25, 0.35, 0.6),
	"boots": Color(0.5, 0.38, 0.25),
	"gloves": Color(0.62, 0.5, 0.35),
	"artifact": Color(0.72, 0.45, 0.8),
	"potion": Color(0.3, 0.7, 0.35),
	"ingredient": Color(0.85, 0.8, 0.3),
	"food": Color(0.9, 0.55, 0.25),
	"water": Color(0.35, 0.6, 0.85),
	"misc": Color(0.55, 0.55, 0.55),
}

var id: String = ""
var display_name: String = ""
var description: String = ""           # EN — как в мануале (решение P4, зафиксировано)
var item_type: String = "misc"
var weapon_subtype: String = ""        # "" | dagger | sword | axe | mace | bow | staff
var two_handed: bool = false           # только weapon: блокирует щит (решение P4: авто-снятие)
var weight: float = 0.1                # кг
var stackable: bool = false
var max_stack: int = 1                 # >=1; 1 — не стакается
var value: int = 0                     # базовая цена (золото)
var icon_path: String = ""             # дефолт строится из id в from_dict
var model_path: String = ""            # дефолт из id; GLB появятся позже (P5+)
var soulbound: bool = false            # нельзя снять/перенести (мануал p.11)
var equip_slot: String = ""            # EQUIP_SLOTS или "artifact" (любой из artifact1/2)
var stat_bonuses: Dictionary = {}      # {"str": 2, ...}
var defence_bonuses: Dictionary = {}   # {"pierce": 20, ...}
var weapon_damage: Dictionary = {}     # {"min": 5, "max": 12} — только weapon
var weapon_bonus_melee: int = 0        # плоский бонус в StatsFormula.calc_melee_power
var weapon_bonus_magic: int = 0        # для staff — бонус к Magic Power
var food_value: float = 0.0            # 0..100, сколько восстанавливает шкалы Food
var water_value: float = 0.0           # 0..100
var heal_hp: int = 0
var heal_mp: int = 0
var cure_statuses: Array[String] = []  # например ["poison"] — применение use_item
var recipe_ingredient_of: Array[String] = []  # инфо-строки рецептов для P7
var tags: Array[String] = []           # ["crystal", "quest_item", ...] — для P8


## Цвет плейсхолдера по типу (неизвестный тип -> серый).
static func color_for_type(item_type: String) -> Color:
	if TYPE_COLORS.has(item_type):
		return TYPE_COLORS[item_type]
	return Color(0.5, 0.5, 0.5)


static func from_dict(d: Dictionary) -> ItemData:
	var item := ItemData.new()
	item.id = String(d.get("id", ""))
	item.display_name = String(d.get("display_name", item.id))
	item.description = String(d.get("description", ""))
	var raw_type := String(d.get("item_type", "misc"))
	item.item_type = raw_type if VALID_TYPES.has(raw_type) else "misc"
	item.weapon_subtype = String(d.get("weapon_subtype", ""))
	item.two_handed = bool(d.get("two_handed", false))
	item.weight = maxf(float(d.get("weight", 0.1)), 0.001)
	item.stackable = bool(d.get("stackable", false))
	item.max_stack = maxi(int(d.get("max_stack", 1)), 1)
	if not item.stackable:
		item.max_stack = 1
	item.value = maxi(int(d.get("value", 0)), 0)
	# Дефолт путей — по конвенции {id}; переопределяется полем в JSON.
	item.icon_path = String(d.get("icon_path", "res://assets/icons/items/%s.png" % item.id))
	item.model_path = String(d.get("model_path", "res://assets/models/items/%s.glb" % item.id))
	item.soulbound = bool(d.get("soulbound", false))
	item.equip_slot = String(d.get("equip_slot", ""))
	_bonus_dict(item.stat_bonuses, d.get("stat_bonuses", {}))
	_bonus_dict(item.defence_bonuses, d.get("defence_bonuses", {}))
	var raw_damage: Variant = d.get("weapon_damage", {})
	if raw_damage is Dictionary:
		item.weapon_damage = raw_damage
	item.weapon_bonus_melee = maxi(int(d.get("weapon_bonus_melee", 0)), 0)
	item.weapon_bonus_magic = maxi(int(d.get("weapon_bonus_magic", 0)), 0)
	item.food_value = clampf(float(d.get("food_value", 0.0)), 0.0, 100.0)
	item.water_value = clampf(float(d.get("water_value", 0.0)), 0.0, 100.0)
	item.heal_hp = maxi(int(d.get("heal_hp", 0)), 0)
	item.heal_mp = maxi(int(d.get("heal_mp", 0)), 0)
	_string_array(item.cure_statuses, d.get("cure_statuses", []))
	_string_array(item.recipe_ingredient_of, d.get("recipe_ingredient_of", []))
	_string_array(item.tags, d.get("tags", []))
	return item


## Копирует словарь бонусов, приводя значения к int.
static func _bonus_dict(target: Dictionary, raw: Variant) -> void:
	if raw is Dictionary:
		for key in raw:
			target[String(key)] = int(raw[key])


static func _string_array(target: Array[String], raw: Variant) -> void:
	if raw is Array:
		for entry in raw:
			target.append(String(entry))


func to_dict() -> Dictionary:
	return {
		"id": id,
		"display_name": display_name,
		"description": description,
		"item_type": item_type,
		"weapon_subtype": weapon_subtype,
		"two_handed": two_handed,
		"weight": weight,
		"stackable": stackable,
		"max_stack": max_stack,
		"value": value,
		"icon_path": icon_path,
		"model_path": model_path,
		"soulbound": soulbound,
		"equip_slot": equip_slot,
		"stat_bonuses": stat_bonuses.duplicate(true),
		"defence_bonuses": defence_bonuses.duplicate(true),
		"weapon_damage": weapon_damage.duplicate(true),
		"weapon_bonus_melee": weapon_bonus_melee,
		"weapon_bonus_magic": weapon_bonus_magic,
		"food_value": food_value,
		"water_value": water_value,
		"heal_hp": heal_hp,
		"heal_mp": heal_mp,
		"cure_statuses": cure_statuses.duplicate(),
		"recipe_ingredient_of": recipe_ingredient_of.duplicate(),
		"tags": tags.duplicate(),
	}


## Экипируемый ли предмет (artifact экипируется в artifact1/artifact2 — решение P4).
func is_equippable() -> bool:
	return item_type == "artifact" or EQUIP_SLOTS.has(equip_slot)


## Есть ли мгновенный эффект использования (зелья/еда/вода, мануал p.10 Camp).
## Предмет без эффекта не расходуется (fire_resist_potion — до P6-статусов).
func is_usable() -> bool:
	return heal_hp > 0 or heal_mp > 0 or food_value > 0.0 or water_value > 0.0 \
			or not cure_statuses.is_empty()


## Урон оружия "min-max" для UI (не-оружие — "-").
func damage_text() -> String:
	if item_type != "weapon" or weapon_damage.is_empty():
		return "-"
	return "%d-%d" % [int(weapon_damage.get("min", 0)), int(weapon_damage.get("max", 0))]


## Текст «читаемого» описания всех полей — окно Properties (RMB, мануал p.10).
func properties_text() -> String:
	var lines: Array[String] = []
	lines.append("%s" % display_name)
	if not description.is_empty():
		lines.append(description)
	lines.append("Type: %s%s" % [item_type, "" if weapon_subtype.is_empty() else " (%s)" % weapon_subtype])
	lines.append("Weight: %.1f kg    Value: %d" % [weight, value])
	lines.append("Stack: %s (max %d)    Soul-bound: %s" % ["yes" if stackable else "no", max_stack, "yes" if soulbound else "no"])
	if item_type == "weapon":
		lines.append("Damage: %s    Two-handed: %s" % [damage_text(), "yes" if two_handed else "no"])
		lines.append("Melee bonus: %d    Magic bonus: %d" % [weapon_bonus_melee, weapon_bonus_magic])
	if is_equippable():
		lines.append("Equips to: %s" % ("artifact1/artifact2" if item_type == "artifact" else equip_slot))
	if is_usable():
		var effects: Array[String] = []
		if heal_hp > 0:
			effects.append("HP +%d" % heal_hp)
		if heal_mp > 0:
			effects.append("MP +%d" % heal_mp)
		if food_value > 0.0:
			effects.append("Food +%.0f%%" % food_value)
		if water_value > 0.0:
			effects.append("Water +%.0f%%" % water_value)
		if not cure_statuses.is_empty():
			effects.append("Cures: %s" % ", ".join(cure_statuses))
		lines.append("Use: %s" % ", ".join(effects))
	var bonus_parts: Array[String] = []
	for stat in stat_bonuses:
		bonus_parts.append("%s +%d" % [String(stat), int(stat_bonuses[stat])])
	for def_type in defence_bonuses:
		bonus_parts.append("%s def +%d" % [String(def_type), int(defence_bonuses[def_type])])
	if not bonus_parts.is_empty():
		lines.append("Bonuses (equipped): %s" % ", ".join(bonus_parts))
	if not recipe_ingredient_of.is_empty():
		lines.append("Ingredient of: %s" % ", ".join(recipe_ingredient_of))
	if not tags.is_empty():
		lines.append("Tags: %s" % ", ".join(tags))
	lines.append("id: %s" % id)
	return "\n".join(lines)
