shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/character/john/body_lighting.gdshaderinc"
uniform vec2 eye_uv = vec2(.39,.26);
varying vec2 local_pos;
varying vec2 world_pos;
varying vec4 tint;
void vertex(){
 local_pos=VERTEX;
 world_pos=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;
 tint=COLOR;
}
uniform float death_focus=0.;
vec4 focus_merge(vec4 c,vec4 s0,vec4 s1,vec4 s2,vec4 s3){
 float a=c.a*.28+(s0.a+s1.a+s2.a+s3.a)*.18;
 vec3 rgb=c.rgb*c.a*.28+(s0.rgb*s0.a+s1.rgb*s1.a+s2.rgb*s2.a+s3.rgb*s3.a)*.18;
 return vec4(rgb/max(a,.0001),a);
}
void fragment(){
 vec4 src=texture(TEXTURE,UV);
 if(death_focus>.001){
  vec2 d=(TEXTURE_PIXEL_SIZE)*death_focus*6.;
  src=focus_merge(src,texture(TEXTURE,clamp(UV+vec2(d.x,0.),0.,1.)),
      texture(TEXTURE,clamp(UV-vec2(d.x,0.),0.,1.)),
      texture(TEXTURE,clamp(UV+vec2(0.,d.y),0.,1.)),
      texture(TEXTURE,clamp(UV-vec2(0.,d.y),0.,1.)));
 }
 float below=texture(TEXTURE,clamp(UV+vec2(0.,TEXTURE_PIXEL_SIZE.y*6.),0.,1.)).a;
 float rim=smoothstep(.25,.8,src.a)*(1.-smoothstep(.18,.88,below));
 COLOR=vec4(john_shade(src.rgb,UV,local_pos,world_pos,rim,eye_uv),src.a)*tint;
}
