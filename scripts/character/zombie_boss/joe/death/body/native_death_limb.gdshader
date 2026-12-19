shader_type canvas_item;
render_mode unshaded;
#include "res://scripts/character/zombie_boss/joe/phase_two/joe_light.gdshaderinc"
#include "res://scripts/character/zombie_boss/joe/death/body/fracture.gdshaderinc"
varying vec2 world_pos;
varying vec4 instance_tint;
void vertex(){world_pos=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;instance_tint=COLOR;}
void fragment(){
 vec4 art=fracture_surface(texture(TEXTURE,UV),UV);
 vec2 alpha_gradient=furnace_skill_gradient(art.a,world_pos);
 vec3 lit=joe_shade(art.rgb,world_pos,alpha_gradient)*instance_tint.rgb; // 保留角色机械臂的日常照明。
 lit=plume_backlight(lit,alpha_gradient);
 COLOR=vec4(mix(lit,vec3(.008,.008,.018),strike_ink),art.a*instance_tint.a);
}
