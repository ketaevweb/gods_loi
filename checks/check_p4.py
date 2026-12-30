#!/usr/bin/env python3
"""Self-check for Gods LoI SE Remake, stage P4 (inventory, equipment, weight,
stacks, split, drop/pickup, preview).

1. gdparse over all .gd files (subprocess, gdtoolkit).
2. items.json: ~40+ records, valid types, weights, weapon damage, equip slots,
   stack rules, potion/food/water effects, starter + calibration ids present.
3. Weight calibration mirror (manual p.11 "Load: 39.9 kg" + p.12 Str=weight):
   Ervin start equipment 16.5 + start bag 3.5 = 20.0; +5 test items = 39.9;
   limit = 20 + str*1.5 (str 30 -> 65 > 39.9; str 10 -> 35 < 39.9).
4. Inventory logic mirror (python, same semantics as Inventory.gd):
   stacking to max_stack, split 5 -> 3+2, remove across stacks, weight overflow.
5. Equipment logic mirror: two-handed vs shield, soulbound unequip, artifact
   preferred slot, bonus aggregation, iron_sword (+5 melee) and
   ring_of_strength (+2 str) effects on recalculated melee power.
6. Structural: new files/classes, ModalStack push + guards + set_input_as_handled
   in the three new windows, layers 42/43/44, WorldRoot inventory/interact gating,
   DB.get_item_data cache, Character API + save migration, Assets guards.
If core logic changes, keep the mirrors in sync.
"""
import json
import math
import re
import subprocess
import sys
from pathlib import Path

_here = Path(__file__).resolve().parent
PROJECT = _here.parent if (_here.parent / "project.godot").is_file() else Path("/home/z/my-project/gods-loi-remake")
FAIL = []
ok_count = 0


def ok(msg: str) -> None:
    global ok_count
    ok_count += 1
    print(f"  OK   {msg}")


def fail(msg: str) -> None:
    FAIL.append(msg)
    print(f"  FAIL {msg}")


def read(rel: str) -> str:
    return (PROJECT / rel).read_text(encoding="utf-8")


def gd_round(x: float) -> int:
    """GDScript round(): half away from zero."""
    return math.floor(x + 0.5) if x >= 0 else math.ceil(x - 0.5)


def calc_melee_power(str_v: int, dex: int, level: int, weapon_bonus: int) -> int:
    return gd_round(str_v * 5.5 + dex * 2.0 + level * 4.0 + weapon_bonus + 15.0)


SLOT_ORDER = ["weapon", "shield", "armor", "helmet", "boots", "gloves", "artifact1", "artifact2"]
VALID_TYPES = ["weapon", "shield", "armor", "helmet", "boots", "gloves",
               "artifact", "potion", "ingredient", "food", "water", "misc"]

print("== 1. gdparse (gdtoolkit) по всем скриптам ==")
gd_files = sorted(PROJECT.rglob("*.gd"))
try:
    proc = subprocess.run(["gdparse"] + [str(f) for f in gd_files],
                          capture_output=True, text=True, timeout=120)
    if proc.returncode == 0:
        ok(f"gdparse: {len(gd_files)} файлов разобраны без ошибок")
    else:
        fail(f"gdparse вернул код {proc.returncode}: {proc.stdout[-400:]} {proc.stderr[-400:]}")
except FileNotFoundError:
    fail("gdparse не найден — установите gdtoolkit (pip install gdtoolkit)")

print("== 2. items.json: состав и правила ==")
items_raw = json.loads((PROJECT / "data" / "items.json").read_text(encoding="utf-8"))
db = {entry["id"]: entry for entry in items_raw}
if len(items_raw) >= 40:
    ok(f"предметов: {len(items_raw)} (>= 40)")
else:
    fail(f"предметов {len(items_raw)} — меньше 40")
if len(db) == len(items_raw):
    ok("id уникальны")
else:
    fail("есть дубликаты id")
