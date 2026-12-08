shader_type canvas_item;
render_mode blend_mix;

uniform float lightIntensity : hint_range(0.0, 10.0) = 1.0;
uniform float lightOpacity : hint_range(0.0, 1.0) = 1.0;

void light() {
	float cNdotL = max(0.0, dot(NORMAL, LIGHT_DIRECTION));
	float lightLevel = LIGHT_ENERGY * cNdotL * lightIntensity;
	float cutOffLight = smoothstep(0.175, 0.225, lightLevel);

	LIGHT = vec4(LIGHT_COLOR.rgb * COLOR.rgb * lightLevel, cutOffLight * lightOpacity);
}

