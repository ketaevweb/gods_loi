# BattleUI — интерфейс боя (P6; промпт 4.2). CanvasLayer layer=50 (выше всех
# мировых окон). Компоновка:
#   верх   — полоса очереди ходов + «Round N — Turn: <name>»;
#   право  — лог последних 8 событий;
#   низ    — 5 кнопок действий: Attack / Skill / Item / Defend / Flee;
#   попапы — выбор цели (живые враги), список заклинаний (с mana-cost),
#            список расходников; Esc закрывает попап/меню (тогл).
#   конец  — полноэкранный экран Victory (XP/gold/loot + Continue) или Defeat
#            (Retry → autosave / New Game), промпт 6.4.
# НЕ регистрируется в ModalStack: бой — состояние, не модальное окно.
class_name BattleUI
extends CanvasLayer

signal action_selected(action: Dictionary)
signal end_screen_closed(choice: String)  # "load_autosave" | "new_game"

const LAYER: int = 50
const LOG_LINES: int = 8
const PANEL_STYLE := "panel_bg"

var _root: Control
var _turn_label: Label
var _queue_label: Label
var _log_label: RichTextLabel
var _menu_panel: PanelContainer
var _menu_title: Label
var _attack_btn: Button
var _skill_btn: Button
var _item_btn: Button
var _defend_btn: Button
var _flee_btn: Button
var _formation_btn: Button            # P9: формация в бою (ALT+F)
var _formation_panel: PanelContainer  # P9: панель рядов
var _formation_box: VBoxContainer
var _popup_panel: PanelContainer
var _popup_title: Label
var _popup_box: VBoxContainer
var _end_root: Control
var _end_title: Label
var _end_body: Label
var _current_actor: BattleCombatant = null
var _menu_visible: bool = false
var _log_lines: Array[String] = []
var _auto_battle: bool = false          # P11 (BLOCK 5): авто-бой (Easy/Normal)
var _auto_btn: Button = null            # P11: кнопка «Авто»
var _pending_ability: String = ""       # P11: ability, ждущая выбора цели


func _ready() -> void:
        layer = LAYER
        _root = Control.new()
        _root.set_anchors_preset(Control.PRESET_FULL_RECT)
        _root.mouse_filter = Control.MOUSE_FILTER_IGNORE
        add_child(_root)
        _build_top_bar()
        _build_log()
        _build_action_menu()
        _build_popup()
        _build_formation_panel()
        _build_end_screen()
        hide_action_menu()


# ---------- Верхняя полоса ----------

func _build_top_bar() -> void:
        # Позиции ПРЯМЫЕ в пикселях (1280×720 canvas): set_anchors_preset
        # сдвигал offset относительно якоря и уносил панели за экран (фикс по
        # скриншоту P6 — «Round 1» у правого края).
        var panel := PanelContainer.new()
        panel.position = Vector2(340.0, 8.0)
        panel.custom_minimum_size = Vector2(600.0, 0.0)
        var box := VBoxContainer.new()
        panel.add_child(box)
        _turn_label = Label.new()
        _turn_label.text = Loc.t("Round 1")
        _turn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        box.add_child(_turn_label)
        _queue_label = Label.new()
        _queue_label.text = ""
        _queue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        _queue_label.add_theme_font_size_override("font_size", 13)
        box.add_child(_queue_label)
        _root.add_child(panel)


# ---------- Лог (правый верх, под компасом боя) ----------

func _build_log() -> void:
        var panel := PanelContainer.new()
        panel.position = Vector2(880.0, 70.0)
        panel.custom_minimum_size = Vector2(390.0, 190.0)
        _log_label = RichTextLabel.new()
        _log_label.bbcode_enabled = true
        _log_label.text = ""
        _log_label.add_theme_font_size_override("normal_font_size", 12)
        _log_label.scroll_active = true
        panel.add_child(_log_label)
        _root.add_child(panel)


# ---------- Меню действий (низ) ----------

