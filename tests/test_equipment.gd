# test_equipment.gd — реальная Equipment + интеграция с Character:
# двуручное/щит, soul-bound, артефактные слоты, влияние на melee_power
# (замена зеркал check_p4 секций Equipment).
extends RefCounted


func run_all() -> void:
        _test_two_handed_and_shield()
        _test_shield_over_two_handed()
        _test_soulbound()
        _test_artifact_slots()
        _test_iron_sword_melee_bonus()


func _test_two_handed_and_shield() -> void:
        Assert.begin_case("equipment: двуручное снимает щит в сумку (решение P4)")
        var ch := Game.make_character("ervin", 1)  # стартово с wooden_shield
        ch.inventory.add_item("battle_axe", 1, null)
        Assert.assert_eq(ch.equipment.get_equipped("shield"), "wooden_shield", "стартовый щит надет")
        Assert.assert_true(ch.equip_from_inventory("battle_axe"), "надеть battle_axe (двуручное)")
        Assert.assert_eq(ch.equipment.get_equipped("weapon"), "battle_axe", "battle_axe в weapon")
        Assert.assert_eq(ch.equipment.get_equipped("shield"), "", "щит-слот пуст")
        Assert.assert_eq(ch.inventory.count_item("wooden_shield"), 1, "щит вернулся в сумку")
        Assert.assert_eq(ch.inventory.count_item("battle_axe"), 0, "battle_axe ушёл из сумки")
        Assert.assert_eq(ch.inventory.count_item("sword_rusty"), 1, "старый sword_rusty тоже в сумку")
        Assert.end_case()


func _test_shield_over_two_handed() -> void:
        Assert.begin_case("equipment: щит поверх двуручного запрещён (can_equip false)")
        var ch := Game.make_character("ervin", 1)
        ch.inventory.clear()
        ch.equipment.slots["weapon"] = "battle_axe"  # двуручное прямо в слот
        ch.equipment.slots["shield"] = ""  # снимаем стартовый щит — чистый сценарий
        ch.inventory.add_item("iron_shield", 1, null)
        var shield := DB.get_item_data("iron_shield")
        Assert.assert_false(ch.equipment.can_equip(shield, "shield"), "can_equip щит поверх двуручного")
        Assert.assert_false(ch.equip_from_inventory("iron_shield"), "equip_from_inventory отклонён")
        Assert.assert_eq(ch.equipment.get_equipped("shield"), "", "щит-слот по-прежнему пуст")
        Assert.assert_eq(ch.inventory.count_item("iron_shield"), 1, "щит остался в сумке")
        Assert.assert_eq(ch.equipment.get_equipped("weapon"), "battle_axe", "оружие не изменилось")
        Assert.end_case()


func _test_soulbound() -> void:
        Assert.begin_case("equipment: soul-bound нельзя надеть из сумки и снять")
        var ch := Game.make_character("ervin", 1)
        ch.inventory.clear()
        ch.inventory.add_item("dagger_of_shadows", 1, null)  # soulbound=true в items.json
        Assert.assert_false(ch.equip_from_inventory("dagger_of_shadows"), "надеть soul-bound из сумки нельзя")
        # Ставим в слот «как будто надето давно» (стартовое снаряжение персонажа).
        ch.equipment.slots["weapon"] = "dagger_of_shadows"
        Assert.assert_eq(ch.equipment.unequip("weapon"), "", "Equipment.unequip soul-bound -> ''")
        Assert.assert_false(ch.unequip_to_inventory("weapon"), "unequip_to_inventory -> false")
        Assert.assert_eq(ch.equipment.get_equipped("weapon"), "dagger_of_shadows", "предмет остался в слоте")
        Assert.assert_eq(ch.inventory.count_item("dagger_of_shadows"), 1, "soul-bound остался в сумке (не потрачен при отказе)")
        # soulbound через список CharacterData (id может отсутствовать в items.json —
        # квестовый предмет 'ervin_family_blade'; DB вернёт null, но список решает).
        ch.equipment.slots["helmet"] = "ervin_family_blade"
        Assert.assert_true(ch.equipment.is_slot_soulbound("helmet", ch.data), "id в data.soulbound_items -> soul-bound")
        Assert.assert_false(ch.equipment.is_slot_soulbound("helmet", null), "null-data: только флаг предмета (DB null) -> false")
        ch.equipment.slots["helmet"] = ""
        Assert.end_case()


func _test_artifact_slots() -> void:
        Assert.begin_case("equipment: артефакт -> первый свободный из artifact1/2")
        var ch := Game.make_character("vivien", 1)
        ch.inventory.clear()
        ch.inventory.add_item("ring_of_strength", 2, null)  # 2 копии
        Assert.assert_true(ch.equip_from_inventory("ring_of_strength"), "первое кольцо")
        Assert.assert_eq(ch.equipment.get_equipped("artifact1"), "ring_of_strength", "первое -> artifact1")
        Assert.assert_true(ch.equip_from_inventory("ring_of_strength"), "второе кольцо")
        Assert.assert_eq(ch.equipment.get_equipped("artifact2"), "ring_of_strength", "второе -> artifact2")
        Assert.assert_eq(ch.inventory.count_item("ring_of_strength"), 0, "обе копии надеты")
        # Третья копия: оба заняты -> замещается artifact1, старое кольцо в сумку.
        ch.inventory.add_item("ring_of_strength", 1, null)
        Assert.assert_true(ch.equip_from_inventory("ring_of_strength"), "третье кольцо")
        Assert.assert_eq(ch.equipment.get_equipped("artifact1"), "ring_of_strength", "artifact1 замещён")
        Assert.assert_eq(ch.inventory.count_item("ring_of_strength"), 1, "старая копия вернулась в сумку")
        # Обе копии в слотах (artifact1 замещён третьей, artifact2 — вторая): +2+2 = 4 str.
        Assert.assert_eq(ch.equipment.get_all_bonuses()["stats"].get("str", 0), 4, "две копии кольца -> +4 str")
        Assert.end_case()


func _test_iron_sword_melee_bonus() -> void:
        Assert.begin_case("equipment: iron_sword -> melee_power +5 (приёмочный тест P4)")
        var ch := Game.make_character("kael", 1)  # стартовый bow_short: weapon_bonus 0
        ch.inventory.clear()
        var melee_before := ch.get_melee_power()
        Assert.assert_eq(ch.equipment.get_all_bonuses()["melee_bonus"], 0, "стартовый лук без melee-бонуса")
        ch.inventory.add_item("iron_sword", 1, null)
        Assert.assert_true(ch.equip_from_inventory("iron_sword"), "надеть iron_sword")
        var melee_after := ch.get_melee_power()
        Assert.assert_eq(melee_after - melee_before, 5, "прирост melee_power == weapon_bonus_melee")
        Assert.assert_eq(ch.equipment.get_all_bonuses()["melee_bonus"], 5, "агрегат melee_bonus = 5")
        # Снятие возвращает мощность.
        Assert.assert_true(ch.unequip_to_inventory("weapon"), "снять iron_sword")
        Assert.assert_eq(ch.get_melee_power(), melee_before, "после снятия melee_power вернулся")
        Assert.end_case()
