# class_name AlchemyManager — чистая логика алхимии (P7; мануал стр. 31-33).
# RefCounted, только статические функции — тестируемо без сцены (как
# BattleFormulas/TurnQueue). Данные — res://data/recipes.json (DB.get_table).
#
# РЕШЕНИЯ P7 (по требованию промпта «зафиксировать»):
# 1. Крафт ДОСТУПЕН ТОЛЬКО у NPC-алхимика (Alchemist Mira — «у неё станок»,
#    окно AlchemyWindow открывается из её диалога/кнопки Alchemy в Stats).
#    Предмет alembic добавлен в items.json как задел на P9 (портативный крафт),
#    на P7 НЕ открывает крафт где угодно (проверка инструмента упрощена).
# 2. Провал крафта = потеря ПОЛОВИНЫ ингредиентов (округление вверх, «частичный
#    успех» — вариант промпта); успеха нет, предмет не создаётся.
# 3. Шанс успеха: success_chance рецепта + бонус ранга Mage: Apprentice +0,
#    Adept +0.10, Expert +0.20 (Master = Expert +0.20), clamp 0.95.
# 4. Все броски строго через Game.rng (детерминизм P4.6).
class_name AlchemyManager
extends RefCounted

const RANK_BONUS: Dictionary = {"": 0.0, "Apprentice": 0.0, "Adept": 0.10, "Expert": 0.20, "Master": 0.20}
const SUCCESS_CAP: float = 0.95


## Все рецепты таблицы recipes.json (сырые записи в порядке файла).
static func all_recipes() -> Array[Dictionary]:
        var out: Array[Dictionary] = []
        for recipe in DB.get_table("recipes").values():
                out.append(recipe)
        return out


## Рецепты, доступные герою по рангу Mage (ранг >= min_mage_rank рецепта).
static func known_recipes(character: Character) -> Array[Dictionary]:
        var out: Array[Dictionary] = []
        if character == null:
                return out
        var rank := character.mage_rank()
        for recipe in all_recipes():
                if SpellData.rank_sufficient(rank, String(recipe.get("min_mage_rank", ""))):
                        out.append(recipe)
        return out


## Скорректированный шанс успеха (формула — решение 3, документировано в BALANCE.md).
static func adjusted_success_chance(character: Character, recipe: Dictionary) -> float:
        var base := float(recipe.get("success_chance", 0.0))
        var rank := "" if character == null else character.mage_rank()
        var bonus := float(RANK_BONUS.get(rank, 0.0))
        # P12: перк alchemist (+% к шансу крафта; cap общий с рангом).
        if character != null:
                bonus += character.perk_sum("craft_bonus")
        return minf(base + bonus, SUCCESS_CAP)


## can_craft: ранг достаточен (известен в списке known_recipes), все ингредиенты
## в сумке, результат помещается по весу (weight-гейт Inventory.can_add).
static func can_craft(character: Character, recipe_id: String) -> bool:
        if character == null:
                return false
        var recipe := DB.get_recipe(recipe_id)
        if recipe.is_empty():
                return false
        if not known_recipes(character).any(func(r: Dictionary) -> bool: return String(r.get("id", "")) == recipe_id):
                return false
        for ingredient in recipe.get("ingredients", []):
                var item_id := String(ingredient.get("item_id", ""))
                if character.inventory.count_item(item_id) < int(ingredient.get("count", 1)):
                        return false
        var result_id := String(recipe.get("result_item_id", ""))
        var result_count := int(recipe.get("result_count", 1))
        return character.inventory.can_add(result_id, result_count, character)


## Крафт: {ok, success, consumed, produced, reason}. ok=false — рецепт/условия
## не прошли (ничего не списано). success=false — бросок провалился: списана
## ПОЛОВИНА ингредиентов (ceil), предмет не создан (решение 2).
static func craft(character: Character, recipe_id: String) -> Dictionary:
        var recipe := DB.get_recipe(recipe_id)
        if recipe.is_empty():
                return {"ok": false, "success": false, "consumed": [], "produced": [], "reason": "unknown recipe"}
        if not can_craft(character, recipe_id):
                return {"ok": false, "success": false, "consumed": [], "produced": [], "reason": "requirements not met"}
        var chance := adjusted_success_chance(character, recipe)
        var roll := Game.rng.randf()
        var success := roll < chance
        var consumed: Array[Dictionary] = []
        var produced: Array[Dictionary] = []
        if success:
                for ingredient in recipe.get("ingredients", []):
                        var item_id := String(ingredient.get("item_id", ""))
                        var count := int(ingredient.get("count", 1))
                        if not character.inventory.remove_item(item_id, count):
                                push_warning("AlchemyManager: не удалось списать '%s' — крафт прерван" % item_id)
                                return {"ok": false, "success": false, "consumed": [], "produced": [], "reason": "consume failed"}
                        consumed.append({"item_id": item_id, "count": count})
                var result_id := String(recipe.get("result_item_id", ""))
                var result_count := int(recipe.get("result_count", 1))
                # Результат кладём напрямую в inventory (can_add уже проверен в can_craft).
                character.inventory.add_item(result_id, result_count, null)
                produced.append({"item_id": result_id, "count": result_count})
        else:
                # Частичный успех: теряется ПОЛОВИНА каждого ингредиента (ceil).
                for ingredient in recipe.get("ingredients", []):
                        var item_id := String(ingredient.get("item_id", ""))
                        var count := int(ingredient.get("count", 1))
                        var lost := mini(count, int(ceil(count * 0.5)))
                        if lost > 0:
                                character.inventory.remove_item(item_id, lost)
                                consumed.append({"item_id": item_id, "count": lost})
        Events.inventory_changed.emit()
        BlackBox.log("alchemy.craft", {
                "recipe": recipe_id, "success": success, "roll": roll, "chance": chance,
                "char": "" if character == null else character.data.id,
        })
        return {"ok": true, "recipe": recipe_id, "success": success, "consumed": consumed,
                        "produced": produced, "chance": chance, "roll": roll,
                        "reason": "craft %s" % ("succeeded" if success else "failed (lost half of ingredients)")}
