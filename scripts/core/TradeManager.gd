# class_name TradeManager — чистая логика торговли (P7; мануал стр. 33-34 TRADE).
# RefCounted, только статические функции — тестируемо без сцены.
# Данные — res://data/traders.json (DB.get_table("traders")).
#
# РЕШЕНИЯ P7 (по требованию промпта «зафиксировать»):
# 1. Цены: buy_price = value предмета × 1.5 (округление), sell_price = value × 0.5;
#    price_override торговца заменяет БАЗУ для покупки (продажа всё равно ×0.5
#    от value — перекуп по override не даёт арбитража). Итог clamp >= 1.
# 2. Золото торговца НЕ бесконечно: покупка уменьшает его, продажа увеличивает.
#    Состояние золота живёт в Game.world_flags["trader_gold"][trader_id] —
#    едет с сейвом (init из traders.json при первом обращении). Это закрывает
#    анти-паттерн «infinite gold» (ANTH_PATTERNS P7).
# 3. Арбитраж buy→sell закрыт арифметикой: buy 1.5×value, sell 0.5×value —
#    цикл всегда теряет золото (даже с price_override: buy по override, sell 0.5×value,
#    override <= 2×value гарантируется данными; check_p7 проверяет).
class_name TradeManager
extends RefCounted

const BUY_MULTIPLIER: float = 1.5
const SELL_MULTIPLIER: float = 0.5
const TRADER_GOLD_FLAG: String = "trader_gold"


# ---------- Золото торговца (world_flags — состояние с сейвом) ----------

static func get_trader_gold(trader_id: String) -> int:
        var trader: Dictionary = DB.get_table("traders").get(trader_id, {})
        if trader.is_empty():
                return 0
        var gold_map: Dictionary = Game.world_flags.get(TRADER_GOLD_FLAG, {})
        if gold_map.has(trader_id):
                return int(gold_map[trader_id])
        return int(trader.get("gold", 0))


static func _set_trader_gold(trader_id: String, value: int) -> void:
        var gold_map: Dictionary = Game.world_flags.get(TRADER_GOLD_FLAG, {})
        gold_map[trader_id] = maxi(value, 0)
        Game.world_flags[TRADER_GOLD_FLAG] = gold_map


static func trader_record(trader_id: String) -> Dictionary:
        var record: Variant = DB.get_table("traders").get(trader_id, {})
        return record if record is Dictionary else {}


# ---------- Цены ----------

## Цена покупки героем (value × 1.5 или price_override; clamp >= 1).
## P12: character != null -> перк trade_bonus (trader: buy × 0.9) — решение:
## параметр опциональный, старые вызовы (P7-тесты) дают прежние цены.
static func buy_price(trader_id: String, item_id: String, character: Character = null) -> int:
        var item := DB.get_item_data(item_id)
        if item == null:
                return 0
        var trader := trader_record(trader_id)
        var base := float(item.value)
        for entry in trader.get("items_buy", []):
                if String(entry.get("item_id", "")) == item_id and entry.has("price_override"):
                        base = float(entry.get("price_override", base))
                        break
        var price := maxi(1, int(round(base * BUY_MULTIPLIER)))
        if character != null:
                price = maxi(1, int(round(float(price) * (1.0 - _trade_bonus(character, "buy")))))
        return price


## Цена продажи торговцу (value × 0.5; clamp >= 1). P12: trade_bonus (sell).
static func sell_price(_trader_id: String, item_id: String, character: Character = null) -> int:
        var item := DB.get_item_data(item_id)
        if item == null:
                return 0
        var price := maxi(1, int(round(float(item.value) * SELL_MULTIPLIER)))
        if character != null:
                price = maxi(1, int(round(float(price) * (1.0 + _trade_bonus(character, "sell")))))
        return price


## P12: сумма trade_bonus перков по направлению (effect.target: "both"/"buy"/"sell").
static func _trade_bonus(character: Character, direction: String) -> float:
        var total := 0.0
        var table: Dictionary = DB.get_table("perks")
        for pid in character.perks:
                var effect: Dictionary = table.get(pid, {}).get("effect", {})
                if String(effect.get("type", "")) != "trade_bonus":
                        continue
                if ["both", direction].has(String(effect.get("target", "both"))):
                        total += float(effect.get("value", 0.0))
        return total


# ---------- Проверки ----------