func _build_action_menu() -> void:
        _menu_panel = PanelContainer.new()
        _menu_panel.position = Vector2(340.0, 630.0)
        _menu_panel.custom_minimum_size = Vector2(600.0, 78.0)
        var box := VBoxContainer.new()
        _menu_panel.add_child(box)
        _menu_title = Label.new()
        _menu_title.text = Loc.t("Battle actions")
        _menu_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        _menu_title.add_theme_font_size_override("font_size", 12)
        box.add_child(_menu_title)
        var row := HBoxContainer.new()
        row.alignment = BoxContainer.ALIGNMENT_CENTER
        row.add_theme_constant_override("separation", 10)
        box.add_child(row)
        _attack_btn = _make_action_button(row, Loc.t("Attack"))
        _skill_btn = _make_action_button(row, Loc.t("Skill"))
        _item_btn = _make_action_button(row, Loc.t("Item"))
        _defend_btn = _make_action_button(row, Loc.t("Defend"))
        _flee_btn = _make_action_button(row, Loc.t("Flee"))
        _formation_btn = _make_action_button(row, Loc.t("Formation"))
        _attack_btn.pressed.connect(_on_attack_pressed)
        _skill_btn.pressed.connect(_on_skill_pressed)
        _item_btn.pressed.connect(_on_item_pressed)
        _defend_btn.pressed.connect(_on_defend_pressed)
        _flee_btn.pressed.connect(_on_flee_pressed)
        _formation_btn.pressed.connect(_on_formation_pressed)
        # P11 (BLOCK 5): авто-бой — доступен только на Easy/Normal.
        _auto_btn = _make_action_button(row, Loc.t("Auto"))
        _auto_btn.custom_minimum_size = Vector2(72.0, 40.0)
        _auto_btn.pressed.connect(_on_auto_pressed)
        _root.add_child(_menu_panel)


func _on_auto_pressed() -> void:
        # P11: difficulty боя зеркалит Settings.difficulty (start_battle).
        var difficulty := clampi(int(Settings.get_value("difficulty")), 0, 2)
        if difficulty >= 2:
                push_warning("Auto-battle недоступен на сложности Hard")
                _auto_btn.disabled = true
                return
        _auto_battle = not _auto_battle
        BlackBox.log("battle.auto_toggle", {"on": _auto_battle})
        _auto_btn.modulate = Color(0.5, 1.0, 0.5) if _auto_battle else Color(1, 1, 1)
        # Если сейчас ход игрока — сразу исполнить авто-действие.
        if _auto_battle and _current_actor != null and _current_actor.is_player_side:
                _run_auto_action.call_deferred()


## P11: решение авто-боя (детерминированно, без ИИ-рандома): heal при <30%,
## готовая ability, иначе Attack по слабейшему; Defend при <20% без heal.
func _auto_choice(actor: BattleCombatant) -> Dictionary:
        var scene := _find_battle_scene()
        if scene == null or scene.manager == null:
                return {"type": "defend"}
        if actor.hp_ratio() < 0.3:
                for item_id in _usable_items(actor):
                        var item := DB.get_item_data(item_id)
                        if item != null and item.heal_hp > 0:
                                return {"type": "item", "item_id": item_id}
                for spell_id in _actor_spells(actor):
                        var spell := DB.get_spell(spell_id)
                        if not spell.is_empty() and String(spell.get("effect_type", "")) == "heal" \
                                        and actor.current_mp >= int(spell.get("mana_cost", 0)):
                                return {"type": "skill", "spell_id": spell_id, "target_idx": -1}
        for ability_id in actor.abilities:
                if actor.can_use_ability(ability_id):
                        var ab: Dictionary = DB.get_table("abilities").get(ability_id, {})
                        if String(ab.get("target_type", "")) != "self" or true:
                                if not String(ab.get("scaling", "none")) == "none" \
                                                or String(ab.get("effect", {}).get("type", "")) == "heal_pct":
                                        return {"type": "ability", "ability_id": ability_id, "target_idx": 0}
        var foes := _living_enemies()
        if actor.hp_ratio() < 0.2:
                return {"type": "defend"}
        var best_idx := -1
        var best_hp := 2147483647
        for i in range(foes.size()):
                if foes[i].current_hp < best_hp:
                        best_hp = foes[i].current_hp
                        best_idx = i
        return {"type": "attack", "target_idx": best_idx}


