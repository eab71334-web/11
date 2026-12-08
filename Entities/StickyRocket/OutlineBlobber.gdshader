shader_type canvas_item;

uniform vec4 blob_color : source_color;
uniform vec4 blob_outline_color : source_color;
uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float border_width: hint_range(0.0, 0.5);
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

vec4 get_color(float average) {
	vec4 color = vec4(0.0);
	
	if (average > 0.1 + border_width) {
		color.r = blob_color.r;
		color.g = blob_color.g;
		color.b = blob_color.b;
		color.a = opacity;

		return color;
	}

	color.r = blob_outline_color.r;
	color.g = blob_outline_color.g;
	color.b = blob_outline_color.b;
	color.a = 1.0;
	return color;
}

void fragment() {
	COLOR = texture(TEXTURE, UV);
//	COLOR = blur_size(SCREEN_TEXTURE, SCREEN_UV, SCREEN_PIXEL_SIZE);
	
	float alpha = 1.0;
	float average = (COLOR.r + COLOR.g + COLOR.b) / 3.0;
//
//	if (average < 0.5) {	
//		alpha = 0.;
//	}
    alpha = smoothstep(0.1, 0.125, average);
//
	vec4 color = get_color(average);
	color.a *= alpha;
//
	COLOR = vec4(color);
}