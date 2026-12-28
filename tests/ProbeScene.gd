extends Node
func _ready() -> void:
	await get_tree().process_frame
	Game.new_game(12345)
	LocationManager.parent = self
	var world: Node = (load("res://scripts/world/WorldRoot.gd") as GDScript).new()
	add_child(world)
	LocationManager.enter_location("castle", false)
	await _frames(2)
	var player: CharacterBody3D = world._player
	player.global_position = Vector3(0.0, 5.0, 10.0)
	for i in range(140):
		await Engine.get_main_loop().physics_frame
		if i % 20 == 0:
			print("[probe] frame %d: y=%.3f vel=%.2f floor=%s pos=%s" % [
					i, player.global_position.y, player.velocity.y,
					player.is_on_floor(), player.global_position])
	get_tree().quit(0)
func _frames(count: int) -> void:
	for i in range(count):
		await get_tree().process_frame
