extends Node2D


func setup(pos, size, palette: ColorPalette):
	ZIndex.set_layer(self, ZIndex.BACKGROUND)
	self.global_position = pos

	%Background.position = Vector2(0, 0)
	%Background.set_deferred("size", size)
	%Background.texture.gradient.set_color(0, palette.background_color_1)
	%Background.texture.gradient.set_color(1, palette.background_color_2)
