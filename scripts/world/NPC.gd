# class_name NPC — статичный житель локации (P5). Мануал p.8: NPC на локации;
# диалоги-ветвления — P8, сейчас приветствие из dialogues.json.
# Визуал: капсула-плейсхолдер + Label3D с именем (правило 5 проекта).
# NPC НЕ двигаются (решение P5). Взаимодействие: E рядом — WorldRoot находит
# ближайшего через LocationScene.nearest_npc и открывает DialogueWindow.
class_name NPC
extends Node3D

const INTERACT_RADIUS: float = 2.5   # радиус interact (E), мануал-диапазон P5

var npc_id: String = ""
var display_name: String = ""
var dialogue_id: String = ""
# P7: торговец/мастер за этим NPC (id из traders.json; пусто — просто житель).
# Читает WorldRoot._open_dialogue_window -> DialogueWindow строит кнопки
# Trade/Alchemy/Learn по типу торговца.
var trader_id: String = ""
var interact_radius: float = INTERACT_RADIUS


## Построение визуала. Вызывать после add_child (или до — тогда визуал
## построится в _ready по непустому npc_id).
func _ready() -> void:
	add_to_group("npcs")
	if not npc_id.is_empty():
		_build_visuals()


func setup(id: String, name_text: String, new_dialogue_id: String) -> void:
	npc_id = id
	display_name = name_text
	dialogue_id = new_dialogue_id
	if is_inside_tree():
		_build_visuals()


## P7: трейдер-id из locations.json (traders.json подключается окнами).
func set_trader(id: String) -> void:
	trader_id = id


func _build_visuals() -> void:
	# Капсула-плейсхолдер: тело 1.7 м + цветNeutral серо-синий.
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.9, 0.0)
	body.add_child(shape)
	var visual := Assets.placeholder_mesh(Vector3(0.7, 1.7, 0.7), Color(0.55, 0.5, 0.42))
	visual.position = Vector3(0.0, 0.85, 0.0)
	body.add_child(visual)
	add_child(body)
	var label := Label3D.new()
	label.text = display_name
	label.position = Vector3(0.0, 2.15, 0.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.01
	label.font_size = 24
	label.outline_size = 8
	label.modulate = Color(0.95, 0.9, 0.6)
	add_child(label)
