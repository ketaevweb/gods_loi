# BattleScene — 3D-сцена боя (P6; промпт 4.1). НЕ через ModalStack: бой —
# состояние мира, не модальное окно (решение промпта; Esc здесь открывает
# меню действий боя, а не EscMenu).
#
# Отношения с миром (решение промпта 4.3, вариант «дешевле»): WorldRoot прячет
# LocationScene (visible=false, process off) и создаёт BattleScene; после
# победы/побега — возвращает мир, после поражения — перезагружает autosave.
#
# Управление ходом: manager излучает action_resolved ПОСЛЕ смены current_actor
# (порядок: действие → конец боя/новый ход → сигнал). Сцена сначала анимирует
# результат, потом активирует ход нового actor (_begin_turn_ui): меню игрока
# или задержка 0.6 c + ход врага (читаемость, решение промпта).
class_name BattleScene
extends Node3D

signal battle_finished(result: String, rewards: Dictionary)

const CAMERA_HOME_POSITION := Vector3(0.0, 7.5, 9.0)
const CAMERA_HOME_ROTATION := Vector3(-0.62, 0.0, 0.0)  # ~-35°: обе стороны и зазор видны
const ENEMY_ACTION_DELAY := 0.6          # сек на «подумал» врага (читаемость)
const ANIMATION_TIME := 0.45             # длительность выпада/возврата модели


## P11 (BLOCK 5): деление длительностей на battle_anim_speed (0.5/1/2/4).


var manager: BattleManager
var camera: Camera3D
var _ui: BattleUI
var _models: Dictionary = {}             # source_id -> Node3D
var _player_models: Array[Node3D] = []
var _enemy_models: Array[Node3D] = []
var _enemy_ids: Array[String] = []
var _cam_animation: bool = true
var _pending_actor: BattleCombatant = null   # actor, чей ход ждёт анимации
var _pending_end: Array = []             # [result, rewards] после завершения боя
var _busy: bool = false                  # идёт анимация действия
var _started: bool = false


## Вызвать ДО add_child (enemy_ids из LocationScene.interact).
func setup(enemy_ids: Array[String]) -> void:
        _enemy_ids = enemy_ids.duplicate()
        _cam_animation = bool(Settings.get_value("battle_cam_anim"))


func _ready() -> void:
        _build_environment()
        _build_camera()
        _build_ui()
        _start_battle()


# ---------- Построение сцены ----------

## P9 (BLOCK 3): ряд героя = оверрайд Game.formation -> CharacterData.default_row.
func _row_for(ch: Character) -> int:
        var override := Game.formation_row_for(ch.data.id)
        return override if override >= 0 else ch.data.default_row


## P11 (BLOCK 5): длительность анимации с учётом battle_anim_speed.
func anim_time(seconds: float) -> float:
        var speed := float(Settings.get_value("battle_anim_speed"))
        return seconds / maxf(0.1, speed)


## P11 (BLOCK 6): туториал ПЕРВОГО боя (world_flags, один раз на профиль).
func _maybe_show_tutorial() -> void:
        if bool(Game.world_flags.get("tutorial_battle_seen", false)):
                return
        Game.world_flags["tutorial_battle_seen"] = true
        var overlay := CanvasLayer.new()
        overlay.layer = 51
        var dim := ColorRect.new()
        dim.color = Color(0.0, 0.0, 0.0, 0.72)
        dim.set_anchors_preset(Control.PRESET_FULL_RECT)
        overlay.add_child(dim)
        var center := CenterContainer.new()
        center.set_anchors_preset(Control.PRESET_FULL_RECT)
        overlay.add_child(center)
        var panel := PanelContainer.new()
        panel.custom_minimum_size = Vector2(560.0, 0.0)
        center.add_child(panel)
        var column := VBoxContainer.new()
        column.add_theme_constant_override("separation", 8)
        panel.add_child(column)
        var title := Assets.make_label(Loc.t("First battle"), 24)
        title.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
        title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        column.add_child(title)
        for line in ["Attack — choose a target and strike",
                        "Skill — spells and abilities (mana/cooldown)",
                        "Defend — +50% defences until your next turn",
                        "Item — use a potion or food"]:
                var lb := Assets.make_label(Loc.t(line), 15)
                column.add_child(lb)
        var ok_btn := Button.new()
        ok_btn.text = Loc.t("Got it")
        ok_btn.custom_minimum_size = Vector2(160.0, 38.0)
        ok_btn.pressed.connect(func() -> void: overlay.queue_free())
        var row := HBoxContainer.new()
        row.alignment = BoxContainer.ALIGNMENT_CENTER
        row.add_child(ok_btn)
        column.add_child(row)
        add_child(overlay)


