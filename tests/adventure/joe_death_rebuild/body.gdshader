shader_type canvas_item;
render_mode unshaded;
#include "res://scripts/character/zombie_boss/joe/phase_two/joe_light.gdshaderinc"
// 原始材质仍参与真实熔炉的方向性光照；仅改导管和机械眼的自发光。
uniform float power_off=0.;
uniform bool is_parent=false;
uniform float crack_amount=0.;
uniform float depth=0.;
uniform float opacity=1.;
uniform sampler2D platform_tex:filter_linear,repeat_disable;
uniform vec2 board_x=vec2(1.,0.);
uniform vec2 board_y=vec2(0.,1.);
uniform vec2 board_origin=vec2(0.);
uniform vec2 centre=vec2(0.);
uniform vec2 sink_axis=vec2(0.);
varying vec2 world_pos;
varying vec4 tint;
void vertex(){
 world_pos=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;
 tint=COLOR;
}
void fragment(){
 vec4 a=texture(TEXTURE,UV);
 vec2 d=TEXTURE_PIXEL_SIZE*2.;
 vec2 gradient=vec2(texture(TEXTURE,UV+vec2(d.x,0.)).a-texture(TEXTURE,UV-vec2(d.x,0.)).a,
 texture(TEXTURE,UV+vec2(0.,d.y)).a-texture(TEXTURE,UV-vec2(0.,d.y)).a);
 float cyan=smoothstep(.035,.19,min(a.g,a.b)-a.r*.94)*smoothstep(.22,.56,max(a.g,a.b));
 vec3 rgb=a.rgb;
 vec3 inert=vec3(dot(rgb,vec3(.25,.60,.15)))*vec3(.18,.25,.28);
 rgb=mix(rgb,inert,cyan*power_off*.93);
 vec3 lit=joe_shade(rgb,world_pos,gradient);
 float wash=smoothstep(.055,.39,lit.b-lit.r);
 lit=mix(lit,lit*.61+rgb*vec3(.80,.67,.56)*.38,wash*(1.-cyan)*.84);
 // 胸腔导能窗的细微真实裂纹仅在父体原画的局部材质上出现。
 if(is_parent && crack_amount>.001){
  vec2 q=(UV-vec2(.3575,.3017))*vec2(400.,600.);
  float dist=length(q);float marks=0.;
  for(int i=0;i<5;i++){
   float theta=float(i)*1.256+0.24+sin(float(i)*3.7)*.32;
   vec2 axis=vec2(cos(theta),sin(theta));
   float along=dot(q,axis);
   float normal=abs(dot(q,vec2(-axis.y,axis.x))+sin(along*.31+float(i))*.8);
   marks=max(marks,(1.-smoothstep(.35,.92,normal))*smoothstep(.4,2.,along)*(1.-smoothstep(12.,21.,along)));
  }
  float c=marks*crack_amount*(1.-smoothstep(18.,23.,dist));
  lit=mix(lit,lit*.22,c*.85)+vec3(.10,.21,.25)*c*.46;
 }
 // Warm metal detail survives even after emergency lamps shut down.
 lit=max(lit,rgb*vec3(.16,.12,.10));
 vec2 local=board_origin+world_pos.x*board_x+world_pos.y*board_y;
 vec2 uv=local/vec2(1536.,768.);
 vec2 ray=(uv-vec2(.58,.43))*vec2(960.,480.);
 float impact=39./sqrt(1.-2./39.)*length(ray)/length(vec2(637.5,length(ray)));
 float horizon=smoothstep(5.23,5.35,impact);
 float bridge=texture(platform_tex,clamp(uv,0.,1.)).a;
 float inside=float(all(greaterThanEqual(uv,vec2(0.)))&&all(lessThanEqual(uv,vec2(1.))));
 float local_depth=depth+clamp(dot(world_pos-centre,sink_axis)*.004,-.25,.25)*smoothstep(.1,.45,depth);
 float mask=mix(1.,inside*horizon*(1.-bridge),smoothstep(.24,.94,local_depth));
 COLOR=vec4(lit*tint.rgb,a.a*tint.a*mask*opacity);
}