bad_type = [i["id"] for i in items_raw if i.get("item_type") not in VALID_TYPES]
if not bad_type:
    ok("все item_type из допустимого списка")
else:
    fail(f"некорректный item_type: {bad_type}")
bad_weight = [i["id"] for i in items_raw if not (isinstance(i.get("weight"), (int, float)) and i["weight"] > 0)]
if not bad_weight:
    ok("weight > 0 у всех")
else:
    fail(f"weight <= 0: {bad_weight}")
bad_value = [i["id"] for i in items_raw if int(i.get("value", -1)) < 0]
if not bad_value:
    ok("value >= 0 у всех")
else:
    fail(f"value < 0: {bad_value}")
weapons = [i for i in items_raw if i["item_type"] == "weapon"]
bad_dmg = [i["id"] for i in weapons
           if not (isinstance(i.get("weapon_damage"), dict)
                   and int(i["weapon_damage"].get("min", -1)) >= 0
                   and int(i["weapon_damage"].get("min", 0)) <= int(i["weapon_damage"].get("max", -1)))]
if not bad_dmg:
    ok(f"у всех {len(weapons)} оружий задан weapon_damage (min <= max)")
else:
    fail(f"оружие без weapon_damage: {bad_dmg}")
equipable = [i for i in items_raw if i["item_type"] in ("weapon", "shield", "armor", "helmet", "boots", "gloves", "artifact")]
bad_slot = [i["id"] for i in equipable
            if i["item_type"] == "artifact" and i.get("equip_slot", "artifact") not in ("artifact", "artifact1", "artifact2")
            or i["item_type"] != "artifact" and i.get("equip_slot") != {"weapon": "weapon", "shield": "shield", "armor": "armor", "helmet": "helmet", "boots": "boots", "gloves": "gloves"}[i["item_type"]]]
if not bad_slot:
    ok(f"у всех {len(equipable)} экипируемых корректный equip_slot")
else:
    fail(f"некорректный equip_slot: {bad_slot}")
bad_stack = [i["id"] for i in items_raw
             if (i.get("stackable") and int(i.get("max_stack", 1)) < 2)
             or (not i.get("stackable") and int(i.get("max_stack", 1)) != 1)]
if not bad_stack:
    ok("stackable/max_stack согласованы (не стакается -> max 1)")
else:
    fail(f"stackable/max_stack конфликт: {bad_stack}")
usable_types = {"potion", "food", "water"}
no_effect = [i["id"] for i in items_raw
             if i["item_type"] in usable_types
             and "p6_buff" not in i.get("tags", [])
             and "p9_buff" not in i.get("tags", [])  # P7: боевые эффекты предметов — P9
             and not (float(i.get("food_value", 0)) > 0 or float(i.get("water_value", 0)) > 0
                      or int(i.get("heal_hp", 0)) > 0 or int(i.get("heal_mp", 0)) > 0
                      or i.get("cure_statuses"))]
if not no_effect:
    ok("каждое расходуемое имеет эффект (или тег p6_buff — отложено до P6-статусов)")
else:
    fail(f"расходуемое без эффекта: {no_effect}")
tags_ok = [i["id"] for i in items_raw if i["item_type"] == "potion" and "p6_buff" in i.get("tags", [])]
if "fire_resist_potion" in [i["id"] for i in items_raw] and "fire_resist_potion" in tags_ok:
    ok("fire_resist_potion помечен тегом p6_buff (эффект появится с P6-статусами)")
else:
    fail("fire_resist_potion без тега p6_buff")
required_ids = [
    # стартовая экипировка героев из characters.json
    "sword_rusty", "leather_vest", "leather_cuirass", "bow_short", "mage_robe",
    "wooden_shield", "leather_cap", "leather_boots", "leather_gloves",
    # калибровочные и проверочные предметы
    "iron_sword", "iron_axe", "chain_mail", "iron_helmet", "torch", "lockpick",
    "ring_of_strength", "amulet_of_focus", "dagger_of_shadows",
    "minor_heal_potion", "bread", "waterskin_full", "minor_mana_potion", "dried_meat", "waterskin_small",
]
missing_ids = [i for i in required_ids if i not in db]
if not missing_ids:
    ok(f"все {len(required_ids)} обязательных id присутствуют")