func _build_environment() -> void:
        # Простая «арена»: серо-голубое небо + солнце (решение промпта — свой
        # environment, не среда локации).
        var env := Environment.new()
        env.background_mode = Environment.BG_SKY
        var sky := Sky.new()
        var sky_material := ProceduralSkyMaterial.new()
        sky_material.sky_top_color = Color(0.45, 0.55, 0.7)
        sky_material.sky_horizon_color = Color(0.7, 0.72, 0.75)
        sky.sky_material = sky_material
        env.sky = sky
        env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
        env.ambient_light_color = Color(0.55, 0.58, 0.65)
        env.ambient_light_energy = 0.9
        env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
        var world_env := WorldEnvironment.new()
        world_env.environment = env
        add_child(world_env)
        var sun := DirectionalLight3D.new()
        sun.rotation_degrees = Vector3(-45.0, -25.0, 0.0)
        sun.light_energy = 1.1
        sun.shadow_enabled = true
        add_child(sun)
        # Две площадки с промежутком (арена боя).
        _add_platform(Vector3(0.0, -0.05, 2.6), Vector3(9.0, 0.1, 4.5), Color(0.35, 0.42, 0.3))
        _add_platform(Vector3(0.0, -0.05, -2.6), Vector3(9.0, 0.1, 4.5), Color(0.4, 0.36, 0.3))


func _add_platform(pos: Vector3, size: Vector3, color: Color) -> void:
        var mesh := Assets.placeholder_mesh(size, color)
        mesh.position = pos
        add_child(mesh)


func _build_camera() -> void:
        camera = Camera3D.new()
        camera.position = CAMERA_HOME_POSITION
        camera.rotation = CAMERA_HOME_ROTATION
        camera.current = true
        add_child(camera)


func _build_ui() -> void:
        _ui = BattleUI.new()
        add_child(_ui)
        _ui.connect("action_selected", _on_player_action_chosen)
        _ui.connect("end_screen_closed", _on_end_screen_closed)


# ---------- Старт боя ----------

func _start_battle() -> void:
        var party: Array[Character] = []
        var rows: Array[int] = []
        for ch in Game.party:
                party.append(ch)
                var override_row := Game.formation_row_for(ch.data.id)
                rows.append(ch.data.default_row if override_row == -1 else override_row)
        manager = BattleManager.new()
        manager.name = "BattleManager"
        add_child(manager)
        manager.connect("round_started", _on_round_started)
        manager.connect("turn_started", _on_turn_started)
        manager.connect("action_resolved", _on_action_resolved)
        manager.connect("battle_ended", _on_battle_ended)
        var difficulty := clampi(int(Settings.get_value("difficulty")), 0, 2)
        manager.start_battle(party, rows, _enemy_ids, difficulty)
        # P11 (BLOCK 6): туториал ПЕРВОГО боя (world_flags, один раз на профиль).
        _maybe_show_tutorial()
        # Модели ПОСЛЕ start_battle: менеджер создаёт врагов из enemies.json.
        _spawn_models()
        BlackBox.log("battle.start", {"enemies": _enemy_ids, "difficulty": difficulty,
                        "party": _party_ids()})
        _started = true
        _begin_turn_ui()


func _party_ids() -> Array[String]:
        var out: Array[String] = []
        for ch in Game.party:
                out.append(ch.data.id)
        return out


