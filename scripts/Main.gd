# Корневой скрипт единственной сцены res://scenes/Main.tscn.
# Всё дерево создаётся кодом (правило 1); скрипты меню и мира подгружаются
# через load() по путям, чтобы не создавать preload-циклы (правило 4).
extends Node

var _main_menu: Node = null
var _world: Node = null


func _ready() -> void:
	_main_menu = (load("res://scripts/ui/MainMenu.gd") as GDScript).new()
	add_child(_main_menu)
	_main_menu.connect("new_game_pressed", on_new_game)
	_main_menu.connect("load_pressed", on_load)
	_main_menu.connect("exit_pressed", on_exit)


func on_new_game() -> void:
	Game.new_game()
	_dismiss_menu()
	_enter_world()


## Загрузка слота 1: мир запускается без сброса состояния (Game.deserialize уже вызван).
func on_load() -> void:
	if SaveSystem.load_slot(1):
		_dismiss_menu()
		_enter_world()
	else:
		print("Main: загрузка не удалась — остаёмся в меню")


func on_exit() -> void:
	get_tree().quit()


func _dismiss_menu() -> void:
	if _main_menu != null and is_instance_valid(_main_menu):
		_main_menu.queue_free()
		_main_menu = null


## Мир создаётся один раз: повторный вызов (например, после загрузки) игнорируется.
func _enter_world() -> void:
	if _world != null and is_instance_valid(_world):
		return
	_world = (load("res://scripts/world/TestBoot.gd") as GDScript).new()
	add_child(_world)