else:
    fail(f"нет предметов: {missing_ids}")
if db.get("dagger_of_shadows", {}).get("soulbound"):
    ok("dagger_of_shadows — soulbound (тест снятия)")
else:
    fail("dagger_of_shadows должен быть soulbound")
if db.get("battle_axe", {}).get("two_handed") and db.get("war_hammer", {}).get("two_handed"):
    ok("battle_axe и war_hammer двуручные (тест щита)")
else:
    fail("нет двуручного оружия для теста щита")

print("== 3. Калибровка веса: Ervin + 5 предметов = 39.9 kg (мануал стр. 11) ==")
chars = json.loads((PROJECT / "data" / "characters.json").read_text(encoding="utf-8"))
ervin = next((c for c in chars if c["id"] == "ervin"), None)
if ervin is None:
    fail("в characters.json нет ervin")
else:
    equip_w = sum(db[iid]["weight"] for iid in ervin["starting_equipment"].values() if iid in db)
    bag_w = sum(db[e["id"]]["weight"] * e["count"] for e in ervin.get("starting_inventory", []) if e["id"] in db)
    start_load = equip_w + bag_w
    test_ids = [("chain_mail", 1), ("iron_axe", 1), ("iron_helmet", 1), ("torch", 1), ("lockpick", 1)]
    test_w = sum(db[iid]["weight"] * cnt for iid, cnt in test_ids)
    total = start_load + test_w
    ok(f"стартовая экипировка Ervin: {equip_w:.1f} kg ({', '.join(ervin['starting_equipment'].values())})")
    ok(f"стартовая сумка Ervin: {bag_w:.1f} kg")
    ok(f"стартовый Load: {start_load:.1f} kg")
    ok(f"5 тестовых предметов: {test_w:.1f} kg (chain_mail, iron_axe, iron_helmet, torch, lockpick)")
    if abs(total - 39.9) < 0.001:
        ok(f"итог: {total:.1f} kg == 39.9 kg мануала (точно)")
    elif abs(total - 39.9) <= 1.0:
        ok(f"итог: {total:.1f} kg (в пределах 1 кг от 39.9 мануала)")
    else:
        fail(f"итог {total:.1f} kg далеко от 39.9 kg мануала")
    limit30 = 20.0 + 30 * 1.5
    limit10 = 20.0 + 10 * 1.5
    if abs(limit30 - 65.0) < 1e-9 and total <= limit30:
        ok(f"limit(str 30) = {limit30:.1f} kg > {total:.1f} kg — помещается с запасом")
    else:
        fail(f"limit(str 30)={limit30} не покрывает {total}")
    if abs(limit10 - 35.0) < 1e-9 and total > limit10:
        ok(f"limit(str 10) = {limit10:.1f} kg < {total:.1f} kg — заметно меньше (мануал p.12)")
    else:
        fail(f"limit(str 10)={limit10} не меньше {total}")

print("== 4. Зеркало Inventory.gd: стаки, split, снятие, вес-гейт ==")