func _run_auto_action() -> void:
        if _auto_battle and _current_actor != null and _current_actor.is_player_side \
                        and _current_actor.is_alive():
                var action := _auto_choice(_current_actor)
                _find_battle_scene().manager.execute_player_action(action)


## Ручное действие игрока выключает авто (решение P11: игрок снова главный).
func _disable_auto() -> void:
        if _auto_battle:
                _auto_battle = false
                if _auto_btn != null:
                        _auto_btn.modulate = Color(1, 1, 1)


func _make_action_button(row: HBoxContainer, text: String) -> Button:
        var btn := Button.new()
        btn.text = text
        btn.custom_minimum_size = Vector2(106.0, 40.0)
        row.add_child(btn)
        return btn


# ---------- Попапы (цель / заклинания / предметы) ----------

func _build_popup() -> void:
        _popup_panel = PanelContainer.new()
        _popup_panel.position = Vector2(440.0, 200.0)
        _popup_panel.custom_minimum_size = Vector2(400.0, 0.0)
        var box := VBoxContainer.new()
        _popup_panel.add_child(box)
        _popup_title = Label.new()
        _popup_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        box.add_child(_popup_title)
        _popup_box = VBoxContainer.new()
        box.add_child(_popup_box)
        var cancel := Button.new()
        cancel.text = Loc.t("Cancel (Esc)")
        cancel.pressed.connect(_close_popup)
        box.add_child(cancel)
        _popup_panel.visible = false
        _root.add_child(_popup_panel)


func _close_popup() -> void:
        _popup_panel.visible = false


# ---------- Формация (P9, блок 3) ----------

func _build_formation_panel() -> void:
        _formation_panel = PanelContainer.new()
        _formation_panel.position = Vector2(440.0, 200.0)
        _formation_panel.custom_minimum_size = Vector2(400.0, 0.0)
        var box := VBoxContainer.new()
        _formation_panel.add_child(box)
        var title := Label.new()
        title.text = Loc.t("Formation (ALT+F)")
        title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        box.add_child(title)
        var hint := Label.new()
        hint.text = Loc.t("Front row: melee take hits. Back row: -50% melee damage (bows/staffs full).")
        hint.add_theme_font_size_override("font_size", 12)
        hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        box.add_child(hint)
        _formation_box = VBoxContainer.new()
        box.add_child(_formation_box)
        var close_btn := Button.new()
        close_btn.text = Loc.t("Close (ALT+F/Esc)")
        close_btn.pressed.connect(_close_formation_panel)
        box.add_child(close_btn)
        _formation_panel.visible = false
        _root.add_child(_formation_panel)


## Открыть/обновить панель формации: живые герои, текущий ряд, кнопка хода.
func _on_formation_pressed() -> void:
        if _end_root.visible:
                return
        _popup_panel.visible = false
        for child in _formation_box.get_children():
                child.queue_free()
        var party := _living_party()
        for c in party:
                var row_line := HBoxContainer.new()
                var label := Label.new()
                label.text = "%s — %s" % [c.display_name, Loc.t("front") if c.row == 0 else Loc.t("back")]
                label.custom_minimum_size = Vector2(220.0, 0.0)
                row_line.add_child(label)
                var move_btn := Button.new()
                move_btn.text = Loc.t("Move to Back") if c.row == 0 else Loc.t("Move to Front")
                move_btn.pressed.connect(_on_formation_move.bind(c))
                row_line.add_child(move_btn)
                _formation_box.add_child(row_line)
        _formation_panel.visible = true


func _on_formation_move(combatant: BattleCombatant) -> void:
        var new_row := 1 if combatant.row == 0 else 0
        combatant.row = new_row
        if combatant.character != null:
                # Персистентность: будущие бои стартуют с этого ряда.
                Game.set_formation_row(combatant.character.data.id, new_row)
                BlackBox.log("formation.battle", {
                        "char_id": combatant.character.data.id, "new_row": new_row,
                })
        _on_formation_pressed()  # перерисовать строки рядов


func _close_formation_panel() -> void:
        _formation_panel.visible = false


func formation_panel_visible() -> bool:
        return _formation_panel != null and _formation_panel.visible


