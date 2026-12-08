shader_type canvas_item;

// Uniforms can be added here if needed, e.g., for resolution and time
//uniform vec2 iResolution;
//uniform float iTime;

// Define your constants

uniform vec4 color_1 : source_color = vec4(0.4,0.25,0.5,1.0);
uniform vec4 color_2 : source_color = vec4(0.5,0.75,1.0,1.0);
uniform vec4 color_3 : source_color = vec4(0.5,0.75,1.0,1.0);

const vec3 BLACK_COL = vec3(16, 21, 25) / 255.0;

// Function definitions
float SS(float l, float s, float SF) {
    return smoothstep(SF, -SF, l - s);
}

void fragment() {
	vec2 iResolution = 1.0 / SCREEN_PIXEL_SIZE;
	float aspect = iResolution.y / iResolution.x;

	float SF = 1.0 / min(iResolution.x, iResolution.y);
    // Convert fragCoord to UV
//    vec2 uv = (FRAGCOORD.xy - iResolution.xy * 0.5) / iResolution.y;
	vec2 uv = UV * 2.; 

    float m = 0.0;
    float t = TIME * 0.1;
    for (float i = 0.0; i < 30.0; i += 1.0) {
        float sv = sin(uv.x * 5.0 + cos(t + i * 0.4)) * 0.1;
        float y = uv.y + i * 0.025 - 0.25 - 1.2;
        m += (SS(y, sv, SF) - SS(y + 0.001 , sv, SF) * 0.975) * (0.75 + i * 0.01) * 0.9;
    }

//    vec3 col = mix(color_1.xyz, (0.5 + 0.5 * cos(TIME + uv.xyx + vec3(0.0, 2.0, 4.0))), m);
    vec3 col = mix(color_1.xyz, mix(color_2.xyz, color_3.xyz,  uv.xyx * 0.5), m);

    COLOR = vec4(col, 1.0);
}