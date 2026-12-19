shader_type canvas_item;
render_mode unshaded,blend_premul_alpha;
#include "res://scripts/character/zombie_boss/joe/phase_two/joe_light.gdshaderinc"
#include "res://tests/adventure/joe_death_blast_preview/fracture.gdshaderinc"
uniform sampler2D idle_art : filter_linear_mipmap, repeat_disable;
uniform sampler2D active_art : filter_linear_mipmap, repeat_disable;
uniform sampler2D flow_map : filter_linear, repeat_disable;
uniform sampler2D distances : filter_linear, repeat_disable;
uniform float pose_mix=0.;
uniform float lean=0.;
uniform float sink=0.;
uniform float cloth=0.;
varying vec2 world_pos;
varying vec4 instance_tint;
void vertex(){world_pos=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;instance_tint=COLOR;}
void fragment(){
 vec2 p=UV*vec2(400.,600.);
 float upper=1.-smoothstep(265.,550.,p.y);
 p.x-=lean*(580.-p.y)*upper;
 p.y-=sink*upper;
 float hem=smoothstep(275.,370.,p.y)*(1.-smoothstep(495.,570.,p.y));
 float side=smoothstep(35.,90.,abs(p.x-175.));
 p.x-=cloth*sin(p.y*.021-clock*3.6)*hem*side;
 vec2 uv=p/vec2(400.,600.);
 vec4 flow=(texture(flow_map,uv)-.5)*128.;
 vec2 ua=uv-flow.xy*pose_mix/vec2(400.,600.);
 vec2 ub=uv-flow.zw*(1.-pose_mix)/vec2(400.,600.);
 vec4 a=texture(idle_art,ua);
 vec4 b=texture(active_art,ub);
 float da=(texture(distances,ua).r-.5)*64.;
 float db=(texture(distances,ub).g-.5)*64.;
 float alpha=smoothstep(-.7,.7,mix(da,db,pose_mix));
 float transfer=smoothstep(.38,.62,pose_mix);
 vec3 rgb=(a.rgb*a.a*(1.-transfer)+b.rgb*b.a*transfer)/max(.001,a.a*(1.-transfer)+b.a*transfer);
 if(pose_mix<.001){rgb=a.rgb;alpha=a.a;}
 if(pose_mix>.999){rgb=b.rgb;alpha=b.a;}
 vec4 src=rupture(vec4(rgb,alpha),ub);
 vec3 lit=joe_shade(src.rgb,world_pos,furnace_skill_gradient(src.a,world_pos));
 lit=max(lit,src.rgb*vec3(.21,.17,.14));
 // Preserve the gold, purple cloth and ink under blue light; avoid a flat cyan silhouette.
 float blue=smoothstep(.08,.40,lit.b-lit.r);
 lit=mix(lit,lit*.68+src.rgb*vec3(.75,.64,.54)*.30,blue*.54);
 alpha=src.a*instance_tint.a;
 COLOR=vec4(lit*instance_tint.rgb*alpha,alpha);
}