func _living_party() -> Array[BattleCombatant]:
        var scene := _find_battle_scene()
        if scene == null or scene.manager == null:
                return []
        var out: Array[BattleCombatant] = []
        for c in scene.manager.player_party:
                if c.is_alive():
                        out.append(c)
        return out


# ---------- Экран конца боя ----------

func _build_end_screen() -> void:
        _end_root = Control.new()
        _end_root.set_anchors_preset(Control.PRESET_FULL_RECT)
        var dim := ColorRect.new()
        dim.set_anchors_preset(Control.PRESET_FULL_RECT)
        dim.color = Color(0.0, 0.0, 0.0, 0.72)
        _end_root.add_child(dim)
        var panel := PanelContainer.new()
        panel.position = Vector2(390.0, 200.0)
        panel.custom_minimum_size = Vector2(500.0, 0.0)
        var box := VBoxContainer.new()
        box.add_theme_constant_override("separation", 12)
        panel.add_child(box)
        _end_title = Label.new()
        _end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        _end_title.add_theme_font_size_override("font_size", 30)
        box.add_child(_end_title)
        _end_body = Label.new()
        _end_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        _end_body.add_theme_font_size_override("font_size", 14)
        box.add_child(_end_body)
        var row := HBoxContainer.new()
        row.alignment = BoxContainer.ALIGNMENT_CENTER
        row.add_theme_constant_override("separation", 14)
        box.add_child(row)
        var continue_btn := Button.new()
        continue_btn.text = Loc.t("Continue")
        continue_btn.custom_minimum_size = Vector2(140.0, 42.0)
        continue_btn.pressed.connect(func() -> void: end_screen_closed.emit("load_autosave"))
        row.add_child(continue_btn)
        var new_game_btn := Button.new()
        new_game_btn.text = Loc.t("New Game")
        new_game_btn.custom_minimum_size = Vector2(140.0, 42.0)
        new_game_btn.pressed.connect(func() -> void: end_screen_closed.emit("new_game"))
        row.add_child(new_game_btn)
        _end_root.add_child(panel)
        _end_root.visible = false
        _root.add_child(_end_root)


# ---------- API ----------

## Показ меню действий активного героя; кнопки Skill/Item дизейблятся,
## если заклинаний/расходников нет.
func show_action_menu(actor: BattleCombatant) -> void:
        _current_actor = actor
        _menu_visible = true
        _popup_panel.visible = false
        _menu_panel.visible = true
        var spells := _actor_spells(actor)
        _skill_btn.disabled = spells.is_empty()
        _item_btn.disabled = _usable_items(actor).is_empty()
        _update_menu_title(actor)


func hide_action_menu() -> void:
        _menu_visible = false
        _menu_panel.visible = false
        _popup_panel.visible = false


## Esc в бою: попап открыт → закрыть попап; меню скрыто → показать; иначе скрыть.
func toggle_action_menu() -> void:
        if _popup_panel.visible:
                _close_popup()
                return
        if _menu_visible:
                hide_action_menu()
        else:
                if _current_actor != null:
                        show_action_menu(_current_actor)


func update_turn_display(round_number: int, queue: TurnQueue, current: BattleCombatant) -> void:
        # P11 (BLOCK 5): авто-бой — на ходу игрока исполняем решение автоматически.
        if _auto_battle and current != null and current.is_player_side and current.is_alive():
            _run_auto_action.call_deferred()
        _turn_label.text = Loc.t("Round %d — Turn: %s") % [round_number,
                        "—" if current == null else current.display_name]
        var names: Array[String] = []
        if queue != null:
                for c in queue.remaining():
                        var mark := Loc.t(" (stunned)") if c.is_stunned() else ""
                        names.append(c.display_name + mark)
        # P11 (BLOCK 6): превью — «Далее:» + следующие 3-5 участников.
        var preview := " | ".join(names.slice(0, 4)) if not names.is_empty() else "—"
        _queue_label.text = Loc.t("Next: %s") % preview if not names.is_empty() else "—"