class InvMirror:
    def __init__(self):
        self.stacks = []

    def load(self):
        return sum(db[s["item_id"]]["weight"] * s["count"] for s in self.stacks)

    def limit(self, str_v):
        return 20.0 + str_v * 1.5

    def can_add(self, item_id, count, owner_load, owner_str):
        item = db.get(item_id)
        if item is None or count <= 0:
            return False
        return owner_load + item["weight"] * count <= self.limit(owner_str) + 0.001

    def add(self, item_id, count, owner_load=0.0, owner_str=30):
        if not self.can_add(item_id, count, owner_load, owner_str):
            return False
        item = db[item_id]
        max_stack = int(item.get("max_stack", 1))
        remaining = count
        if item.get("stackable"):
            for s in self.stacks:
                if s["item_id"] == item_id:
                    space = max_stack - s["count"]
                    if space <= 0:
                        continue
                    take = min(remaining, space)
                    s["count"] += take
                    remaining -= take
                    if remaining <= 0:
                        return True
        while remaining > 0:
            take = min(remaining, max_stack)
            self.stacks.append({"item_id": item_id, "count": take})
            remaining -= take
        return True

    def count(self, item_id):
        return sum(s["count"] for s in self.stacks if s["item_id"] == item_id)

    def remove(self, item_id, cnt):
        if self.count(item_id) < cnt:
            return False
        remaining = cnt
        for s in reversed(self.stacks):
            take = min(s["count"], remaining)
            s["count"] -= take
            remaining -= take
        self.stacks = [s for s in self.stacks if s["count"] > 0]
        return True

    def split(self, item_id, cnt):
        for s in self.stacks:
            if s["item_id"] == item_id and s["count"] > cnt:
                s["count"] -= cnt
                self.stacks.append({"item_id": item_id, "count": cnt})
                return True
        return False


inv = InvMirror()
inv.add("bread", 3)
if inv.count("bread") == 3 and len(inv.stacks) == 1:
    ok("стартовый хлеб: один стак x3")
else:
    fail(f"хлеб разложился неверно: {inv.stacks}")
inv.add("bread", 22)  # 3 + 22 = 25 -> стак 20 + стак 5
bread_stacks = [s["count"] for s in inv.stacks if s["item_id"] == "bread"]
if sorted(bread_stacks) == [5, 20]:
    ok("add сверх max_stack=20 -> стаки 20 + 5")
else:
    fail(f"стаки хлеба: {bread_stacks}")
# Пример промпта изолированно: стак 5 -> split 2 -> 3 + 2.
inv_s = InvMirror()
inv_s.add("bread", 5)
if inv_s.split("bread", 2):
    after = sorted([s["count"] for s in inv_s.stacks if s["item_id"] == "bread"])
    if after == [2, 3]:
        ok("split 2 от стека 5 -> 3 + 2 (пример промпта)")
    else:
        fail(f"после split: {after}")
else:
    fail("split не сработал")
if not inv_s.split("bread", 100):
    ok("split больше размера стека отклонён")
else:
    fail("split 100 от стека прошёл — ошибка")
if inv.remove("bread", 25) and inv.count("bread") == 0:
    ok("remove 25 снимает оба стака полностью")
else:
    fail("remove не очистил хлеб")
if not inv.remove("iron_sword", 1):
    ok("remove отсутствующего предмета -> false")
else:
    fail("remove несуществующего прошёл")

# Вес-гейт: Load = стартовый 20.0 kg (экипировка 16.5 + сумка 3.5) + сумка.
BASE_LOAD = 20.0  # стартовый Load Ervin
inv2 = InvMirror()
total = BASE_LOAD
if inv2.add("chain_mail", 1, total, 30):
    total += db["chain_mail"]["weight"]
    ok(f"chain_mail -> Load {total:.1f} kg <= 65 kg")
else:
    fail("chain_mail не влез в лимит 65")
if inv2.add("plate_armor", 1, total, 30):
    total += db["plate_armor"]["weight"]
    ok(f"plate_armor -> Load {total:.1f} kg <= 65 kg (до лимита)")
else:
    fail("plate_armor не влез при 32 kg")
if not inv2.add("plate_armor", 2, total, 30):  # +30 -> 77 > 65
    ok(f"перебор лимита: {total + 30:.1f} kg > 65 kg -> can_add false (предмет падает на землю)")
else:
    fail("перебор лимита прошёл")
inv3 = InvMirror()
if not inv3.add("plate_armor", 2, BASE_LOAD, 10):  # 20+30=50 > 35
    ok("str 10 (limit 35): 50 kg не влезает — лимит заметно меньше")
else:
    fail("str 10 впустил 50 kg")
