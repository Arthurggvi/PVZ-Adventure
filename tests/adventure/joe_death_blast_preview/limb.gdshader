shader_type canvas_item;
render_mode unshaded;
#include "res://scripts/character/zombie_boss/joe/phase_two/joe_light.gdshaderinc"
#include "res://tests/adventure/joe_death_blast_preview/fracture.gdshaderinc"
varying vec2 world_pos;
varying vec4 instance_tint;
void vertex(){world_pos=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;instance_tint=COLOR;}
void fragment(){
 vec4 src=rupture(texture(TEXTURE,UV),UV);
 vec3 lit=joe_shade(src.rgb,world_pos,furnace_skill_gradient(src.a,world_pos));
 lit=max(lit,src.rgb*vec3(.21,.17,.14));
 float blue=smoothstep(.08,.40,lit.b-lit.r);
 lit=mix(lit,lit*.68+src.rgb*vec3(.75,.64,.54)*.30,blue*.54);
 COLOR=vec4(lit*instance_tint.rgb,src.a*instance_tint.a);
}