func append_result_log(result: Dictionary) -> void:
        var line := _format_result(result)
        # P11 (BLOCK 6): цветной лог — BBCode по типу события. Пользовательские
        # строки (имена из данных) экранируются от [..]-инъекций.
        var color := "system"
        match String(result.get("type", "")):
                "attack":
                        color = "damage" if not bool(result.get("miss", false)) else "miss"
                "skill":
                        color = "damage" if result.has("damage") else "status"
                "item", "ability":
                        color = "ability" if result.get("type") == "ability" else "heal"
                        if String(result.get("type")) == "item":
                                color = "heal"
                "defend":
                        color = "status"
                "flee":
                        color = "miss"
        var palette := {"damage": "#e74c3c", "heal": "#2ecc71", "miss": "#95a5a6",
                        "status": "#f39c12", "system": "#ecf0f1", "ability": "#9b59b6"}
        var safe_line := _escape_bbcode(line)
        _log_lines.append("[color=%s]%s[/color]" % [palette.get(color, "system"), safe_line])
        while _log_lines.size() > LOG_LINES:
                _log_lines.pop_front()
        _log_label.text = "\n".join(_log_lines)


## P11: экранирование BBCode в пользовательских строках.
func _escape_bbcode(text: String) -> String:
        return text.replace("[", "[lb]")


func show_end_screen(result: String, rewards: Dictionary) -> void:
        hide_action_menu()
        _end_root.visible = true
        var defeat := result == "defeat"
        var flee := result == "flee"
        _end_title.text = Loc.t("Defeat...") if defeat else (Loc.t("Escaped!") if flee else Loc.t("Victory!"))
        _end_title.add_theme_color_override("font_color",
                        Color(0.9, 0.4, 0.35) if defeat else Color(0.95, 0.85, 0.4))
        var body_lines: Array[String] = []
        if defeat:
                body_lines.append(Loc.t("Your party has fallen."))
                body_lines.append(Loc.t("Continue — load the last autosave; New Game — start over."))
        elif flee:
                body_lines.append(Loc.t("You escaped from the battle."))
                body_lines.append(Loc.t("The enemy remains at its place."))
        else:
                var xp_lines: Array[String] = []
                var xp_map: Dictionary = rewards.get("xp", {})
                for char_id in xp_map:
                        xp_lines.append("%s +%d XP" % [char_id, int(xp_map[char_id])])
                body_lines.append(Loc.t("Hero XP: ") + (", ".join(xp_lines) if not xp_lines.is_empty() else "0"))
                var job_map: Dictionary = rewards.get("job_xp", {})
                var job_lines: Array[String] = []
                for char_id in job_map:
                        var entry: Dictionary = job_map[char_id]
                        job_lines.append("%s (F%d/M%d)" % [char_id,
                                        int(entry.get("fighter", 0)), int(entry.get("mage", 0))])
                if not job_lines.is_empty():
                        body_lines.append(Loc.t("Job XP (Fighter/Mage): ") + ", ".join(job_lines))
                body_lines.append(Loc.t("Gold: +%d") % int(rewards.get("gold", 0)))
                var loot: Array = rewards.get("loot", [])
                if loot.is_empty():
                        body_lines.append(Loc.t("Loot: —"))
                else:
                        var loot_lines: Array[String] = []
                        for entry in loot:
                                loot_lines.append("%s x%d" % [String(entry.get("item_id", "?")),
                                                int(entry.get("count", 0))])
                        body_lines.append(Loc.t("Loot: ") + ", ".join(loot_lines))
                var lost: Array = rewards.get("lost_loot", [])
                for entry in lost:
                        body_lines.append("Inventory full — lost %s x%d" % [
                                        String(entry.get("item_id", "?")), int(entry.get("count", 0))])
                for level_up in rewards.get("level_ups", []):
                        body_lines.append(Loc.t("LEVEL UP: %s -> %d") % [
                                        String(level_up.get("char_id", "?")),
                                        int(level_up.get("new_level", 0))])
        _end_body.text = "\n".join(body_lines)


# ---------- Обработчики кнопок ----------

func _on_attack_pressed() -> void:
        _disable_auto()
        _open_target_popup()


