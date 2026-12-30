# CareerWindow — карьерное дерево профессий (P12 BLOCK 3). ModalStack-модал
# layer=43, открывается из StatsWindow кнопкой «Профессии» (ряд Journal/...).
# Read-only визуализация прогрессии: по колонке на КАЖДУЮ профессию героя из
# job_defs (решение P12: у Ervin — Mage+Fighter, у Kael/Lyra — ещё и Archer;
# профессии, которых у героя нет, не показываются). В каждой колонке 4 ранга
# (Apprentice -> Master), текущий выделен золотом; под каждым рангом —
# способности (abilities.json, job + min_rank), открытые золотом, будущие —
# серым («что откроется впереди» — критика «неясных механик»). Внизу колонки —
# XP-бар до следующего ранга по job_defs.rank_thresholds (полный на Master).
# Локализация: ранги/jobs — Loc.t, способности — Loc.d("abilities", ...).
extends CanvasLayer

signal closed

const LAYER: int = 43
const RANK_KEYS: Array[String] = ["Apprentice", "Adept", "Expert", "Master"]
const JOB_KEYS: Array[String] = ["mage", "fighter", "archer"]
const JOB_LABELS: Dictionary = {"mage": "Mage", "fighter": "Fighter", "archer": "Archer"}

var _hero: Character
var _job_columns: Array[VBoxContainer] = []   # колонки профессий (для тестов/обновления)


func _ready() -> void:
        layer = LAYER
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        _hero = Game.get_active_character()
        _build_ui()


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
        panel.custom_minimum_size = Vector2(780.0, 0.0)
        panel.add_theme_stylebox_override("panel", _panel_style())
        center.add_child(panel)

        var margin := MarginContainer.new()
        margin.add_theme_constant_override("margin_left", 16)
        margin.add_theme_constant_override("margin_right", 16)
        margin.add_theme_constant_override("margin_top", 10)
        margin.add_theme_constant_override("margin_bottom", 10)
        panel.add_child(margin)

        var column := VBoxContainer.new()
        column.add_theme_constant_override("separation", 10)
        margin.add_child(column)

        var hero_name := "" if _hero == null else _hero.data.loc_name()
        var title := Assets.make_label("%s — %s" % [Loc.t("Jobs"), hero_name], 20)
        title.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
        column.add_child(title)

        var columns := HBoxContainer.new()
        columns.add_theme_constant_override("separation", 12)
        column.add_child(columns)

        if _hero != null:
                for job in JOB_KEYS:
                        if not _hero.data.job_defs.has(job):
                                continue
                        var col := _build_job_column(job)
                        columns.add_child(col)
                        _job_columns.append(col)

        var buttons := HBoxContainer.new()
        buttons.alignment = BoxContainer.ALIGNMENT_END
        column.add_child(buttons)
        var close_btn := Button.new()
        close_btn.text = Loc.t("Close")
        close_btn.custom_minimum_size = Vector2(140.0, 38.0)
        close_btn.pressed.connect(close)
        buttons.add_child(close_btn)


## Колонка профессии: 4 ранга + способности по min_rank + XP-бар до след. ранга.
func _build_job_column(job: String) -> Control:
        var col := VBoxContainer.new()
        col.add_theme_constant_override("separation", 6)
        col.size_flags_horizontal = Control.SIZE_EXPAND_FILL

        var header := Assets.make_label(Loc.t(String(JOB_LABELS.get(job, job))), 17)
        header.add_theme_color_override("font_color", Color(0.85, 0.8, 0.65))
        col.add_child(header)

        var job_state: Dictionary = {}
        match job:
                "mage":
                        job_state = _hero.job_mage
                "fighter":
                        job_state = _hero.job_fighter
                "archer":
                        job_state = _hero.job_archer
        var current_rank := String(job_state.get("rank", "Apprentice"))
        var job_xp := int(job_state.get("xp", 0))

        # Пороги рангов (job_defs.rank_thresholds или DEFAULT_JOB_THRESHOLDS героя).
        var thresholds: Array = Character.DEFAULT_JOB_THRESHOLDS
        var defs: Variant = _hero.data.job_defs.get(job, {})
        if defs is Dictionary:
                var raw: Variant = (defs as Dictionary).get("rank_thresholds", null)
                if raw is Array and not (raw as Array).is_empty():
                        thresholds = raw
        var rank_idx := 0
        for i in range(thresholds.size()):
                if job_xp >= int(thresholds[i]):
                        rank_idx = i

        for i in range(RANK_KEYS.size()):
                var rank_key := String(RANK_KEYS[i])
                var is_current := rank_key == current_rank
                var row := VBoxContainer.new()
                row.add_theme_constant_override("separation", 2)
                col.add_child(row)

                var rank_label := Assets.make_label(Loc.t(rank_key), 14)
                rank_label.add_theme_color_override("font_color",
                                Color(0.9, 0.82, 0.55) if is_current else Color(0.62, 0.62, 0.62))
                row.add_child(rank_label)

                var abilities := _abilities_for_rank(job, rank_key)
                if abilities.is_empty():
                        var none := Assets.make_label("—", 12)
                        none.add_theme_color_override("font_color", Color(0.45, 0.45, 0.45))
                        row.add_child(none)
                else:
                        for ab_id in abilities:
                                var unlocked := SpellData.rank_sufficient(current_rank, rank_key)
                                var ab_label := Assets.make_label(
                                                Loc.d("abilities", ab_id, "display_name", String(ab_id)), 12)
                                ab_label.add_theme_color_override("font_color",
                                                Color(0.9, 0.82, 0.55) if unlocked else Color(0.5, 0.5, 0.5))
                                row.add_child(ab_label)

        # XP-бар до следующего ранга (полный на Master).
        var bar := ProgressBar.new()
        bar.custom_minimum_size = Vector2(0.0, 12.0)
        bar.min_value = 0.0
        bar.max_value = 1.0
        bar.value = _progress_to_next(job_xp, thresholds, rank_idx)
        col.add_child(bar)
        var xp_text := ""
        if rank_idx >= thresholds.size() - 1:
                xp_text = "%d XP" % job_xp
        else:
                xp_text = "%d / %d XP" % [job_xp, int(thresholds[rank_idx + 1])]
        var xp_label := Assets.make_label(xp_text, 11)
        xp_label.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
        col.add_child(xp_label)
        return col


## Прогресс 0..1 от порога текущего ранга к следующему (1.0 на последнем).
func _progress_to_next(job_xp: int, thresholds: Array, rank_idx: int) -> float:
        if rank_idx >= thresholds.size() - 1:
                return 1.0
        var cur := int(thresholds[rank_idx])
        var next := int(thresholds[rank_idx + 1])
        if next <= cur:
                return 1.0
        return clampf(float(job_xp - cur) / float(next - cur), 0.0, 1.0)


## Способности профессии на ранге (abilities.json: job + min_rank), в порядке JSON.
func _abilities_for_rank(job: String, rank_key: String) -> Array[String]:
        var out: Array[String] = []
        var table: Dictionary = DB.get_table("abilities")
        for id in table:
                var ab: Dictionary = table[id]
                if String(ab.get("job", "")) == job and String(ab.get("min_rank", "")) == rank_key:
                        out.append(String(id))
        return out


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
