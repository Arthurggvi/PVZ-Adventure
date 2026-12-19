shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "res://shaders/character/john/body_lighting.gdshaderinc"
// 两张既有原画共用连续逆变换；轮廓按距离场合并，不使整个角色半透明。
uniform sampler2D source_a : filter_linear_mipmap, repeat_disable;
uniform sampler2D source_b : filter_linear_mipmap, repeat_disable;
uniform sampler2D distance_a : filter_linear, repeat_disable;
uniform sampler2D distance_b : filter_linear, repeat_disable;
uniform sampler2D coordinates : filter_linear, repeat_disable;
uniform sampler2D handover : filter_linear, repeat_disable;
uniform sampler2D entry_delta : filter_linear, repeat_disable;
uniform vec2 grid_size = vec2(81.,78.);
// 七层仅在过载交接帧启用；各机械段使用连续UV，数值纹理纵向拼接。
uniform float layer_count = 1.;
uniform int active_layers = 1;
uniform bool layer_masks = false;
uniform vec2 pose_origin = vec2(0.);
uniform float entry_weight = 0.;
uniform float body_darken = 0.;
// 落脚瞬间只提亮身体，35毫秒宽的冲击包络不覆盖场景和HUD。
uniform float contact_flash = 0.;
uniform bool dual_source = false;
uniform vec2 foot_uv=vec2(.5,.5);
uniform float foot_perspective=0.;
uniform float overload_gain=0.;
uniform float presentation_opacity=1.;
varying vec2 world_pos;
varying vec2 local_pos;
vec2 grid_uv(vec2 uv){return (uv*(grid_size-1.)+.5)/grid_size;}
float valid(vec2 uv){return step(0.,uv.x)*step(uv.x,1.)*step(0.,uv.y)*step(uv.y,1.);}
void vertex(){local_pos=VERTEX+pose_origin;world_pos=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;}
// 每个机械部件层独立采样与受光，避免胸甲和跨胸手臂之间插值不相邻UV。
vec4 shade_layer(vec2 shifted,int layer){
 vec2 sampled=clamp(grid_uv(shifted),vec2(.5)/grid_size,(grid_size-vec2(.5))/grid_size);
 sampled.y=(sampled.y+float(layer))/layer_count;
 vec4 maps=texture(coordinates,sampled);
 vec2 transfer=texture(handover,sampled).rg;
 // 部件距离即便加满4像素外缘余量仍全透明时，跳过原画与环境光采样。
 if(layer_masks&&(transfer.g-.5)*64.<=-4.8){return vec4(0.);}
 float f=dual_source?transfer.r:0.;
 vec4 a=texture(source_a,clamp(maps.xy,0.,1.));a.a*=valid(maps.xy);
 vec4 b=texture(source_b,clamp(maps.zw,0.,1.));b.a*=valid(maps.zw);
 float da=(texture(distance_a,clamp(maps.xy,0.,1.)).r-.5)*64.;
 float db=(texture(distance_b,clamp(maps.zw,0.,1.)).r-.5)*64.;
 da=mix(-32.,da,valid(maps.xy));db=mix(-32.,db,valid(maps.zw));
 float source_distance=mix(da,db,f);
 // 小网格只限制部件遮挡；细指和甲缘仍取原画距离场，避免粗轮廓侵蚀。
 // 仅原画外轮廓附近补4像素采样余量，内部肢体切口保持精确遮挡。
 float margin=4.*(1.-smoothstep(2.,7.,source_distance));
 float part_distance=(transfer.g-.5)*64.+margin;
 float edge_distance=layer_masks?min(source_distance,part_distance):source_distance;
 float alpha=smoothstep(-.8,.8,edge_distance);
 if(!layer_masks){
  if(f<.001)alpha=a.a;
  if(f>.999)alpha=b.a;
 }
 float cf=smoothstep(.37,.63,f);
 float weight=a.a*(1.-cf)+b.a*cf;
 vec3 rgb=(a.rgb*a.a*(1.-cf)+b.rgb*b.a*cf)/max(.001,weight);
 if(weight<.025)rgb=(a.rgb*a.a+b.rgb*b.a)/max(.001,a.a+b.a);
 float rim=smoothstep(-2.,0.,edge_distance)*(1.-smoothstep(0.,4.,edge_distance));
 // 头脸、掌面刚性约束已在数值轨中处理，此处只统一环境受光。
 rgb=john_shade(rgb,mix(maps.xy,maps.zw,f),local_pos,world_pos,rim,vec2(-10.));
 rgb*=1.-clamp(body_darken,0.,.85);
 float violet=clamp((rgb.b-rgb.g)*3.,0.,1.);
 rgb+=overload_gain*(vec3(.48,.06,.79)*violet+vec3(1.1,.40,1.5)*rim*.72);
 rgb=mix(rgb,vec3(.96,.90,1.),clamp(contact_flash,0.,.7));
 return vec4(rgb*alpha,alpha);
}
void fragment(){
 // Local projection enlargement, following the actual heel/toe anchor.
 vec2 q=UV-foot_uv;
 float near_foot=exp(-dot(q*vec2(3.1,3.6),q*vec2(3.1,3.6)));
 vec2 projected=foot_uv+q/(1.+foot_perspective*near_foot);
 vec2 shifted=projected-texture(entry_delta,grid_uv(projected)).rg*entry_weight;
 vec4 composite=vec4(0.);
 for(int layer=0;layer<7;layer++){
  if(layer>=active_layers){break;}
  vec4 part=shade_layer(shifted,layer);
  composite=part+composite*(1.-part.a);
 }
 COLOR=composite*presentation_opacity;
}