func _on_skill_pressed() -> void:
        _disable_auto()
        var spells := _actor_spells(_current_actor)
        if spells.is_empty():
                return
        _open_popup(Loc.t("Choose spell"))
        for spell_id in spells:
                var spell: Dictionary = DB.get_spell(spell_id)
                if spell.is_empty():
                        continue
                var mana_cost := int(spell.get("mana_cost", 0))
                var can_cast := _current_actor != null and _current_actor.current_mp >= mana_cost
                var btn := Button.new()
                var target_note := String(spell.get("target", "single"))
                btn.text = "%s (%s, %d MP, power %d%s)" % [
                                String(spell.get("display_name", spell_id)),
                                String(spell.get("school", "?")), mana_cost,
                                int(spell.get("power", 0)),
                                "" if target_note == "single" else ", %s" % target_note]
                btn.disabled = not can_cast
                btn.pressed.connect(_on_spell_chosen.bind(spell_id))
                _popup_box.add_child(btn)
        # P11 (BLOCK 1): секция «Способности» — доступные по рангам профессий,
        # кулдаун в подписи («через N ходов»), disabled если не готово.
        if _current_actor != null and not _current_actor.abilities.is_empty():
            var abilities_header := Label.new()
            abilities_header.text = Loc.t("Abilities")
            abilities_header.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
            _popup_box.add_child(abilities_header)
            for ability_id in _current_actor.abilities:
                var ab: Dictionary = DB.get_table("abilities").get(ability_id, {})
                if ab.is_empty():
                    continue
                var ready := _current_actor.can_use_ability(ability_id)
                var cd := int(_current_actor.ability_cooldowns.get(ability_id, 0))
                var cooldown_text := Loc.t("ready") if ready else Loc.t("in %d turns") % cd
                var ability_btn := Button.new()
                var effect_note := ""
                if String(ab.get("target_type", "")) == "single_enemy":
                    effect_note = "  [" + Loc.t("choose target") + "]"
                ability_btn.text = "%s (%s)" % [Loc.d("abilities", ability_id, "display_name", ability_id),
                                cooldown_text]
                ability_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
                ability_btn.disabled = not ready
                ability_btn.tooltip_text = Loc.d("abilities", ability_id, "description", "")
                ability_btn.pressed.connect(_on_ability_pressed.bind(ability_id))
                _popup_box.add_child(ability_btn)


func _on_item_pressed() -> void:
        _disable_auto()
        var items := _usable_items(_current_actor)
        if items.is_empty():
                return
        _open_popup(Loc.t("Choose item (applied to self)"))
        for item_id in items:
                var item := DB.get_item_data(item_id)
                if item == null:
                        continue
                var btn := Button.new()
                var effects: Array[String] = []
                if item.heal_hp > 0:
                        effects.append("HP +%d" % item.heal_hp)
                if item.heal_mp > 0:
                        effects.append("MP +%d" % item.heal_mp)
                btn.text = "%s x%d (%s)" % [item.display_name,
                                _current_actor.character.inventory.count_item(item_id),
                                ", ".join(effects) if not effects.is_empty() else "use"]
                btn.pressed.connect(_on_item_chosen.bind(item_id))
                _popup_box.add_child(btn)


func _on_defend_pressed() -> void:
        _disable_auto()
        hide_action_menu()
        action_selected.emit({"type": "defend"})


func _on_flee_pressed() -> void:
        _disable_auto()
        hide_action_menu()
        action_selected.emit({"type": "flee"})


## P11: применение способности; single_enemy — через попап цели.
func _on_ability_pressed(ability_id: String) -> void:
    _disable_auto()
    var ab: Dictionary = DB.get_table("abilities").get(ability_id, {})
    if ab.is_empty():
        return
    hide_action_menu()
    _pending_ability = ability_id
    if String(ab.get("target_type", "")) == "single_enemy":
        _open_target_popup_for_ability(ability_id)
    else:
        action_selected.emit({"type": "ability", "ability_id": ability_id, "target_idx": -1})


