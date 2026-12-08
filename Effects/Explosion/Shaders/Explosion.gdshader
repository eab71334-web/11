shader_type canvas_item;

uniform int size = 1250;
uniform vec4 color: source_color = vec4(1.0);
uniform float time: hint_range(0.0, 1.0) = 0.0;

const float duration = 0.75;

float easeInCirc(float t) {
  return 1.0 - sqrt(1.0 - pow(t, 2));
}

float easeOutCirc(float t) {
  return sqrt(1.0 - pow(t - 1.0, 2));
}

void fragment() {
	float fsize = float(size);
	float maxRadius = fsize / 2.0 - 10.0;
	vec2 coords = (UV - vec2(0.5)) * vec2(fsize);
	
    float dist = distance(coords, vec2(0., 0.));

	float outerRadius = 0.15 * maxRadius + 0.85 * maxRadius * easeOutCirc(time);
	float innerRadius =  maxRadius * 2.5 * easeInCirc(time);

	float val = (
		smoothstep(innerRadius -1., innerRadius + 1., dist) - 
		smoothstep(outerRadius -1., outerRadius + 1., dist)
	) * (1.0 - smoothstep(0.5, 1.0, time));
	
	COLOR = color;
	COLOR.a *= val;
}
