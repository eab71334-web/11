extends Node2D

@onready var background_rect = $%Background

var probability_angle = [[45, 0.5], [-45, 0.5], [0, 0.2]]
var probability_palette = [
	[[Color(0.79, 0.76, 0.98, 1.0), Color(0.59, 0.62, 0.98, 1.0)], 1.0],
	[[Color.html("#4b91499f"), Color.html("#d5fac3")], 1.0]
]

var probability_y_offset = [[0.05, 0.5], [0.5, 0.5], [20, 0.5]]


func setup(pos, size, _palette: ColorPalette):
	ZIndex.set_layer(self, ZIndex.BACKGROUND_SHADOW)
	self.global_position = pos

	background_rect.position = Vector2(0, 0)
	background_rect.set_deferred("size", size)
	# noise_rect.set_deferred("size", size)

	# var angle = get_in_probability_array(probability_angle)

	var color_1: Color
	var color_2: Color

	if not _palette:
		var palette = get_in_probability_array(probability_palette)
		color_1 = palette[0]
		color_2 = palette[1]
	else:
		color_1 = _palette.background_color_1
		color_2 = _palette.background_color_2

	# var y_offset = get_in_probability_array(probability_y_offset)

	background_rect.material.set_shader_parameter("color_1", color_1.darkened(0.2))
	# background_rect.material.set_shader_parameter("color_1", color_1)
	background_rect.material.set_shader_parameter("color_2", color_2)
	background_rect.material.set_shader_parameter("color_3", color_2.darkened(0.5))
	# background_rect.material.set_shader_parameter("y_offset", y_offset)


func get_in_probability_array(probability_array: Array):
	var total_weight = 0.0

	for entry in probability_array:
		total_weight += entry[1]

	var random_number = randf_range(0, total_weight)

	var current_weight = 0.0

	for entry in probability_array:
		current_weight += entry[1]

		if random_number <= current_weight:
			return entry[0]

	return probability_array[-1][0]