## Попап цели для способности (аналог _open_target_popup, но bind ability_id).
func _open_target_popup_for_ability(ability_id: String) -> void:
    var enemies_living := _living_enemies()
    if enemies_living.is_empty():
        action_selected.emit({"type": "ability", "ability_id": ability_id, "target_idx": 0})
        return
    _open_popup(Loc.t("Choose target"))
    for e in enemies_living:
        var btn := Button.new()
        btn.text = "%s (%d/%d)%s" % [e.display_name, e.current_hp, e.max_hp_of(),
                        Loc.t("  row: back") if e.row == 1 else ""]
        btn.pressed.connect(_on_ability_target_chosen.bind(e.enemy_index, ability_id))
        _popup_box.add_child(btn)


func _on_ability_target_chosen(enemy_index: int, ability_id: String) -> void:
    _pending_ability = ""
    hide_action_menu()
    action_selected.emit({"type": "ability", "ability_id": ability_id, "target_idx": enemy_index})


func _on_spell_chosen(spell_id: String) -> void:
        var spell: Dictionary = DB.get_spell(spell_id)
        if spell.is_empty():
                return
        # P7: self/all_allies/all_enemies/fallen_ally идут БЕЗ попапа цели —
        # manager сам перебирает живые стороны (single — попап как в P6).
        var target_note := String(spell.get("target", "single"))
        if target_note != "single":
                hide_action_menu()
                action_selected.emit({"type": "skill", "spell_id": spell_id})
                return
        _open_target_popup(spell_id)


func _on_item_chosen(item_id: String) -> void:
        hide_action_menu()
        action_selected.emit({"type": "item", "item_id": item_id})


# ---------- Выбор цели ----------

func _open_target_popup(spell_id: String = "") -> void:
        var enemies_living: Array[BattleCombatant] = []
        # Список врагов берём у сцены через группу менеджера: BattleUI не держит
        # ссылку на manager — цель выбирается по enemy_index.
        enemies_living = _living_enemies()
        if enemies_living.is_empty():
                return
        _open_popup(Loc.t("Choose target"))
        for e in enemies_living:
                var btn := Button.new()
                btn.text = "%s (%d/%d)%s" % [e.display_name, e.current_hp, e.max_hp_of(),
                                Loc.t("  row: back") if e.row == 1 else ""]
                btn.pressed.connect(_on_target_chosen.bind(e.enemy_index, spell_id))
                _popup_box.add_child(btn)


func _on_target_chosen(enemy_index: int, spell_id: String) -> void:
        hide_action_menu()
        if spell_id.is_empty():
                action_selected.emit({"type": "attack", "target_idx": enemy_index})
        else:
                action_selected.emit({"type": "skill", "spell_id": spell_id, "target_idx": enemy_index})


func _open_popup(title: String) -> void:
        _popup_title.text = title
        for child in _popup_box.get_children():
                child.queue_free()
        _popup_panel.visible = true


# ---------- Esc-иерархия боя ----------

func _unhandled_input(event: InputEvent) -> void:
        if not _root.visible:
                return
        if event.is_action_pressed("pause"):
                # П9: Esc тоглит меню боя; открытая формация закрывается первой.
                if formation_panel_visible():
                        _close_formation_panel()
                else:
                        toggle_action_menu()
                get_viewport().set_input_as_handled()
        elif event.is_action_pressed("formation"):
                # P9: ALT+F — формация В БОЮ (ход не тратится).
                if not _end_root.visible:
                        if formation_panel_visible():
                                _close_formation_panel()
                        else:
                                _on_formation_pressed()
                get_viewport().set_input_as_handled()


# ---------- Данные актора ----------

func _actor_spells(actor: BattleCombatant) -> Array[String]:
        if actor == null or not actor.is_player_side or actor.character == null:
                return []
        # P7: миграция CharacterData.spells -> spells_known (ключ characters.json).
        return actor.character.spells_known


func _usable_items(actor: BattleCombatant) -> Array[String]:
        var out: Array[String] = []
        if actor == null or not actor.is_player_side or actor.character == null:
                return out
        for stack in actor.character.inventory.get_all_stacks():
                var item := DB.get_item_data(String(stack.get("item_id", "")))
                if item != null and item.is_usable():
                        out.append(item.id)
        return out


func _living_enemies() -> Array[BattleCombatant]:
        # BattleScene — родитель CanvasLayer: ищем manager вверх по дереву.
        var scene := _find_battle_scene()
        if scene == null or scene.manager == null:
                return []
        return scene.manager._enemies_living()