## Товар есть в ассортименте торговца (items_buy).
static func in_assortment(trader_id: String, item_id: String) -> bool:
        for entry in trader_record(trader_id).get("items_buy", []):
                if String(entry.get("item_id", "")) == item_id:
                        return true
        return false


## Торговец покупает этот ТИП предмета (buys_types — item_type из items.json).
static func buys_type(trader_id: String, item_id: String) -> bool:
        var item := DB.get_item_data(item_id)
        if item == null:
                return false
        var types: Array = trader_record(trader_id).get("buys_types", [])
        return types.has(item.item_type)


static func can_buy(character: Character, trader_id: String, item_id: String) -> bool:
        if character == null or not in_assortment(trader_id, item_id):
                return false
        var price := buy_price(trader_id, item_id, character)
        if Game.gold < price:
                return false
        return character.inventory.can_add(item_id, 1, character)


static func can_sell(character: Character, trader_id: String, item_id: String) -> bool:
        if character == null or character.inventory.count_item(item_id) < 1:
                return false
        if not buys_type(trader_id, item_id):
                return false
        return get_trader_gold(trader_id) >= sell_price(trader_id, item_id, character)


# ---------- Операции ----------

## Покупка: {ok, item_id, count, total_price, reason}. Gold героя и торговца
## меняются согласованно (анти-паттерн infinite gold решением 2).
static func buy(character: Character, trader_id: String, item_id: String) -> Dictionary:
        if not can_buy(character, trader_id, item_id):
                var reason := "not in assortment"
                if in_assortment(trader_id, item_id):
                        reason = "not enough gold" if Game.gold < buy_price(trader_id, item_id, character) \
                                        else "inventory full"
                BlackBox.log("trade.buy", {"item": item_id, "trader": trader_id, "ok": false, "reason": reason})
                return {"ok": false, "item_id": item_id, "count": 0, "total_price": 0, "reason": reason}
        var price := buy_price(trader_id, item_id, character)
        Game.add_gold(-price)
        _set_trader_gold(trader_id, get_trader_gold(trader_id) + price)
        var added := character.add_to_inventory(item_id, 1)
        if not added:
                # Weight-гейт сработал между can_buy и добавлением (не должен, но
                # защищаемся): откат золота — транзакция атомарна.
                Game.add_gold(price)
                _set_trader_gold(trader_id, get_trader_gold(trader_id) - price)
                BlackBox.log("trade.buy", {"item": item_id, "trader": trader_id, "ok": false, "reason": "inventory full"})
                return {"ok": false, "item_id": item_id, "count": 0, "total_price": price, "reason": "inventory full"}
        BlackBox.log("trade.buy", {"item": item_id, "trader": trader_id, "ok": true,
                        "price": price, "trader_gold": get_trader_gold(trader_id)})
        return {"ok": true, "item_id": item_id, "count": 1, "total_price": price, "reason": ""}


## Продажа: {ok, item_id, count, total_price, reason}.
static func sell(character: Character, trader_id: String, item_id: String) -> Dictionary:
        if not can_sell(character, trader_id, item_id):
                var reason := "trader does not buy this type"
                if buys_type(trader_id, item_id):
                        reason = "nothing to sell" if character.inventory.count_item(item_id) < 1 \
                                        else "trader has not enough gold"
                BlackBox.log("trade.sell", {"item": item_id, "trader": trader_id, "ok": false, "reason": reason})
                return {"ok": false, "item_id": item_id, "count": 0, "total_price": 0, "reason": reason}
        var price := sell_price(trader_id, item_id, character)
        if not character.drop_from_inventory(item_id, 1):
                BlackBox.log("trade.sell", {"item": item_id, "trader": trader_id, "ok": false, "reason": "remove failed"})
                return {"ok": false, "item_id": item_id, "count": 0, "total_price": 0, "reason": "remove failed"}
        Game.add_gold(price)
        _set_trader_gold(trader_id, get_trader_gold(trader_id) - price)
        BlackBox.log("trade.sell", {"item": item_id, "trader": trader_id, "ok": true,
                        "price": price, "trader_gold": get_trader_gold(trader_id)})
        return {"ok": true, "item_id": item_id, "count": 1, "total_price": price, "reason": ""}


## Обновление ассортимента (refresh_days) — на P7 ассортимент ФИКСИРОВАННЫЙ;
## метод — заготовка P8/P9 (документировано в STATUS).
static func refresh_trader(_trader_id: String) -> void:
        pass
