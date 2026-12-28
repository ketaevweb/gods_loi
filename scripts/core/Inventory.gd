# class_name Inventory — сумка персонажа: плоский массив стаков, вес, split.
# Мануал p.10: сетка предметов, стаки, RMB = split + свойства; при переполнении
# новый предмет падает на землю (вызывающий код — TestBoot/GroundItem).
# Структура items — Array[Dictionary] {item_id, count}: простая сериализация,
# UI (InventoryWindow) сам группирует в сетку.
# ВЕС (решение P4): Load на скриншоте мануала (стр. 11, «Load: 39.9 kg») — это
# вес ВСЕГО переносимого: надетое снаряжение + сумка. Поэтому can_add сравнивает
# Character.get_total_load() (экипировка + сумка) с лимитом от Str (см. ниже).
class_name Inventory
extends RefCounted

# Лимит переносимого веса (мануал p.12: Str = переносимый вес).
# Решение P4: limit = 20 + eff_str * 1.5.
#   Ervin lvl 14 (str 30, с бонусами предметов) -> 65.0 kg  — Load 39.9 помещается;
#   str 10 -> 35.0 kg — заметно меньше; стартовый Load Ervin (20.0 kg) помещается.
const BASE_WEIGHT_LIMIT: float = 20.0
const STR_TO_LIMIT: float = 1.5

var items: Array[Dictionary] = []  # [{item_id: String, count: int}]


func get_total_weight() -> float:
        var total := 0.0
        for stack in items:
                var item := DB.get_item_data(String(stack.get("item_id", "")))
                if item == null:
                        continue
                total += item.weight * float(int(stack.get("count", 0)))
        return total


## Лимит веса от эффективной силы владельца (с бонусами экипировки, мануал p.12).
## owner == null -> INF (внутренние операции UI без weight-гейта).
static func get_weight_limit(owner: Character) -> float:
        if owner == null:
                return INF
        return BASE_WEIGHT_LIMIT + float(owner.get_effective_str()) * STR_TO_LIMIT


## Влезет ли предмет с учётом веса (Load = снаряжение + сумка) и лимита Str.
func can_add(item_id: String, count: int = 1, owner: Character = null) -> bool:
        var item := DB.get_item_data(item_id)
        if item == null or count <= 0:
                return false
        if owner == null:
                return true  # weight-гейт на вызывающем (UI-операции без смены нагрузки)
        var added_weight := item.weight * float(count)
        return owner.get_total_load() + added_weight <= get_weight_limit(owner) + 0.001


## Добавляет предмет(ы), раскладывая по стакам до max_stack; false — не влезает
## по весу (вызывающий спавнит GroundItem — мануал p.10 «падает на землю»).
func add_item(item_id: String, count: int = 1, owner: Character = null) -> bool:
        if not can_add(item_id, count, owner):
                return false
        var item := DB.get_item_data(item_id)
        if item == null:
                return false
        var remaining := count
        if item.stackable:
                for stack in items:
                        if String(stack.get("item_id", "")) != item_id:
                                continue
                        var space: int = item.max_stack - int(stack.get("count", 0))
                        if space <= 0:
                                continue
                        var take := mini(remaining, space)
                        stack["count"] = int(stack.get("count", 0)) + take
                        remaining -= take
                        if remaining <= 0:
                                return true
        while remaining > 0:
                var take := mini(remaining, item.max_stack)
                items.append({"item_id": item_id, "count": take})
                remaining -= take
        return true


func remove_item(item_id: String, count: int = 1) -> bool:
        if count_item(item_id) < count:
                return false
        var remaining := count
        var idx := items.size() - 1
        while idx >= 0 and remaining > 0:
                var stack := items[idx]
                if String(stack.get("item_id", "")) == item_id:
                        var take := mini(int(stack.get("count", 0)), remaining)
                        stack["count"] = int(stack.get("count", 0)) - take
                        remaining -= take
                        if int(stack.get("count", 0)) <= 0:
                                items.remove_at(idx)
                idx -= 1
        return true


func count_item(item_id: String) -> int:
        var total := 0
        for stack in items:
                if String(stack.get("item_id", "")) == item_id:
                        total += int(stack.get("count", 0))
        return total


## Split (мануал p.10 RMB): count предметов отделяются от ОДНОГО стека в новый.
## count должен быть МЕНЬШЕ размера стека; вес суммарно не меняется.
## Пример промпта: стак 5, split 2 -> стак 3 + стак 2.
func split_stack(item_id: String, count: int) -> bool:
        if count <= 0:
                return false
        for stack in items:
                if String(stack.get("item_id", "")) == item_id and int(stack.get("count", 0)) > count:
                        stack["count"] = int(stack.get("count", 0)) - count
                        items.append({"item_id": item_id, "count": count})
                        return true
        return false


func get_all_stacks() -> Array[Dictionary]:
        var copy: Array[Dictionary] = []
        for stack in items:
                copy.append(stack.duplicate(true))
        return copy


func clear() -> void:
        items.clear()


func to_dict() -> Dictionary:
        var copy: Array = []
        for stack in items:
                copy.append(stack.duplicate(true))
        return {"items": copy}


static func from_dict(d: Dictionary) -> Inventory:
        var inv := Inventory.new()
        var raw_items: Variant = d.get("items", [])
        if raw_items is Array:
                for entry in raw_items:
                        if entry is Dictionary:
                                var item_id := String(entry.get("item_id", ""))
                                var count := maxi(int(entry.get("count", 0)), 0)
                                # Битые/пустые стаки отбрасываем; неизвестный id оставляем —
                                # DB.get_item_data вернёт null, UI покажет плейсхолдер (правило 5).
                                if not item_id.is_empty() and count > 0:
                                        inv.items.append({"item_id": item_id, "count": count})
        return inv