## Модели сторон: капсулы партии (цвет портрета) и боксы врагов
## (EnemyData.model_size/model_color). Label3D — имя + HP.
## Слоты рядов РАЗДЕЛЬНЫЕ (фикс по скриншоту P6: 3-й front-боец и 1-й back
## получали один слот): front 4 слота, back 4 слота; позиция по ИНДЕКСУ В РЯДУ.
func _spawn_models() -> void:
        var front_slots := [
                Vector3(-1.3, 0.0, 1.4), Vector3(1.3, 0.0, 1.4),
                Vector3(-2.7, 0.0, 1.4), Vector3(2.7, 0.0, 1.4),
        ]
        var back_slots := [
                Vector3(-0.7, 0.0, 3.5), Vector3(0.7, 0.0, 3.5),
                Vector3(-2.1, 0.0, 3.5), Vector3(2.1, 0.0, 3.5),
        ]
        var front_used := 0
        var back_used := 0
        for ch in Game.party:
                var pos: Vector3 = front_slots[front_used] if _row_for(ch) == 0 \
                                else back_slots[back_used]
                if _row_for(ch) == 0:
                        front_used += 1
                else:
                        back_used += 1
                var holder := _make_model(Vector3(0.55, 1.5, 0.45), ch.data.portrait_color)
                holder.position = pos
                add_child(holder)
                _set_model_label(holder, ch.data.loc_name(), ch.hp, ch.max_hp)
                _models[ch.data.id] = holder
                _player_models.append(holder)
        var idx := 0
        var enemy_slots := [
                Vector3(-1.6, 0.0, -1.7), Vector3(1.6, 0.0, -1.7),
                Vector3(-1.6, 0.0, -3.1), Vector3(1.6, 0.0, -3.1),
        ]
        for e in manager.enemies:
                var size := Vector3(0.7, 0.6, 1.0)
                var color := Color(0.45, 0.25, 0.2)
                if e.enemy_data != null:
                        size = e.enemy_data.model_size
                        color = e.enemy_data.model_color
                var holder := _make_model(size, color)
                holder.position = enemy_slots[mini(idx, enemy_slots.size() - 1)]
                add_child(holder)
                _set_model_label(holder, e.display_name, e.current_hp, e.max_hp_of())
                _models[e.source_id] = holder
                _enemy_models.append(holder)
                idx += 1


func _make_model(size: Vector3, color: Color) -> Node3D:
        var holder := Node3D.new()
        var mesh := Assets.placeholder_mesh(size, color)
        mesh.position = Vector3(0.0, size.y * 0.5, 0.0)
        holder.add_child(mesh)
        var label := Label3D.new()
        label.name = "InfoLabel"
        label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        label.pixel_size = 0.01
        label.font_size = 20
        label.outline_size = 6
        label.modulate = Color(1.0, 0.95, 0.8)
        label.position = Vector3(0.0, size.y + 0.5, 0.0)
        holder.add_child(label)
        return holder


func _set_model_label(holder: Node3D, display_name: String, hp: int, max_hp: int) -> void:
        var label := holder.get_node_or_null("InfoLabel") as Label3D
        if label != null:
                label.text = "%s %d/%d" % [display_name, hp, max_hp]


# ---------- Поток хода ----------

## Активирует ход _pending_actor: меню игрока или задержка + ход врага.
func _begin_turn_ui() -> void:
        var actor := _pending_actor
        _pending_actor = null
        if actor == null or manager.finished:
                return
        if actor.is_player_side:
                _ui.show_action_menu(actor)
        else:
                _ui.hide_action_menu()
                await get_tree().create_timer(anim_time(ENEMY_ACTION_DELAY)).timeout
                if manager.finished or not is_inside_tree():
                        return
                manager.execute_enemy_action()


## turn_started приходит СИНХРОННО внутри execute_* — только запоминаем actor
## и обновляем полосу очереди; реальную активацию делает _begin_turn_ui после
## анимации предыдущего действия.
func _on_turn_started(actor: BattleCombatant) -> void:
        _pending_actor = actor
        if _ui != null:
                _ui.update_turn_display(manager.round_number, manager.turn_queue, actor)


func _on_round_started(round_number: int) -> void:
        if _ui != null and manager != null:
                _ui.update_turn_display(round_number, manager.turn_queue, manager.current_actor)


## Анимация результата → активация следующего хода / экран конца.
## _busy блокирует ввод и немедленный показ end-экрана на время анимации.
func _on_action_resolved(result: Dictionary) -> void:
        _busy = true
        _ui.append_result_log(result)
        await _animate_action(result)
        _busy = false
        _refresh_model_labels()
        if _pending_end.size() > 0:
                _show_end_screen(String(_pending_end[0]), _pending_end[1])
                _pending_end = []
                return
        _begin_turn_ui()


