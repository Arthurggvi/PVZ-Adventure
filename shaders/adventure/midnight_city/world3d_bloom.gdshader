shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://shaders/adventure/midnight_city/world3d_optical.gdshaderinc"
uniform vec2 source_texel=vec2(0.000938,0.001667);
void fragment(){
	vec2 u=UV,s=source_texel;
	vec3 c=optical_highlight(composite_scene(TEXTURE,u))*.16;
	c+=(optical_highlight(composite_scene(TEXTURE,u+vec2(s.x*3.0,0)))+optical_highlight(composite_scene(TEXTURE,u-vec2(s.x*3.0,0))))*.12;
	c+=(optical_highlight(composite_scene(TEXTURE,u+vec2(0,s.y*3.0)))+optical_highlight(composite_scene(TEXTURE,u-vec2(0,s.y*3.0))))*.12;
	c+=(optical_highlight(composite_scene(TEXTURE,u+s*vec2(3,3)))+optical_highlight(composite_scene(TEXTURE,u+s*vec2(-3,3)))
		+optical_highlight(composite_scene(TEXTURE,u+s*vec2(3,-3)))+optical_highlight(composite_scene(TEXTURE,u-s*vec2(3,3))))*.09;
	COLOR=vec4(optical_encode(c),1.0);
}