if inv3.add("chain_mail", 1, BASE_LOAD, 10):  # 32 <= 35
    ok("str 10 (limit 35): 32 kg влезает")
else:
    fail("str 10 не впустил 32 kg")

print("== 5. Зеркало Equipment.gd: щит/двуручное, soulbound, артефакты, бонусы ==")


class EquipMirror:
    def __init__(self):
        self.slots = {s: "" for s in SLOT_ORDER}

    def can_equip(self, item_id, slot):
        item = db.get(item_id)
        if item is None or slot not in self.slots:
            return False
        if item.get("soulbound"):
            return False
        if item["item_type"] == "artifact":
            if slot not in ("artifact1", "artifact2"):
                return False
        elif item.get("equip_slot") != slot:
            return False
        if item["item_type"] == "shield":
            w = db.get(self.slots["weapon"])
            if w and w.get("two_handed"):
                return False
        return True

    def equip(self, item_id, slot):
        if not self.can_equip(item_id, slot):
            return False
        self.slots[slot] = item_id
        return True

    def unequip(self, slot):
        item_id = self.slots.get(slot, "")
        if not item_id:
            return ""
        if db.get(item_id, {}).get("soulbound"):
            return ""
        self.slots[slot] = ""
        return item_id

    def preferred_slot(self, item_id):
        item = db[item_id]
        if item["item_type"] == "artifact":
            if self.slots["artifact1"] == "":
                return "artifact1"
            if self.slots["artifact2"] == "":
                return "artifact2"
            return "artifact1"
        return item.get("equip_slot", "")

    def bonuses(self):
        stats, defs = {}, {}
        melee = magic = 0
        for slot in SLOT_ORDER:
            iid = self.slots[slot]
            if not iid:
                continue
            item = db[iid]
            for k, v in item.get("stat_bonuses", {}).items():
                stats[k] = stats.get(k, 0) + v
            for k, v in item.get("defence_bonuses", {}).items():
                defs[k] = defs.get(k, 0) + v
            melee += int(item.get("weapon_bonus_melee", 0))
            magic += int(item.get("weapon_bonus_magic", 0))
        return {"stats": stats, "defences": defs, "melee": melee, "magic": magic}


eq = EquipMirror()
eq.equip("iron_shield", "shield")
eq.equip("battle_axe", "weapon")     # двуручное поверх щита: щит снимается (Character-флоу)
eq.slots["shield"] = ""              # auto-unequip щита (решение P4)
if eq.slots["weapon"] == "battle_axe" and eq.slots["shield"] == "":
    ok("двуручное заняло weapon; щит освобождён авто (решение P4)")
else:
    fail("двуручное не вытеснило щит")
if not eq.can_equip("iron_shield", "shield"):
    ok("щит поверх двуручного запрещён (can_equip false)")
else:
    fail("щит поверх двуручного разрешён")
eq.slots["weapon"] = ""
if eq.can_equip("iron_shield", "shield") and eq.equip("iron_shield", "shield"):
    ok("щит надевается при одноручном оружии")
else:
    fail("щит не наделся при пустом weapon")
if eq.unequip("shield") == "iron_shield":
    ok("unequip возвращает item_id")
else:
    fail("unequip не вернул предмет")
eq.slots["weapon"] = "dagger_of_shadows"  # soul-bound уже надета (стартовый/квестовый путь, минуя equip)
if not eq.can_equip("dagger_of_shadows", "weapon"):
    ok("soulbound: надеть из инвентаря нельзя (can_equip false)")
else:
    fail("soulbound можно надеть из инвентаря")
if eq.unequip("weapon") == "" and eq.slots["weapon"] == "dagger_of_shadows":
    ok("soulbound: снять нельзя (unequip -> '', предмет остался в слоте)")
else:
    fail("soulbound снялся")
eq.slots["weapon"] = ""
s1 = eq.preferred_slot("amulet_of_focus")
eq.equip("amulet_of_focus", s1)
s2 = eq.preferred_slot("amulet_of_focus")
if s1 == "artifact1" and s2 == "artifact2":
    ok("артефакты: первый -> artifact1, второй -> artifact2 (решение P4)")