func _find_battle_scene() -> BattleScene:
        var parent := get_parent()
        while parent != null:
                if parent is BattleScene:
                        return parent
                parent = parent.get_parent()
        return null


func _update_menu_title(actor: BattleCombatant) -> void:
        if _menu_title != null and actor != null:
                _menu_title.text = "%s — HP %d/%d, MP %d/%d" % [actor.display_name,
                                actor.current_hp, actor.max_hp_of(),
                                actor.current_mp, actor.max_mp_of()]


# ---------- Формат лога ----------

func _format_result(result: Dictionary) -> String:
        var actor := String(result.get("actor", "?"))
        var target := String(result.get("target", ""))
        if result.has("invalid"):
                return "%s: %s" % [actor, String(result.get("invalid", "invalid action"))]
        match String(result.get("type", "")):
                "attack":
                        if bool(result.get("miss", false)):
                                return Loc.t("%s attacks %s — MISS") % [actor, target]
                        var crit := Loc.t(" CRIT!") if bool(result.get("crit", false)) else ""
                        return Loc.t("%s hits %s for %d%s") % [actor, target, int(result.get("damage", 0)), crit]
                "skill":
                        var spell := String(result.get("spell", "?"))
                        if result.has("revived"):
                                return Loc.t("%s casts %s: %s returns to the fight") % [actor,
                                                Loc.d("spells", spell, "display_name", spell),
                                                Loc.d("characters", String(result.get("revived", "?")), "display_name",
                                                                String(result.get("revived", "?")))]
                        if result.has("status"):
                                return Loc.t("%s casts %s: %s affected") % [actor,
                                                Loc.d("spells", spell, "display_name", spell),
                                                Loc.t(String(result.get("target", "self")))]
                        if result.has("heal"):
                                return Loc.t("%s casts %s: heals self +%d") % [actor,
                                                Loc.d("spells", spell, "display_name", spell), int(result.get("heal", 0))]
                        if bool(result.get("miss", false)):
                                return Loc.t("%s casts %s — MISS") % [actor,
                                                Loc.d("spells", spell, "display_name", spell)]
                        if result.has("targets"):
                                return Loc.t("%s casts %s: %s (total %d)") % [actor,
                                                Loc.d("spells", spell, "display_name", spell),
                                                ", ".join(result.get("targets", [])), int(result.get("damage", 0))]
                        return Loc.t("%s casts %s: %s takes %d%s") % [actor,
                                        Loc.d("spells", spell, "display_name", spell), target,
                                        int(result.get("damage", 0)),
                                        Loc.t(" CRIT!") if bool(result.get("crit", false)) else ""]
                "item":
                        return Loc.t("%s uses %s (+%d HP)") % [actor,
                                        Loc.d("items", String(result.get("item", "?")), "display_name",
                                                        String(result.get("item", "?"))),
                                        int(result.get("heal", 0))]
                "ability":
                        var ab_name := Loc.d("abilities", String(result.get("ability_id", "?")),
                                        "display_name", String(result.get("ability_id", "?")))
                        if result.has("invalid"):
                                return "%s: %s" % [actor, Loc.t(String(result.get("invalid")))]
                        if result.has("heal"):
                                return Loc.t("%s uses %s: heals self +%d") % [actor, ab_name,
                                                int(result.get("heal", 0))]
                        if result.has("status"):
                                return Loc.t("%s uses %s: %s affected") % [actor, ab_name,
                                                Loc.t(String(result.get("status", "?")))]
                        if result.has("targets"):
                                return Loc.t("%s uses %s: %s (total %d)") % [actor, ab_name,
                                                ", ".join(result.get("targets", [])),
                                                int(result.get("damage", 0))]
                        return Loc.t("%s uses %s: %s takes %d") % [actor, ab_name, target,
                                        int(result.get("damage", 0))]
                "defend":
                        return Loc.t("%s defends (+50%% defences)") % actor
                "flee":
                        if bool(result.get("flee_success", false)):
                                return Loc.t("%s escapes the battle!") % actor
                        return Loc.t("%s fails to flee!") % actor
                _:
                        return Loc.t("%s acts") % actor
