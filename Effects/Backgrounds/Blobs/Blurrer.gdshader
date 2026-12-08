shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;

uniform float blurSize : hint_range(0,7.5) = 3.5;

void fragment() {
	COLOR = textureLod(screen_texture, SCREEN_UV, blurSize);
}
