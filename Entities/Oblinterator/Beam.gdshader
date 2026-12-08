shader_type canvas_item;
uniform float opacity: hint_range(0., 1.) = 1.0; 

void fragment(){
    vec2 newuv = UV;
    newuv.x -= TIME * 5.0;
    vec4 c = texture(TEXTURE, newuv);
		c.a *= opacity;
    COLOR = c;
}