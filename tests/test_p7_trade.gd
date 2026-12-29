# test_p7_trade.gd — торговля (промпт 5.1): цены buy ×1.5 / sell ×0.5 (+override),
# can_buy/can_sell (золото/ассортимент/тип), транзакции buy/sell (золото героя и
# торговца движется согласованно — анти-паттерн infinite gold), персистентность
# золота торговца в world_flags через serialize/deserialize.
extends RefCounted


func run_all() -> void:
        _test_prices()
        _test_can_buy_can_sell()
        _test_buy_transaction()
        _test_sell_transaction()
        _test_trader_gold_persistence()


func _ervin() -> Character:
        Game.set_active(1)
        return Game.get_active_character()


func _test_prices() -> void:
        Assert.begin_case("p7_trade: цены buy = value × 1.5, sell = value × 0.5, override")
        Game.new_game(12345)
        # minor_heal_potion value 25 -> buy 38 (round(37.5)), sell 13 (round(12.5)).
        Assert.assert_eq(TradeManager.buy_price("trader_elena", "minor_heal_potion"), 38,
                        "buy minor_heal_potion 25 -> 38")
        Assert.assert_eq(TradeManager.sell_price("trader_elena", "minor_heal_potion"), 13,
                        "sell minor_heal_potion 25 -> 13")
        # bread value 3, price_override 2 -> buy 3 (2*1.5), sell 2 (3*0.5).
        Assert.assert_eq(TradeManager.buy_price("trader_elena", "bread"), 3,
                        "override bread: base 2 -> buy 3")
        Assert.assert_eq(TradeManager.sell_price("trader_elena", "bread"), 2,
                        "sell от БАЗОВОГО value (арбитраж закрыт)")
        # Дешёвое: value 1 -> clamp >= 1 (key_rusty buy 2, sell 1).
        Assert.assert_eq(TradeManager.buy_price("trader_elena", "key_rusty"), 2, "buy clamp min 1")
        Assert.assert_eq(TradeManager.sell_price("trader_elena", "key_rusty"), 1, "sell clamp min 1")
        Assert.assert_eq(TradeManager.buy_price("trader_elena", "no_such_item"), 0,
                        "неизвестный предмет -> 0")
        Assert.end_case()


func _test_can_buy_can_sell() -> void:
        Assert.begin_case("p7_trade: can_buy/can_sell — ассортимент, золото, тип")
        Game.new_game(12345)
        var ervin := _ervin()
        ervin.inventory.clear()  # стартовый набор не влияет на can_sell-проверки
        Assert.assert_true(TradeManager.in_assortment("trader_elena", "minor_heal_potion"),
                        "зелье в ассортименте Elena")
        Assert.assert_false(TradeManager.in_assortment("magister_orlof", "minor_heal_potion"),
                        "Orlof не торгует предметами")
        Assert.assert_true(TradeManager.can_buy(ervin, "trader_elena", "minor_heal_potion"),
                        "can_buy: gold 100 >= 38")
        Assert.assert_false(TradeManager.can_buy(ervin, "magister_orlof", "minor_heal_potion"),
                        "can_buy у Orlof — false")
        Game.add_gold(-100)  # gold 0
        Assert.assert_false(TradeManager.can_buy(ervin, "trader_elena", "minor_heal_potion"),
                        "can_buy без золота — false")
        Game.add_gold(200)   # gold 200
        # can_sell: у героя нет товара -> false; даём bread (food — Elena покупает).
        Assert.assert_false(TradeManager.can_sell(ervin, "trader_elena", "bread"),
                        "can_sell без товара — false")
        ervin.inventory.add_item("bread", 2, null)
        Assert.assert_true(TradeManager.can_sell(ervin, "trader_elena", "bread"),
                        "can_sell bread Elena (food в buys_types)")
        Assert.assert_false(TradeManager.can_sell(ervin, "alchemist_mira", "bread"),
                        "Mira не покупает food (только potion/ingredient)")
        # Золота торговца меньше цены продажи -> false.
        Game.world_flags["trader_gold"] = {"alchemist_mira": 0}
        ervin.inventory.add_item("herb_bloodroot", 1, null)
        Assert.assert_false(TradeManager.can_sell(ervin, "alchemist_mira", "herb_bloodroot"),
                        "trader.gold 0 — не может купить даже ингредиент")
        Game.world_flags.erase("trader_gold")
        Assert.end_case()


