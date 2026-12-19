#include "res://scripts/character/zombie_boss/joe/phase_two/emergency_light.gdshaderinc"
// 原画明暗作为材质细节：暖炉环境参与底色，银蓝供能与方向反光独立计算。
#include "res://shaders/adventure/wonderland/furnace_skill_lights.gdshaderinc"
uniform float clock = 0.;
uniform float energy = .08;
uniform float strain = 0.;
uniform vec4 light_sources[4];
uniform int light_count = 0;
uniform vec2 body_feet;
uniform float body_world_height = 270.;
uniform sampler2D furnace_disk : filter_linear, repeat_disable;
uniform bool has_furnace = false;

// 软压高光保留原画暗线；只压接收面的反射，外部爆闪与体积辉光保持原强度。
vec3 joe_reflect(vec3 base, vec3 light){
 vec3 room=max(vec3(0.),vec3(1.)-base);
 return base+room*(vec3(1.)-exp(-max(light,vec3(0.))/max(vec3(.035),room)));
}
vec3 joe_shade(vec3 rgb, vec2 world, vec2 alpha_gradient){
 float luminance=dot(rgb,vec3(.21,.72,.07));
 float cyan=smoothstep(.02,.21,min(rgb.g,rgb.b)-rgb.r*.93);
 cyan*=smoothstep(.22,.58,max(rgb.g,rgb.b));
 float height=clamp((body_feet.y-world.y)/max(1.,body_world_height),0.,1.);
 float rim=clamp(length(alpha_gradient)*2.4,0.,1.);
 vec2 side=vec2(clamp((world.x-body_feet.x+body_world_height*.045)/(body_world_height*.24),-.9,.9)*.72,(.48-height)*.38);
 vec2 edge=-alpha_gradient/max(.0001,length(alpha_gradient));
 vec3 normal=normalize(vec3(mix(side,edge*.94,rim),mix(.8,.36,rim)));
 vec3 base=rgb;
 if(has_furnace){
  vec3 disk=texture(furnace_disk,clamp((world+vec2(200.,0.))/vec2(1500.,750.),0.,1.)).rgb;
  float heat=clamp(dot(disk,vec3(.62,.30,.08)),0.,1.);
  float bounce=(.09+.13*heat)*pow(1.-height,.8);
  vec3 ambient=vec3(.83,.73,.67)+vec3(.42,.26,.08)*heat*.13;
  // 衣料高光不再自带冷白曝光；地面反照由鞋底向上自然衰减。
  vec3 albedo=mix(rgb,vec3(luminance),.09*(1.-cyan));
  base=albedo*min(vec3(.96),ambient+vec3(1.,.57,.22)*bounce);
 }
 if(em_active>.001)base=em_actor_material(base,rgb,world,normal,.85,rim);
 vec3 light=vec3(0.);
 float gloss=pow(luminance,1.4);
 for(int i=0;i<4;i++){
  if(i>=light_count)break;
  vec2 delta=light_sources[i].xy-world;
  float radius=max(1.,light_sources[i].z);
  float gain=exp(-dot(delta,delta)/(radius*radius))*light_sources[i].w;
  vec3 direction=normalize(vec3(delta,radius*.22));
  float facing=max(0.,dot(normal,direction));
  float diffuse=.18+.82*facing;
  vec3 half_vector=normalize(direction+vec3(0.,0.,1.));
  float specular=pow(max(0.,dot(normal,half_vector)),12.);
  // 深色缝隙与原画明暗一起受光，金属边缘独立接住局部白芯。
  light+=vec3(.25,.7,1.)*gain*rgb*(.25+.56*diffuse);
  light+=vec3(.57,.83,1.)*gain*(.11*specular+.26*rim*facing)*gloss;
 }
 // 接收池排除了自己的owner；只补另一名Boss的真实来光，不叠加第二份自发光。
 vec3 foreign_diffuse; vec3 foreign_specular;
 furnace_skill_surface(world,normal,.68,foreign_diffuse,foreign_specular);
 light+=rgb*foreign_diffuse*.62+foreign_specular*gloss*(.13+.22*rim);
 float pulse=.78+.22*sin(clock*12.-world.y*.065+world.x*.025);
 float metal=smoothstep(.08,.37,luminance)*(1.-smoothstep(.62,.94,luminance));
 light+=vec3(.15,.71,1.)*cyan*energy*(.6+.4*pulse);
 light+=vec3(.045,.20,.34)*metal*energy*(.42+.36*pulse+.45*rim);
 return joe_reflect(base,light);
}
