# Корневой скрипт единственной сцены res://scenes/Main.tscn.
# Всё дерево создаётся кодом (правило 1); скрипты меню и мира подгружаются
# через load() по путям, чтобы не создавать preload-циклы (правило 4).
# P3: Options/Load из меню открывают окна поверх меню; в игре загрузка слота
# пересоздаёт мир через единственную точку входа _spawn_world(force).
extends Node

var _main_menu: Node = null
var _world: Node = null
var _menu_window: Node = null  # OptionsWindow/SaveLoadWindow поверх меню (main_menu)
var _intro: Node = null        # P9: IntroOverlay перед миром новой игры


func _ready() -> void:
	_main_menu = (load("res://scripts/ui/MainMenu.gd") as GDScript).new()
	add_child(_main_menu)
	_main_menu.connect("new_game_pressed", on_new_game)
	_main_menu.connect("load_pressed", on_load)
	_main_menu.connect("options_pressed", on_options)
	_main_menu.connect("exit_pressed", on_exit)


func on_new_game() -> void:
	Game.new_game()
	_dismiss_menu()
	_show_intro()


## P9 (BLOCK 5): интро-лор (3 экрана) ДО мира; мир — по intro_finished.
func _show_intro() -> void:
	_intro = (load("res://scripts/ui/IntroOverlay.gd") as GDScript).new()
	add_child(_intro)
	_intro.connect("intro_finished", _on_intro_finished)


func _on_intro_finished() -> void:
	if _intro != null and is_instance_valid(_intro):
		_intro.queue_free()
	_intro = null
	_spawn_world()


## Меню Load -> окно слотов (6 слотов); фактический запуск мира — по slot_loaded.
func on_load() -> void:
	_open_save_load_menu()


## Меню Options -> окно настроек поверх меню (мануал p.6).
func on_options() -> void:
	_open_options_menu()


func on_exit() -> void:
	get_tree().quit()


# ---------- Окна поверх главного меню ----------

func _open_save_load_menu() -> void:
	if _menu_window != null:
		return
	_menu_window = (load("res://scripts/ui/SaveLoadWindow.gd") as GDScript).new()
	add_child(_menu_window)
	_menu_window.show_with_mode("load", "main_menu")
	_menu_window.connect("slot_loaded", _on_menu_slot_loaded)
	_menu_window.connect("closed", _on_menu_window_closed)


## Успешная загрузка из меню: Game.deserialize уже вызван в SaveSystem.load_slot.
func _on_menu_slot_loaded(_slot: int) -> void:
	_dismiss_menu()
	_spawn_world()


func _open_options_menu() -> void:
	if _menu_window != null:
		return
	_menu_window = (load("res://scripts/ui/OptionsWindow.gd") as GDScript).new()
	add_child(_menu_window)
	_menu_window.show_with_context("main_menu")
	_menu_window.connect("closed", _on_menu_window_closed)


func _on_menu_window_closed() -> void:
	_menu_window = null


# ---------- Меню и мир ----------

func _dismiss_menu() -> void:
	if _main_menu != null and is_instance_valid(_main_menu):
		_main_menu.queue_free()
		_main_menu = null


## Единственная точка создания мира.
## force=false: повторный вызов игнорируется; force=true: мир пересоздаётся
## (эквивалент _reload_world из промпта) — используется при загрузке слота в игре.
## Состояние Game уже актуально (deserialize выполнен до сигнала slot_loaded).
func _spawn_world(force: bool = false) -> void:
	if _world != null and is_instance_valid(_world):
		if not force:
			return
		_world.queue_free()
	_world = (load("res://scripts/world/WorldRoot.gd") as GDScript).new()
	add_child(_world)
	_world.connect("slot_loaded_relayed", _on_world_slot_loaded)


## Загрузка слота из игры: SaveLoadWindow (in_game) -> WorldRoot ретранслирует
## slot_loaded -> пересоздаём мир с состоянием из слота.
func _on_world_slot_loaded(_slot: int) -> void:
	_spawn_world(true)
