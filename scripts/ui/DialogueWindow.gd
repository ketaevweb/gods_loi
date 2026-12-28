# DialogueWindow — приветствие NPC (P5, мануал p.8: NPC на локации).
# Текст из res://data/dialogues.json по dialogue_id (DB.get_dialogue);
# отсутствующий id — fallback «Hello, I am <name>.» (правило 5).
# ModalStack-модал layer=41 (над мировыми окнами 40, под SaveLoad 45).
# Диалоги-ветвления — P8: сейчас имя + текст + Close/Esc.
class_name DialogueWindow
extends CanvasLayer

signal closed

var npc_display_name: String = ""
var dialogue_id: String = ""

var _text_label: Label


func _ready() -> void:
	layer = 41
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_ui()
	BlackBox.log("dialogue.open", {"npc": npc_display_name, "id": dialogue_id})


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("pause"):
		return
	if ModalStack.top() != self:
		return
	get_viewport().set_input_as_handled()
	_close()


func _close() -> void:
	BlackBox.log("dialogue.close", {"npc": npc_display_name})
	closed.emit()
	ModalStack.pop()
	if not ModalStack.is_any_open():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(560.0, 0.0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _panel_style())
	center.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)

	var name_label := Assets.make_label(npc_display_name, 28)
	name_label.add_theme_color_override("font_color", Color(0.9, 0.82, 0.55))
	column.add_child(name_label)

	_text_label = Assets.make_label(_greeting_text(), 17)
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.custom_minimum_size = Vector2(520.0, 0.0)
	column.add_child(_text_label)

	var close_button := Button.new()
	close_button.text = "Close"
	close_button.custom_minimum_size = Vector2(160.0, 38.0)
	close_button.pressed.connect(_close)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(close_button)
	column.add_child(row)


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.09, 0.96)
	style.border_color = Color(0.62, 0.55, 0.35)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.content_margin_left = 18.0
	style.content_margin_right = 18.0
	style.content_margin_top = 14.0
	style.content_margin_bottom = 14.0
	return style


func _greeting_text() -> String:
	var dialogue: Dictionary = DB.get_dialogue(dialogue_id)
	if not dialogue.is_empty():
		return String(dialogue.get("text", ""))
	return "Hello, I am %s." % npc_display_name
