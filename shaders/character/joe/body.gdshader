shader_type canvas_item;
render_mode unshaded,blend_premul_alpha;
#include "res://shaders/character/joe/body_light.gdshaderinc"
uniform sampler2D idle_art : filter_linear_mipmap, repeat_disable;
uniform sampler2D active_art : filter_linear_mipmap, repeat_disable;
uniform sampler2D flow_map : filter_linear, repeat_disable;
uniform sampler2D distances : filter_linear, repeat_disable;
uniform float pose_mix = 0.;
uniform float lean = 0.;
uniform float sink = 0.;
uniform float cloth = 0.;
varying vec2 world_pos;
varying vec4 instance_tint;
void vertex(){world_pos=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;instance_tint=COLOR;}
uniform float death_focus=0.;
vec4 focus_merge(vec4 c,vec4 s0,vec4 s1,vec4 s2,vec4 s3){
 float a=c.a*.28+(s0.a+s1.a+s2.a+s3.a)*.18;
 vec3 rgb=c.rgb*c.a*.28+(s0.rgb*s0.a+s1.rgb*s1.a+s2.rgb*s2.a+s3.rgb*s3.a)*.18;
 return vec4(rgb/max(a,.0001),a);
}
void fragment(){
 vec2 p=UV*vec2(400.,600.);
 float upper=1.-smoothstep(265.,550.,p.y);
 p.x-=lean*(580.-p.y)*upper;
 p.y-=sink*upper;
 float hem=smoothstep(275.,370.,p.y)*(1.-smoothstep(495.,570.,p.y));
 float side=smoothstep(35.,90.,abs(p.x-175.));
 p.x-=cloth*sin(p.y*.021-clock*3.6)*hem*side;
 p.x-=sin(clock*1.85)*.65*exp(-pow((p.y-170.)/92.,2.));
 vec2 uv=p/vec2(400.,600.);
 vec3 rgb;float alpha;
 if(pose_mix==0. && death_focus<=.001){vec4 endpoint=texture(idle_art,uv);rgb=endpoint.rgb;alpha=endpoint.a;}
 else if(pose_mix==1. && death_focus<=.001){vec4 endpoint=texture(active_art,uv);rgb=endpoint.rgb;alpha=endpoint.a;}
 else{
  vec4 flow=(texture(flow_map,uv)-.5)*128.;
  vec2 ua=uv-flow.xy*pose_mix/vec2(400.,600.);
  vec2 ub=uv-flow.zw*(1.-pose_mix)/vec2(400.,600.);
  vec4 a=texture(idle_art,ua);
  if(death_focus>.001){
   vec2 d=(1./vec2(textureSize(idle_art,0)))*death_focus*6.;
   a=focus_merge(a,texture(idle_art,clamp(ua+vec2(d.x,0.),0.,1.)),
       texture(idle_art,clamp(ua-vec2(d.x,0.),0.,1.)),
       texture(idle_art,clamp(ua+vec2(0.,d.y),0.,1.)),
       texture(idle_art,clamp(ua-vec2(0.,d.y),0.,1.)));
  }
  vec4 b=texture(active_art,ub);
  if(death_focus>.001){
   vec2 d=(1./vec2(textureSize(active_art,0)))*death_focus*6.;
   b=focus_merge(b,texture(active_art,clamp(ub+vec2(d.x,0.),0.,1.)),
       texture(active_art,clamp(ub-vec2(d.x,0.),0.,1.)),
       texture(active_art,clamp(ub+vec2(0.,d.y),0.,1.)),
       texture(active_art,clamp(ub-vec2(0.,d.y),0.,1.)));
  }
  float da=(texture(distances,ua).r-.5)*64.;
  float db=(texture(distances,ub).g-.5)*64.;
  float edge=mix(da,db,pose_mix);
  alpha=smoothstep(-.7,.7,edge);
  float transfer=smoothstep(.38,.62,pose_mix);
  rgb=(a.rgb*a.a*(1.-transfer)+b.rgb*b.a*transfer)/max(.001,a.a*(1.-transfer)+b.a*transfer);
  if(pose_mix<.001){rgb=a.rgb;alpha=a.a;}
  if(pose_mix>.999){rgb=b.rgb;alpha=b.a;}
 }
 vec2 alpha_gradient=furnace_skill_gradient(alpha,world_pos);
 if(alpha*instance_tint.a<=0.)discard;
 rgb=joe_shade(rgb,world_pos,alpha_gradient)*instance_tint.rgb;
 alpha*=instance_tint.a;
 COLOR=vec4(rgb*alpha,alpha);
}
