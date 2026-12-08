shader_type canvas_item;

uniform vec4 outline_color : source_color = vec4(1.0);

bool isAntialiasedEdge(vec4 color) {
	return color.a < 1.0 && color.a > 0.0;
}

void fragment() {
	vec2 pixelCoords = UV / TEXTURE_PIXEL_SIZE;
	vec4 color = texture(TEXTURE, UV);
	if (isAntialiasedEdge(color)) {
		color = outline_color;
	} else {
		float maxAlpha = 0.0;
		float minAlpha = 1.0;
		for (float y = -1.0; y <= 1.0; y += 2.0) {
			for (float x = -1.0; x <= 1.0; x += 2.0) {
				vec4 offsetColor = texture(TEXTURE, TEXTURE_PIXEL_SIZE * (pixelCoords + vec2(x, y)));
				if (isAntialiasedEdge(offsetColor)) {
					maxAlpha = max(maxAlpha, offsetColor.a);
					minAlpha = min(minAlpha, offsetColor.a);
				} 
			}
		}

		if (color.a < 1.0 && maxAlpha > 0.0) {
			color = outline_color;
			color.a = maxAlpha;
		} else if (minAlpha < 0.85) {
			color = mix(outline_color, color, minAlpha);
		}
	}

	COLOR = color;
}
