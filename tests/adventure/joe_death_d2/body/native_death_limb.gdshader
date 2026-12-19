shader_type canvas_item;
render_mode unshaded;
#include "res://scripts/character/zombie_boss/joe/phase_two/joe_light.gdshaderinc"
#include "res://tests/adventure/joe_death_d2/body/fracture.gdshaderinc"
varying vec2 world_pos;
varying vec4 instance_tint;
void vertex(){world_pos=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;instance_tint=COLOR;}
void fragment(){
 vec4 art=fracture_surface(texture(TEXTURE,UV),UV);
 vec2 alpha_gradient=furnace_skill_gradient(art.a,world_pos);
 COLOR=vec4(joe_shade(art.rgb,world_pos,alpha_gradient)*instance_tint.rgb,art.a*instance_tint.a);
}