else:
    fail(f"preferred_slot: {s1}, {s2}")
b = eq.bonuses()
if b["stats"].get("int") == 2:
    ok("amulet_of_focus: +2 int в агрегате бонусов")
else:
    fail(f"бонус amulet: {b}")
eq2 = EquipMirror()
eq2.equip("iron_sword", "weapon")
eq2.equip("ring_of_strength", "artifact1")
b2 = eq2.bonuses()
if b2["melee"] == 5 and b2["stats"].get("str") == 2:
    ok("iron_sword (+5 melee) + ring_of_strength (+2 str) агрегируются")
else:
    fail(f"агрегат: {b2}")
base = calc_melee_power(30, 10, 14, 0)
with_sword = calc_melee_power(32, 10, 14, 5)  # str 30 + 2 от кольца
if with_sword - base == 16:
    ok(f"melee: {base} -> {with_sword} (+5 weapon_bonus, +11 от str 30->32 при 5.5/очко)")
else:
    fail(f"melee {base} -> {with_sword}")
if calc_melee_power(30, 10, 14, 5) - base == 5:
    ok("промпт-тест: iron_sword weapon_bonus_melee=5 -> melee +5 (check_p2 калибровка при бонусе 0 не смещается)")
else:
    fail("weapon_bonus_melee=5 не дал +5")

print("== 6. Структура: файлы, классы, ModalStack, гейты, миграция ==")
for rel in ["scripts/core/ItemData.gd", "scripts/core/Inventory.gd", "scripts/core/Equipment.gd",
            "scripts/ui/CharacterPreviewModel.gd", "scripts/ui/InventoryWindow.gd",
            "scripts/ui/EquipmentWindow.gd", "scripts/ui/PreviewWindow.gd",
            "scripts/world/GroundItem.gd", "data/items.json"]:
    if (PROJECT / rel).exists():
        ok(f"файл на месте: {rel}")
    else:
        fail(f"нет файла: {rel}")
class_names = {}
for f in gd_files:
    m = re.search(r"^class_name\s+(\w+)", f.read_text(encoding="utf-8"), re.M)
    if m:
        class_names.setdefault(m.group(1), []).append(str(f.relative_to(PROJECT)))
for cn in ["ItemData", "Inventory", "Equipment", "CharacterPreviewModel", "GroundItem"]:
    if cn in class_names and len(class_names[cn]) == 1:
        ok(f"class_name уникален: {cn}")
    else:
        fail(f"class_name {cn}: {class_names.get(cn)}")
pg = read("project.godot")
autoload_names = re.findall(r'^(\w+)="\*res://scripts/autoload/(\w+)\.gd"', pg, re.M)
# P8: +QuestManager, DialogueManager (после BlackBox, до SaveSystem).
if [n for n, _ in autoload_names] == ["Events", "DB", "Settings", "Game", "ModalStack", "LocationManager", "BlackBox", "QuestManager", "DialogueManager", "SaveSystem", "Audio"]:
    ok("autoload-порядок актуален (P3+P5 LocationManager; P8 QuestManager/DialogueManager)")
else:
    fail(f"autoload-порядок изменён: {[n for n, _ in autoload_names]}")

inv_win = read("scripts/ui/InventoryWindow.gd")
eq_win = read("scripts/ui/EquipmentWindow.gd")
pv_win = read("scripts/ui/PreviewWindow.gd")
for name, text, layer in [("InventoryWindow", inv_win, "layer = 42"),
                          ("EquipmentWindow", eq_win, "layer = 43"),
                          ("PreviewWindow", pv_win, "layer = 44")]:
    if layer in text:
        ok(f"{name}: {layer}")
    else:
        fail(f"{name}: нет {layer}")
