# CampWindow — лагерь (P9, мануал p.35 FOOD AND CAMPING: Alt+C). ModalStack-
# модал layer=43. Логика отделена от UI (headless-тестируется в test_p9_camp):
#   can_rest() — гейты: time_locked-локация, живых нет, не хватает еды/воды;
#   rest()     — сон до ближайшего 06:00 (ровно в 06:00 — сутки), ПОЛНОЕ
#                восстановление hp/mp живым, расход 1 еда + 1 вода на каждого
#                живого героя из общего пула инвентарей партии (детерминированный
#                порядок партии), насыщение food −25 / water −30 за ночь плюс
#                значения съеденного; журнал «Rested at ... until Day N, 06:00».
# Решения P9 (STATUS): полное восстановление (не %), автосейв после отдыха НЕТ,
# голодная ночь не убивает (hp clamp >= 1 — как poison-tick P6).
extends CanvasLayer

signal closed

const LAYER: int = 43
const FOOD_DRAIN: float = 25.0
const WATER_DRAIN: float = 30.0

var _info_label: Label
var _warning_label: Label
var _rest_btn: Button
var _result: Dictionary = {}


func _ready() -> void:
        layer = LAYER
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        _build_ui()
        _refresh()


func _unhandled_input(event: InputEvent) -> void:
        if not event.is_action_pressed("pause") and not event.is_action_pressed("camp"):
                return
        if ModalStack.top() != self:
                return
        close()
        get_viewport().set_input_as_handled()


func close() -> void:
        closed.emit()
        ModalStack.pop()
        if not ModalStack.is_any_open():
                Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ---------- Логика (headless-тестируется) ----------

## Живые члены партии в детерминированном порядке.
func _alive_characters() -> Array[Character]:
        var out: Array[Character] = []
        for ch in Game.party:
                if ch != null and ch.hp > 0:
                        out.append(ch)
        return out


## Признак «это еда» (употребимо в лагере): food_value > 0.
func _is_food(item: ItemData) -> bool:
        return item != null and item.food_value > 0.0


## Признак «это вода»: water_value > 0.
func _is_water(item: ItemData) -> bool:
        return item != null and item.water_value > 0.0


## Сколько подходящих предметов в сумках всей партии.
func _pool_count(predicate: Callable) -> int:
        var total := 0
        for ch in Game.party:
                if ch == null or ch.inventory == null:
                        continue
                for stack in ch.inventory.get_all_stacks():
                        var item := DB.get_item_data(String(stack.get("item_id", "")))
                        if predicate.call(item):
                                total += int(stack.get("count", 0))
        return total


## Изъять n предметов из пула (детерминированно: порядок партии + стаков).
## Возвращает {item_id: count}.
func _consume_from_pool(predicate: Callable, n: int) -> Dictionary:
        var consumed: Dictionary = {}
        for ch in Game.party:
                if ch == null or ch.inventory == null:
                        continue
                var stacks := ch.inventory.get_all_stacks()
                for i in range(stacks.size()):
                        if n <= 0:
                                return consumed
                        var stack := stacks[i]
                        var item_id := String(stack.get("item_id", ""))
                        var item := DB.get_item_data(item_id)
                        if not predicate.call(item):
                                continue
                        var have := int(stack.get("count", 0))
                        var take := mini(have, n)
                        if take <= 0:
                                continue
                        # remove_item уменьшает стек; при 0 — убирает.
                        if ch.inventory.remove_item(item_id, take):
                                consumed[item_id] = int(consumed.get(item_id, 0)) + take
                                n -= take
                                Events.inventory_changed.emit()
        return consumed


