// 闭合壳体复用原生炉膛受光，正背面使用Sprite顶点色保留厚度。
shader_type canvas_item;
render_mode unshaded;
#include "res://scripts/character/zombie_boss/joe/phase_two/joe_light.gdshaderinc"
varying vec2 world;
varying vec4 tint;
void vertex(){
	world=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;
	tint=COLOR;
}
void fragment(){
	vec4 source=texture(TEXTURE,UV);
	vec3 rgb=joe_shade(source.rgb,world,furnace_skill_gradient(source.a,world));
	COLOR=vec4(rgb,source.a)*tint;
}
