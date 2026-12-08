shader_type canvas_item;

//void mainImage( out vec4 fragColor, in vec2 fragCoord )
//{
	//vec2 uv = fragCoord.xy / iResolution.xy;
   //
    //uv *=  1.0 - uv.yx;   //vec2(1.0)- uv.yx; -> 1.-u.yx; Thanks FabriceNeyret !
    //
    //float vig = uv.x*uv.y * 15.0; // multiply with sth for intensity
    //
    //vig = pow(vig, 0.25); // change pow for modifying the extend of the  vignette
//
    //
    //fragColor = vec4(vig); 
//}

uniform vec4 color: source_color;
uniform float multiplier = 0.2;
uniform float softness = 3.0;

void fragment() {
	float value = distance(UV, vec2(0.5));
	
	COLOR =  vec4(color.rgb, smoothstep(multiplier, softness, value));
	// Called for every pixel the material is visible on.
}

//void light() {
	// Called for every pixel for every light affecting the CanvasItem.
	// Uncomment to replace the default light processing function with this one.
//}
