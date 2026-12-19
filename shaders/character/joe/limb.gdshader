shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/character/joe/body_light.gdshaderinc"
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
 vec4 art=texture(TEXTURE,UV);
 if(death_focus>.001){
  vec2 d=(TEXTURE_PIXEL_SIZE)*death_focus*6.;
  art=focus_merge(art,texture(TEXTURE,clamp(UV+vec2(d.x,0.),0.,1.)),
      texture(TEXTURE,clamp(UV-vec2(d.x,0.),0.,1.)),
      texture(TEXTURE,clamp(UV+vec2(0.,d.y),0.,1.)),
      texture(TEXTURE,clamp(UV-vec2(0.,d.y),0.,1.)));
 }
 vec2 alpha_gradient=furnace_skill_gradient(art.a,world_pos);
 if(art.a*instance_tint.a<=0.)discard;
 COLOR=vec4(joe_shade(art.rgb,world_pos,alpha_gradient)*instance_tint.rgb,art.a*instance_tint.a);
}