## Гейты отдыха. Возвращает {ok: bool, reason: String} (reason — ключ Loc.t).
func can_rest() -> Dictionary:
        var scene: LocationScene = LocationManager.current_scene
        if scene != null and is_instance_valid(scene) and scene.location_data != null \
                        and scene.location_data.time_locked:
                return {"ok": false, "reason": "Cannot rest in this place."}
        var alive := _alive_characters()
        if alive.is_empty():
                return {"ok": false, "reason": "No one can rest."}
        var food := _pool_count(_is_food)
        if food < alive.size():
                return {"ok": false,
                                "reason": "Not enough food — need %d, have %d. Visit a trader." % [
                                        alive.size(), food]}
        var water := _pool_count(_is_water)
        if water < alive.size():
                return {"ok": false,
                                "reason": "Not enough water — need %d, have %d. Visit a trader." % [
                                        alive.size(), water]}
        return {"ok": true, "reason": ""}


## Сам отдых. Возвращает {ok, hours, consumed, location} или {ok:false, reason}.
func rest() -> Dictionary:
        var check := can_rest()
        if not bool(check["ok"]):
                return {"ok": false, "reason": String(check["reason"])}
        var alive := _alive_characters()
        var hp_before := alive[0].hp
        # Минуты до ближайшего 06:00 (ровно в 06:00 — сутки).
        var until_morning := (Game.START_HOUR_MINUTES - Game.time_minutes + Game.MINUTES_PER_DAY) \
                        % Game.MINUTES_PER_DAY
        if until_morning == 0:
                until_morning = Game.MINUTES_PER_DAY
        # Расход припасов: 1 еда + 1 вода на живого героя.
        var consumed: Dictionary = {}
        for ch in alive:
                var food_taken := _consume_from_pool(_is_food, 1)
                var water_taken := _consume_from_pool(_is_water, 1)
                for item_id in food_taken:
                        consumed[item_id] = int(consumed.get(item_id, 0)) + int(food_taken[item_id])
                for item_id in water_taken:
                        consumed[item_id] = int(consumed.get(item_id, 0)) + int(water_taken[item_id])
                # Насыщение: ночь −25 food / −30 water, съеденное возвращает часть.
                var food_item := DB.get_item_data(_first_key_of(food_taken))
                var water_item := DB.get_item_data(_first_key_of(water_taken))
                ch.food = clampf(ch.food - FOOD_DRAIN
                                + (food_item.food_value if food_item != null else 0.0), 0.0, 100.0)
                ch.water = clampf(ch.water - WATER_DRAIN
                                + (water_item.water_value if water_item != null else 0.0), 0.0, 100.0)
        # Полное восстановление живых.
        for ch in alive:
                ch.hp = ch.max_hp
                ch.mp = ch.max_mp
        Game.advance_time(until_morning, false)  # P13: лагерь сам списал расход — пассивный дренаж не дублируем
        Events.inventory_changed.emit()
        var loc_name := _location_display_name()
        QuestManager.journal_add(Loc.t("Rested at %s until Day %d, 06:00.") % [loc_name, Game.day], "event")
        BlackBox.log("camp.rest", {
                "hours": snappedf(float(until_morning) / 60.0, 0.1),
                "hp_before": hp_before,
                "hp_after": alive[0].hp,
                "day": Game.day,
        })
        _result = {"ok": true, "hours": until_morning, "consumed": consumed, "location": loc_name}
        _refresh()
        return _result


func _first_key_of(dict: Dictionary) -> String:
        for key in dict.keys():
                return String(key)
        return ""


func _location_display_name() -> String:
        var scene: LocationScene = LocationManager.current_scene
        if scene != null and is_instance_valid(scene) and scene.location_data != null:
                return scene.location_data.loc_name()
        return Loc.t(Game.current_location.capitalize())


func rest_result() -> Dictionary:
        return _result


# ---------- UI ----------

