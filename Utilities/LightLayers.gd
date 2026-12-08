extends Node2D

@onready var layers: Dictionary = range(32).reduce(
	func(acc, i): 
		var layer_name = ProjectSettings.get_setting("layer_names/2d_render/layer_%d" % (i + 1))
		if layer_name != "":
			acc[layer_name] = i + 1
		return acc
, {})

func has_layer(node: CanvasItem, layer_name: String):
	assert_layer_exists(layer_name)
	return node.light_mask & get_layer_bit_value(layer_name) > 0

func set_layer_value(node: CanvasItem, layer_name: String, value: bool):
	if value:
		node.light_mask = node.light_mask | get_layer_bit_value(layer_name)
	else:
		node.light_mask = node.light_mask & ~get_layer_bit_value(layer_name)


func set_layer_values(node: CanvasItem, layer_names: Array, value: bool):
	for layer_name in layer_names:
		set_layer_value(node, layer_name, value)

func get_layer_bit_value(layer_name):
	assert_layer_exists(layer_name)
	var layer_number = layers[layer_name]
	return 1 << (layer_number - 1)

func assert_layer_exists(layer_name):
	assert(layers.has(layer_name), "Layer '%s' does not exist" % layer_name)
