extends Node2D

@onready var layers: Dictionary = range(32).reduce(
	func(acc, i): 
		var layer_name = ProjectSettings.get_setting("layer_names/2d_physics/layer_%d" % (i + 1))
		if layer_name != "":
			acc[layer_name] = i + 1
		return acc
, {})

var presets = {
	"platform": [17760263, 1793]
}

func has_layer(node: CollisionObject2D, layer_name: String):
	assert_layer_exists(layer_name)

	var layer_number = layers[layer_name]
	return node.get_collision_layer_value(layer_number)

func has_mask(node: CollisionObject2D, layer_name: String):
	assert_layer_exists(layer_name)

	var layer_number = layers[layer_name]
	return node.get_collision_mask_value(layer_number)

func set_layer_value(node: CollisionObject2D, layer_name: String, value: bool):
	assert_layer_exists(layer_name)

	var layer_number = layers[layer_name]
	node.set_collision_layer_value(layer_number, value)

func set_mask_value(node: CollisionObject2D, layer_name: String, value: bool):
	assert_layer_exists(layer_name)

	var layer_number = layers[layer_name]
	node.set_collision_mask_value(layer_number, value)

func set_layer_values(node: CollisionObject2D, layer_names: Array, value: bool):
	for layer_name in layer_names:
		set_layer_value(node, layer_name, value)

func set_mask_values(node: CollisionObject2D, layer_names: Array, value: bool):
	for layer_name in layer_names:
		set_mask_value(node, layer_name, value)

func get_layer_bit_value(layer_name):
	assert_layer_exists(layer_name)
	var layer_number = layers[layer_name]
	return 1 << (layer_number - 1)

func get_combined_layer_bit_value(layer_names):
	var bit_value = 0
	for layer_name in layer_names:
		bit_value |= get_layer_bit_value(layer_name)
	return bit_value

func assert_layer_exists(layer_name):
	assert(layers.has(layer_name), "Layer '%s' does not exist" % layer_name)
