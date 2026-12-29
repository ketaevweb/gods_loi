# AlchemyWindow — крафт-окно алхимии (P7; мануал стр. 31-33 ALCHEMY).
# Открывается: (а) кнопкой «Alchemy» из StatsWindow, (б) кнопкой «Alchemy»
# из диалога Alchemist Mira (у неё станок — решение P7: крафт доступен только
# у NPC-алхимика; alembic — предмет для P9).
# Список рецептов, доступных по рангу Mage: название результата, ингредиенты с
# подсветкой «есть/нужно», шанс успеха (с бонусом ранга), кнопка Craft
# (disabled, если AlchemyManager.can_craft == false). После Craft — строка
# результата (Success!/Failed) + обновление списков. BlackBox: alchemy.craft.
# ModalStack-модал layer=43; Esc закрывает верхнее окно.
class_name AlchemyWindow
extends CanvasLayer

signal closed

const LAYER: int = 43
const HAVE_COLOR := Color(0.55, 0.85, 0.55)
const MISSING_COLOR := Color(0.9, 0.5, 0.4)

var _title_label: Label
var _recipes_box: VBoxContainer
var _result_label: Label
var _last_result: Dictionary = {}


func _ready() -> void:
        layer = LAYER
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        _build_ui()
        _refresh()
        Events.inventory_changed.connect(_refresh)
        Events.active_character_changed.connect(_refresh)
        Events.game_loaded.connect(_refresh)


func _unhandled_input(event: InputEvent) -> void:
        if not event.is_action_pressed("pause"):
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
        panel.custom_minimum_size = Vector2(720.0, 0.0)
        panel.mouse_filter = Control.MOUSE_FILTER_STOP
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

        _title_label = Assets.make_label("", 22)
        _title_label.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
        column.add_child(_title_label)

        _result_label = Assets.make_label("", 14)
        column.add_child(_result_label)

        var scroll := ScrollContainer.new()
        scroll.custom_minimum_size = Vector2(688.0, 330.0)
        column.add_child(scroll)
        _recipes_box = VBoxContainer.new()
        _recipes_box.add_theme_constant_override("separation", 6)
        _recipes_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        scroll.add_child(_recipes_box)

        var close_row := HBoxContainer.new()
        close_row.alignment = BoxContainer.ALIGNMENT_END
        var close_btn := Button.new()
        close_btn.text = Loc.t("Close (Esc)")
        close_btn.custom_minimum_size = Vector2(150.0, 36.0)
        close_btn.pressed.connect(close)
        close_row.add_child(close_btn)
        column.add_child(close_row)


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


# ---------- Данные ----------

func _refresh() -> void:
        var ch := Game.get_active_character()
        if ch == null:
                _title_label.text = Loc.t("Alchemy — no active hero")
                return
        _title_label.text = Loc.t("Alchemy — %s: lvl %d (Mage %s)") % [
                        ch.data.loc_name(), ch.hero_level, Loc.t(ch.mage_rank())]
        if _last_result.has("recipe"):
                var success := bool(_last_result.get("success", false))
                if not bool(_last_result.get("ok", false)):
                        _result_label.text = Loc.t("Craft failed: %s") % Loc.t(String(_last_result.get("reason", "?")))
                        _result_label.modulate = MISSING_COLOR
                elif success:
                        var produced: Array = _last_result.get("produced", [])
                        var names: Array[String] = []
                        for entry in produced:
                                names.append("%s x%d" % [Loc.d("items", String(entry.get("item_id", "?")),
                                                        "display_name", String(entry.get("item_id", "?"))),
                                                int(entry.get("count", 0))])
                        _result_label.text = Loc.t("Success! Created: %s") % ", ".join(names)
                        _result_label.modulate = HAVE_COLOR
                else:
                        var lost: Array = _last_result.get("consumed", [])
                        var lost_names: Array[String] = []
                        for entry in lost:
                                lost_names.append("%s x%d" % [String(entry.get("item_id", "?")),
                                                int(entry.get("count", 0))])
                        _result_label.text = Loc.t("Failed! Ingredients lost: %s") % ", ".join(lost_names)
                        _result_label.modulate = MISSING_COLOR
        for child in _recipes_box.get_children():
                child.queue_free()
        for recipe in AlchemyManager.known_recipes(ch):
                _recipes_box.add_child(_make_recipe_row(ch, recipe))


## Строка рецепта: результат | ингредиенты (есть/нужно подсветкой) | шанс | Craft.
func _make_recipe_row(ch: Character, recipe: Dictionary) -> Control:
        var recipe_id := String(recipe.get("id", ""))
        var row := HBoxContainer.new()
        row.add_theme_constant_override("separation", 10)
        var result_item := DB.get_item_data(String(recipe.get("result_item_id", "")))
        var result_name := result_item.loc_name() if result_item != null \
                        else String(recipe.get("result_item_id", "?"))
        var name_label := Assets.make_label("%s x%d" % [result_name,
                        int(recipe.get("result_count", 1))], 15)
        name_label.custom_minimum_size = Vector2(190.0, 0.0)
        row.add_child(name_label)

        var ing_box := VBoxContainer.new()
        ing_box.add_theme_constant_override("separation", 0)
        ing_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        for ingredient in recipe.get("ingredients", []):
                var item_id := String(ingredient.get("item_id", ""))
                var need := int(ingredient.get("count", 1))
                var have := ch.inventory.count_item(item_id)
                var item := DB.get_item_data(item_id)
                var label_text := "%s  %d/%d" % [item.loc_name() if item != null else item_id,
                                mini(have, need), need]
                var ing_label := Assets.make_label(label_text, 13)
                ing_label.modulate = HAVE_COLOR if have >= need else MISSING_COLOR
                ing_box.add_child(ing_label)
        row.add_child(ing_box)

        var chance := AlchemyManager.adjusted_success_chance(ch, recipe)
        var chance_label := Assets.make_label("%d%%" % roundi(chance * 100.0), 14)
        chance_label.custom_minimum_size = Vector2(52.0, 0.0)
        chance_label.modulate = Color(0.75, 0.78, 0.85)
        row.add_child(chance_label)

        var craft_btn := Button.new()
        craft_btn.text = Loc.t("Craft")
        craft_btn.custom_minimum_size = Vector2(96.0, 30.0)
        var can := AlchemyManager.can_craft(ch, recipe_id)
        craft_btn.disabled = not can
        if not can:
                craft_btn.tooltip_text = Loc.t("missing ingredients / full inventory / rank too low")
        craft_btn.pressed.connect(_on_craft_pressed.bind(recipe_id))
        row.add_child(craft_btn)
        return row


# ---------- Действия ----------

## Craft через AlchemyManager (тот же путь, что тесты): результат пишется в
## _last_result — строка обратной связи видна до следующего действия.
func _on_craft_pressed(recipe_id: String) -> void:
        var ch := Game.get_active_character()
        if ch == null:
                return
        _last_result = AlchemyManager.craft(ch, recipe_id)
        _refresh()
