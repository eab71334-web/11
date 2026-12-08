shader_type canvas_item;

uniform vec4 color_1 : source_color = vec4(0.4,0.25,0.5,1.0);
uniform vec4 color_2 : source_color = vec4(0.5,0.75,1.0,1.0);
uniform float y_offset = 0.5;
uniform float angle = 45.0;

uniform float vignette_amount : hint_range(0.0, 2.0) = 2.0; // Vignette amount, where 1.0 is no vignette and 0.0 is full vignette
uniform float vignette_size : hint_range(0.0, 1.0) = 0.5; // Controls the size of the vignette effect
uniform vec4 vignette_color : source_color = vec4(0.0, 0.0, 0.0, 1.0); // Color of the vignette, usually black

uniform float multiplier: hint_range(0.0, 0.5) = 0.05;
uniform float softness: hint_range(0.0, 5.0) = 3.0;


void fragment() {
	vec2 iResolution = 1.0 / SCREEN_PIXEL_SIZE;
	
	float aspect = iResolution.y / iResolution.x;
    float value;
	vec2 uv = FRAGCOORD.xy / iResolution.y;
//	vec2 uv = UV;
    uv -= vec2(0.5, 0.5*aspect);
    float rot = radians(angle); 
    mat2 m = mat2(vec2(cos(rot), -sin(rot)), vec2(sin(rot), cos(rot)));
   	uv  = m * uv;
	
    uv.y+=y_offset*(50.0-aspect);
    vec2 pos = 15.0*uv;
    vec2 rep = fract(pos);
    float dist = 2.0*min(min(rep.x, 2.0-rep.x), min(rep.y, 2.0-rep.y));
    float squareDist = length((floor(pos)+vec2(0.5)) - vec2(2.0) );
    
    float edge = sin(TIME * 0.5-squareDist*0.5)*0.5+0.5;
	
    uv = uv * 2.0 - 1.0; // Transform to range (-1, 1)
	
    value += squareDist*.5;
	
	float vignette = smoothstep(multiplier, 1.4 - softness, distance(UV, vec2(0.5)));
	
    COLOR = mix(color_1, color_2, edge);
	COLOR = mix(COLOR, mix(vignette_color, color_1, 0.2), vignette);
//    COLOR.a = 0.25*clamp(value, 0.0, 1.0);
	
	// Place fragment code here.
}
