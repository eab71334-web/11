shader_type canvas_item;

uniform vec4 blob_color : source_color;
uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

vec3 get_color(float average) {
	vec3 color = vec3(0.0);

	if(average > 0.7) {
		color.r = blob_color.r;
		color.g = blob_color.g;
		color.b = blob_color.b;
		
		return color;
	}
	
	if(average > 0.5) {
		color.r = blob_color.r;
		color.g = blob_color.g;
		color.b = blob_color.b;
		
		return color;
	}
	
	if (average > 0.4) {
		color.r = blob_color.r;
		color.g = blob_color.g;
		color.b = blob_color.b;

		return color;
	}

	if (average > 0.2) {
		color.r = blob_color.r;
		color.g = blob_color.g;
		color.b = blob_color.b;

		return color;
	}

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
    alpha = smoothstep(0.225, 0.25, average);
//
	vec3 color = get_color(average);
//
	COLOR = vec4(color, alpha * opacity);
}