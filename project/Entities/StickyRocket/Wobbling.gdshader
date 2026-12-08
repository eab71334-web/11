shader_type canvas_item;

uniform float shake_factor : hint_range(1.0, 100.0) = 100.0;

void vertex() {
	
	float shake_amount = 5.0;
	
	if (shake_factor > 1.0) {
		shake_amount = 10.0;
	}
	
	if(UV.y < 0.1) {
		VERTEX.y += sin(TIME * 5.0 + VERTEX.y * 20.0) * 5.0;	
		VERTEX.x += cos(TIME * shake_factor * 1.0 + VERTEX.x * shake_factor * 5.0) * shake_amount;	
	}
	
//	if(UV.y > 0.5 && UV.y < 0.6) {
//		VERTEX.y -= sin(TIME * 5.0 + VERTEX.x * 20.0) * 5.0;	
//		VERTEX.x -= sin(TIME * 5.0 + VERTEX.x * 20.0) * 5.0;	
//	}

	
	
}

void fragment() {
	// Place fragment code here.
}