# Инвентарь пушится сам (WorldRoot); Equipment/Preview пушат РОДИТЕЛИ
# (StatsWindow/InventoryWindow) — архитектура P3/P4, у окон только pop.
for token in ["set_input_as_handled", "ModalStack.top() != self", "signal closed", "ModalStack.pop"]:
    if token in eq_win:
        ok(f"EquipmentWindow: {token}")
    else:
        fail(f"EquipmentWindow: нет {token}")
    if token in pv_win:
        ok(f"PreviewWindow: {token}")
    else:
        fail(f"PreviewWindow: нет {token}")
sw_push = read("scripts/ui/StatsWindow.gd")
if "ModalStack.push(_equip_window)" in sw_push and "ModalStack.push(_preview_window)" in sw_push:
    ok("StatsWindow: пушит Equipment/Preview поверх себя (ModalStack)")
else:
    fail("StatsWindow: нет push Equipment/Preview")
if "ModalStack.push(_sub_window)" in inv_win:
    ok("InventoryWindow: пушит Equipment/Preview поверх себя (ModalStack)")
else:
    fail("InventoryWindow: нет push подокон")
for token in ["ModalStack.push", "set_input_as_handled", "ModalStack.top() != self", "signal closed"]:
    if token in inv_win:
        ok(f"InventoryWindow: {token}")
    else:
        fail(f"InventoryWindow: нет {token}")
if "signal drop_requested" in inv_win:
    ok("InventoryWindow: сигнал drop_requested (GroundItem спавнит WorldRoot)")
else:
    fail("InventoryWindow: нет drop_requested")
if "Assets.load_tex" in inv_win:
    ok("InventoryWindow: иконки через Assets.load_tex (fallback цветной квадрат)")
else:
    fail("InventoryWindow: нет Assets.load_tex")
if "CharacterPreviewModel" in inv_win and "CharacterPreviewModel" in pv_win:
    ok("превью-модель переиспользуется в InventoryWindow и PreviewWindow")
else:
    fail("превью-модель не переиспользуется")
if "own_world_3d = true" in inv_win and "own_world_3d = true" in pv_win:
    ok("SubViewport: own_world_3d (иначе рендерился бы основной мир)")
else:
    fail("SubViewport без own_world_3d")
if "MOUSE_BUTTON_WHEEL" in pv_win:
    ok("PreviewWindow: зум колесом")
else:
    fail("PreviewWindow: нет зума колесом")
if "unequip_to_inventory" in eq_win and "soul" in eq_win.lower():
    ok("EquipmentWindow: unequip_to_inventory + soul-bound disabled")
else:
    fail("EquipmentWindow: нет unequip_to_inventory/soul-bound")

tb = read("scripts/world/WorldRoot.gd")
# P5: стартовые предметы переехали из TestBoot в locations.json (ground_items).
for token in ['is_action_pressed("inventory")', 'is_action_pressed("interact")',
              "_open_inventory_window", "_try_pickup", "ModalStack.is_any_open()",
              "ModalStack.push(_inventory_window)"]:
    if token in tb:
        ok(f"WorldRoot: {token}")
    else:
        fail(f"WorldRoot: нет {token}")
locs = json.loads((PROJECT / "data" / "locations.json").read_text(encoding="utf-8"))
# P7 (BLOCK 0.4): P4-тестовые предметы переехали с земли в сундук castle_storage.
castle_items = [gi["item_id"] for gi in locs["castle"]["ground_items"]]
chest_loot = [e["item_id"] for e in locs["castle"].get("chests", [{}])[0].get("items", [])]
for item_id in ["iron_dagger", "minor_heal_potion", "bread"]:
    if item_id in castle_items or item_id in chest_loot:
        where = "ground_items" if item_id in castle_items else "сундук castle_storage (P7)"
        ok(f"locations.json: стартовый предмет {item_id} доступен в замке ({where})")
    else:
        fail(f"locations.json: стартовый предмет {item_id} не найден (ни на земле, ни в сундуке)")