func _test_buy_transaction() -> void:
        Assert.begin_case("p7_trade: buy — золото героя/торговца движется согласованно")
        Game.new_game(12345)
        var ervin := _ervin()
        ervin.inventory.clear()  # считаем купленный предмет точно (без стартовых)
        var gold_before := Game.gold                      # 100
        var trader_before := TradeManager.get_trader_gold("trader_elena")  # 500
        var result := TradeManager.buy(ervin, "trader_elena", "minor_heal_potion")
        Assert.assert_true(bool(result.get("ok", false)), "buy ok")
        Assert.assert_eq(int(result.get("total_price", 0)), 38, "цена 38")
        Assert.assert_eq(Game.gold, gold_before - 38, "золото героя уменьшено на 38")
        Assert.assert_eq(TradeManager.get_trader_gold("trader_elena"), trader_before + 38,
                        "золото торговца увеличено (деньги не исчезают)")
        Assert.assert_eq(ervin.inventory.count_item("minor_heal_potion"), 1, "предмет в сумке")
        # Отказ без золота: транзакция ничего не меняет.
        Game.add_gold(-(Game.gold))  # gold 0
        var fail := TradeManager.buy(ervin, "trader_elena", "heal_potion")
        Assert.assert_false(bool(fail.get("ok", true)), "buy без золота отклонён")
        Assert.assert_eq(ervin.inventory.count_item("heal_potion"), 0, "предмет НЕ добавлен")
        Assert.assert_eq(TradeManager.get_trader_gold("trader_elena"), trader_before + 38,
                        "золото торговца не изменилось при отказе")
        Assert.end_case()


func _test_sell_transaction() -> void:
        Assert.begin_case("p7_trade: sell — предмет уходит, золото героя/торговца движется обратно")
        Game.new_game(12345)
        var ervin := _ervin()
        ervin.inventory.clear()  # только 3 тестовых bread (без стартовых)
        ervin.inventory.add_item("bread", 3, null)
        var gold_before := Game.gold
        var trader_before := TradeManager.get_trader_gold("trader_elena")
        var result := TradeManager.sell(ervin, "trader_elena", "bread")
        Assert.assert_true(bool(result.get("ok", false)), "sell ok")
        Assert.assert_eq(int(result.get("total_price", 0)), 2, "цена продажи 2")
        Assert.assert_eq(Game.gold, gold_before + 2, "золото героя выросло на 2")
        Assert.assert_eq(TradeManager.get_trader_gold("trader_elena"), trader_before - 2,
                        "золото торговца уменьшено (infinite gold закрыт)")
        Assert.assert_eq(ervin.inventory.count_item("bread"), 2, "1 bread продан")
        # Продажа типа, которого торговец не покупает.
        ervin.inventory.add_item("iron_sword", 1, null)
        var weapon_fail := TradeManager.sell(ervin, "alchemist_mira", "iron_sword")
        Assert.assert_false(bool(weapon_fail.get("ok", true)), "Mira не покупает weapon")
        Assert.assert_eq(Game.gold, gold_before + 2, "золото не изменилось при отказе")
        Assert.end_case()


func _test_trader_gold_persistence() -> void:
        Assert.begin_case("p7_trade: золото торговца персистентно (world_flags -> сейв)")
        Game.new_game(12345)
        var ervin := _ervin()
        ervin.inventory.clear()
        TradeManager.buy(ervin, "trader_elena", "minor_heal_potion")  # 500 -> 538
        var snapshot := Game.serialize()
        Assert.assert_true(snapshot.get("world_flags", {}).has("trader_gold"),
                        "world_flags несёт trader_gold")
        # Мутируем и восстанавливаем из снапшота.
        TradeManager.sell(ervin, "trader_elena", "minor_heal_potion")  # 538 -> 525 (sell 13)
        Assert.assert_eq(TradeManager.get_trader_gold("trader_elena"), 525, "после продажи 525 (538-13)")
        Game.deserialize(snapshot)
        Assert.assert_eq(TradeManager.get_trader_gold("trader_elena"), 538,
                        "deserialize вернул 538 (персистентность)")
        # Без флага — дефолт из traders.json.
        Game.world_flags.erase("trader_gold")
        Assert.assert_eq(TradeManager.get_trader_gold("alchemist_mira"), 300,
                        "дефолт из traders.json (Mira 300)")
        Assert.end_case()