func _build_ui() -> void:
        var dim := ColorRect.new()
        dim.color = Color(0.0, 0.0, 0.0, 0.55)
        dim.set_anchors_preset(Control.PRESET_FULL_RECT)
        dim.mouse_filter = Control.MOUSE_FILTER_STOP
        add_child(dim)

        var center := CenterContainer.new()
        center.set_anchors_preset(Control.PRESET_FULL_RECT)
        center.mouse_filter = Control.MOUSE_FILTER_IGNORE
        add_child(center)

        var panel := PanelContainer.new()
        panel.custom_minimum_size = Vector2(560.0, 0.0)
        panel.add_theme_stylebox_override("panel", _panel_style())
        center.add_child(panel)

        var margin := MarginContainer.new()
        margin.add_theme_constant_override("margin_left", 16)
        margin.add_theme_constant_override("margin_right", 16)
        margin.add_theme_constant_override("margin_top", 10)
        margin.add_theme_constant_override("margin_bottom", 10)
        panel.add_child(margin)

        var column := VBoxContainer.new()
        column.add_theme_constant_override("separation", 8)
        margin.add_child(column)

        var title := Assets.make_label(Loc.t("Camp"), 24)
        title.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
        column.add_child(title)

        _info_label = Assets.make_label("", 14)
        column.add_child(_info_label)

        _warning_label = Assets.make_label("", 13)
        _warning_label.add_theme_color_override("font_color", Color(0.9, 0.5, 0.4))
        column.add_child(_warning_label)

        var buttons := HBoxContainer.new()
        buttons.alignment = BoxContainer.ALIGNMENT_END
        buttons.add_theme_constant_override("separation", 10)
        column.add_child(buttons)

        _rest_btn = Button.new()
        _rest_btn.text = Loc.t("Rest")
        _rest_btn.custom_minimum_size = Vector2(140.0, 38.0)
        _rest_btn.pressed.connect(_on_rest_pressed)
        buttons.add_child(_rest_btn)

        var cancel_btn := Button.new()
        cancel_btn.text = Loc.t("Cancel (Esc)")
        cancel_btn.custom_minimum_size = Vector2(140.0, 38.0)
        cancel_btn.pressed.connect(close)
        buttons.add_child(cancel_btn)


func _panel_style() -> StyleBoxFlat:
        var style := StyleBoxFlat.new()
        style.bg_color = Color(0.05, 0.08, 0.09, 0.96)
        style.border_color = Color(0.62, 0.55, 0.35)
        style.set_border_width_all(2)
        style.set_corner_radius_all(6)
        style.content_margin_left = 8.0
        style.content_margin_right = 8.0
        style.content_margin_top = 6.0
        style.content_margin_bottom = 6.0
        return style


## Текст прогноза: время, сон, HP/MP до/после, расход припасов.
func _refresh() -> void:
        var hour := Game.get_hour()
        var time_text: String = QuestManager.game_timestamp()
        var sleep_text := Loc.t("You sleep until morning (06:00).")
        if hour >= 6 and hour < 18:
                sleep_text = Loc.t("It's not night yet. Sleep anyway until the next morning (06:00)?")
        var alive := _alive_characters()
        var hp_text := ""
        if not alive.is_empty():
                var ch := alive[0]
                hp_text = Loc.t("HP: %d/%d -> %d/%d, MP: %d/%d -> %d/%d (per alive hero).") % [
                        ch.hp, ch.max_hp, ch.max_hp, ch.max_hp,
                        ch.mp, ch.max_mp, ch.max_mp, ch.max_mp]
        var food := _pool_count(_is_food)
        var water := _pool_count(_is_water)
        var consume_text := Loc.t("Will consume: %d food, %d water (%d alive heroes).") % [
                alive.size(), alive.size(), alive.size()]
        if alive.is_empty():
                consume_text = Loc.t("No one can rest.")
        _info_label.text = "%s\n%s\n%s\n%s" % [
                time_text, sleep_text, "\n".join([hp_text, consume_text]) if not hp_text.is_empty()
                                else consume_text, Loc.t("Supplies: %d food, %d water.") % [food, water]]
        var check := can_rest()
        _warning_label.text = Loc.t(String(check.get("reason", "")))
        _rest_btn.disabled = not bool(check.get("ok", false))


func _on_rest_pressed() -> void:
        var result := rest()
        if bool(result.get("ok", false)):
                close()