## Выпад атакующего к цели и обратно + всплывающий урон/лечение.
func _animate_action(result: Dictionary) -> void:
        var actor_name := String(result.get("actor", ""))
        var target_name := String(result.get("target", ""))
        var attacker := _model_by_display_name(actor_name)
        var target := _model_by_display_name(target_name)
        if bool(result.get("miss", false)) and target != null:
                _spawn_popup(target, "MISS", Color(0.8, 0.8, 0.8))
        elif result.has("damage") and int(result["damage"]) > 0 and target != null:
                var dmg := int(result["damage"])
                var color := Color(1.0, 0.35, 0.3) if not bool(result.get("healed_side", false)) else Color(0.4, 0.9, 0.4)
                if bool(result.get("crit", false)):
                        color = Color(1.0, 0.85, 0.2)
                _spawn_popup(target, str(dmg) + ("!" if bool(result.get("crit", false)) else ""), color)
        elif result.has("heal") and int(result["heal"]) > 0:
                var healed := target if target != null else attacker
                if healed != null:
                        _spawn_popup(healed, "+%d" % int(result["heal"]), Color(0.4, 0.9, 0.4))
        if attacker != null and target != null and not bool(result.get("miss", false)):
                var home := attacker.position
                var lunge := home.lerp(target.position, 0.45)
                var tween := create_tween()
                tween.tween_property(attacker, "position", lunge, anim_time(ANIMATION_TIME) * 0.5)
                tween.tween_property(attacker, "position", home, anim_time(ANIMATION_TIME) * 0.5)
                await tween.finished
        else:
                await get_tree().create_timer(anim_time(ANIMATION_TIME) * 0.5).timeout


func _model_by_display_name(display_name: String) -> Node3D:
        for c in manager.player_party:
                if c.display_name == display_name and _models.has(c.source_id):
                        return _models[c.source_id]
        for e in manager.enemies:
                if e.display_name == display_name and _models.has(e.source_id):
                        return _models[e.source_id]
        return null


## Всплывающий Label3D над моделью: поднимается и исчезает (решение промпта).
func _spawn_popup(target: Node3D, text: String, color: Color) -> void:
        var popup := Label3D.new()
        popup.text = text
        popup.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        popup.pixel_size = 0.012
        popup.font_size = 42
        popup.outline_size = 10
        popup.modulate = color
        popup.no_depth_test = true
        popup.position = target.position + Vector3(0.0, 2.0, 0.0)
        add_child(popup)
        var tween := create_tween()
        tween.set_parallel(true)
        tween.tween_property(popup, "position:y", popup.position.y + 1.3, 0.7)
        tween.tween_property(popup, "modulate:a", 0.0, 0.7).set_delay(0.25)
        tween.chain().tween_callback(popup.queue_free)


func _refresh_model_labels() -> void:
        for c in manager.player_party:
                if _models.has(c.source_id) and c.character != null:
                        _set_model_label(_models[c.source_id], c.display_name, c.current_hp, c.max_hp_of())
        for e in manager.enemies:
                if _models.has(e.source_id):
                        _set_model_label(_models[e.source_id], e.display_name, e.current_hp, e.max_hp_of())


# ---------- Действие игрока из UI ----------

func _on_player_action_chosen(action: Dictionary) -> void:
        if _busy or manager.finished:
                return
        _ui.hide_action_menu()
        manager.execute_player_action(action)


# ---------- Конец боя ----------

func _on_battle_ended(result: String, rewards: Dictionary) -> void:
        BlackBox.log("battle.end", {"result": result, "enemies": _enemy_ids,
                        "rounds": manager.round_number, "gold": int(rewards.get("gold", 0))})
        # Экран конца — ПОСЛЕ анимации последнего действия (добивающий удар и
        # попап урона должны быть видны; battle_ended приходит ДО
        # action_resolved, поэтому откладываем показ до конца анимации).
        # Конец БЕЗ действия (яд в начале раунда добил последнего) — через кадр
        # action_resolved не будет, _busy == false: показываем сразу.
        _pending_end = [result, rewards]
        await get_tree().process_frame
        if _pending_end.size() > 0 and not _busy:
                _show_end_screen(String(_pending_end[0]), _pending_end[1])
                _pending_end = []


func _show_end_screen(result: String, rewards: Dictionary) -> void:
        Game.end_battle(result)  # Events.battle_ended (шина P1)
        _ui.show_end_screen(result, rewards)


## Кнопки конца боя (BattleUI.end_screen_closed) — наружу в WorldRoot.
func _on_end_screen_closed(choice: String) -> void:
        battle_finished.emit(manager.result, {"defeat_choice": choice})


# ---------- Esc внутри боя ----------

## Esc — тогл меню действий боя (НЕ EscMenu; решение промпта).
func handle_battle_escape() -> void:
        if manager.finished:
                return
        _ui.toggle_action_menu()


func _unhandled_input(event: InputEvent) -> void:
        if event.is_action_pressed("pause"):
                handle_battle_escape()
                get_viewport().set_input_as_handled()