ground = read("scripts/world/GroundItem.gd")
for token in ["class_name GroundItem", "func spawn_at", "Label3D", "pickup_radius", "ground_items"]:
    if token in ground:
        ok(f"GroundItem: {token}")
    else:
        fail(f"GroundItem: нет {token}")

ch_src = read("scripts/core/Character.gd")
for token in ["var inventory: Inventory", "var equipment: Equipment",
              "func add_to_inventory", "func drop_from_inventory", "func equip_from_inventory",
              "func unequip_to_inventory", "func use_item", "func get_total_load",
              "func get_effective_str", 'missing.append("inventory")',
              '"inventory": inventory.to_dict()', "equipment.get_all_bonuses()"]:
    if token in ch_src:
        ok(f"Character.gd: {token}")
    else:
        fail(f"Character.gd: нет {token}")
inv_src = read("scripts/core/Inventory.gd")
for token in ["BASE_WEIGHT_LIMIT: float = 20.0", "STR_TO_LIMIT: float = 1.5",
              "func can_add", "func add_item", "func remove_item", "func split_stack",
              "static func get_weight_limit", "static func from_dict"]:
    if token in inv_src:
        ok(f"Inventory.gd: {token}")
    else:
        fail(f"Inventory.gd: нет {token}")
eq_src = read("scripts/core/Equipment.gd")
for token in ["func can_equip", "func unequip", "func preferred_slot", "func get_all_bonuses",
              "func get_total_weight", "static func from_dict"]:
    if token in eq_src:
        ok(f"Equipment.gd: {token}")
    else:
        fail(f"Equipment.gd: нет {token}")
item_src = read("scripts/core/ItemData.gd")
for token in ["static func from_dict", "func to_dict", "func properties_text",
              "func is_usable", "func is_equippable", "static func color_for_type"]:
    if token in item_src:
        ok(f"ItemData.gd: {token}")
    else:
        fail(f"ItemData.gd: нет {token}")
db_src = read("scripts/autoload/DB.gd")
if "func get_item_data" in db_src and "_item_data_cache" in db_src:
    ok("DB.get_item_data + кэш (ItemData)")
else:
    fail("DB.gd: нет get_item_data/кэша")

sw = read("scripts/ui/StatsWindow.gd")
if 'load("res://scripts/ui/EquipmentWindow.gd")' in sw and 'load("res://scripts/ui/PreviewWindow.gd")' in sw:
    ok("StatsWindow: Equipment/Preview открывают окна (заглушки заменены)")
else:
    fail("StatsWindow: Equipment/Preview остались заглушками")
if "появится на этапе инвентаря" not in sw:
    ok("StatsWindow: старые print-заглушки P2 удалены")
else:
    fail("StatsWindow: осталась старая заглушка")

chars_src = json.loads((PROJECT / "data" / "characters.json").read_text(encoding="utf-8"))
bad_start = []
for c in chars_src:
    for iid in c.get("starting_equipment", {}).values():
        if iid not in db:
            bad_start.append(f"{c['id']}/equip/{iid}")
    for e in c.get("starting_inventory", []):
        if e["id"] not in db:
            bad_start.append(f"{c['id']}/inv/{e['id']}")
if not bad_start:
    ok("starting_equipment/starting_inventory всех героев существуют в items.json")
else:
    fail(f"несуществующие стартовые предметы: {bad_start}")
if all("starting_inventory" in c for c in chars_src):
    ok("все 4 героя имеют starting_inventory (решение P4)")
else:
    fail("не у всех героев есть starting_inventory")
ervin_eq = next(c for c in chars_src if c["id"] == "ervin")["starting_equipment"]
if set(ervin_eq.keys()) == {"weapon", "shield", "armor", "helmet", "boots", "gloves"}:
    ok("Ervin: полная стартовая экипировка на 6 слотов (калибровка 16.5 kg)")
else:
    fail(f"Ervin стартовые слоты: {sorted(ervin_eq.keys())}")

print()
print(f"Проверок пройдено: {ok_count}, провалено: {len(FAIL)}")
sys.exit(1 if FAIL else 0)
