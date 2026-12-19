shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "res://shaders/character/john/body_lighting.gdshaderinc"
// 原画双 UV 单次合成：遮挡补偿在同一像素内完成，不让两张半透明躯干相互漏底。
uniform sampler2D stand_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D charge_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D stand_mask : filter_linear, repeat_disable;
uniform sampler2D charge_mask : filter_linear, repeat_disable;
uniform int part = 0; // 0 躯干、1 远臂、2 近臂、3 刚性脸。
uniform float pose_mix = 0.;
uniform float layer_opacity = 1.;
uniform vec2 stand_x;
uniform vec2 stand_y;
uniform vec2 stand_o;
uniform vec2 charge_x;
uniform vec2 charge_y;
uniform vec2 charge_o;
varying vec2 local_pos;
varying vec2 world_pos;
varying vec2 second_uv;
void vertex(){
 local_pos=VERTEX;
 world_pos=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;
 // 顶点色的四个通道只保存第二套 UV 的高低位，避免 8bit 采样跳动。
 second_uv=COLOR.rg+COLOR.ba/255.;
}
float valid_uv(vec2 uv){return step(0.,uv.x)*step(uv.x,1.)*step(0.,uv.y)*step(uv.y,1.);}
vec4 pm(vec4 src,float m,vec3 lit){float a=src.a*clamp(m,0.,1.);return vec4(lit*a,a);}
vec4 over(vec4 base,vec4 top){return top+base*(1.-top.a);}
void fragment(){
 vec2 su=part==0?UV:(stand_x*local_pos.x+stand_y*local_pos.y+stand_o)/vec2(600.,550.);
 vec2 cu=part==0?second_uv:(charge_x*local_pos.x+charge_y*local_pos.y+charge_o)/vec2(600.,550.);
 vec2 s_uv=clamp(su,0.,1.),c_uv=clamp(cu,0.,1.);
 vec4 s=texture(stand_tex,s_uv),c=texture(charge_tex,c_uv);
 s.a*=valid_uv(su);c.a*=valid_uv(cu);
 vec3 sm=texture(stand_mask,s_uv).rgb,cm=texture(charge_mask,c_uv).rgb;
 float sr=smoothstep(.25,.8,s.a)*(1.-smoothstep(.18,.88,texture(stand_tex,clamp(s_uv+vec2(0.,6./float(textureSize(stand_tex,0).y)),0.,1.)).a));
 float cr=smoothstep(.25,.8,c.a)*(1.-smoothstep(.18,.88,texture(charge_tex,clamp(c_uv+vec2(0.,6./float(textureSize(charge_tex,0).y)),0.,1.)).a));
 vec3 sl=john_shade(s.rgb,s_uv,local_pos,world_pos,sr,vec2(233./600.,142./550.));
 vec3 cl=john_shade(c.rgb,c_uv,local_pos,world_pos,cr,vec2(244./600.,179./550.));
 vec4 a,b;
 if(part==0){
  float sh=max(sm.r,sm.g),ch=max(cm.r,cm.g);
  a=pm(s,1.-sh,sl); b=pm(c,1.-ch,cl);
  // 中央机械躯干的遮挡备份来自原站姿，而非前推臂的拉伸像素。
  vec2 e=(s_uv-vec2(.495,.465))/vec2(.23,.255);
  float inside=1.-smoothstep(.72,1.,dot(e,e));
  vec4 backing=over(pm(s,inside,sl),a);
  a=backing;
  // 仅在新姿态原本被前臂遮住的位置恢复旧姿态的躯干。
  b=over(backing*ch*c.a,b);
 }else if(part==1){
  a=pm(s,sm.r,sl);
  // 遮挡补偿只保留靠近肩轴的旧裁片，不在新手掌边缘留下第二只手。
  b=over(a*(1.-smoothstep(.47,.61,s_uv.y)),pm(c,cm.r,cl));
 }else if(part==2){
  a=pm(s,sm.g,sl);b=pm(c,cm.g,cl);
 }else{
  a=pm(s,sm.b,sl);b=pm(c,cm.b,cl);
 }
 // 轮廓平滑过渡；重叠装甲的纹理交接更短，避免两个装甲边缘长期重影。
 vec4 result=mix(a,b,pose_mix);
 float overlap=smoothstep(.32,.80,min(a.a,b.a));
 float switch_color=smoothstep(.38,.62,pose_mix);
 vec3 joined=mix(a.rgb/max(.001,a.a),b.rgb/max(.001,b.a),switch_color);
 result.rgb=mix(result.rgb,joined*result.a,overlap);
 COLOR=john_phase_echo(result*layer_opacity,UV);
}
