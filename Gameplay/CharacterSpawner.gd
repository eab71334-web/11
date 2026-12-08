extends Node2D
class_name CharacterSpawner

var CharacterScene = preload("res://Entities/Character/Character.tscn")

signal player_spawned(node: Node2D)


func spawn_player(index, position, color):
	var character_node = CharacterScene.instantiate()
	var characters = get_tree().get_nodes_in_group("characters")

	character_node.player_color = color
	character_node.global_position = position
	character_node.player_index = index

	get_parent().add_child(character_node, true)
	emit_signal("player_spawned", character_node)
	print("player spawned")


func _input(event):
	# print(event)
	if event is InputEventJoypadButton and event.pressed and event.button_index == 6:
		var character_node = CharacterScene.instantiate()
		var characters = get_tree().get_nodes_in_group("characters")

		var color = Color.from_hsv(randf(), 1, 1, 1)

		var position = Vector2(0, 0)

		if characters.size() > 0:
			position = (characters[0].get_node("Body").global_position - Vector2(0, 100))
		var index = event.device

		spawn_player(index, position, color)
