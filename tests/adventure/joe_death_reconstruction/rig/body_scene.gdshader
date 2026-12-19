shader_type canvas_item;
render_mode unshaded;
#include "res://scripts/character/zombie_boss/joe/phase_two/joe_light.gdshaderinc"
uniform sampler2D pose_a:filter_linear,repeat_disable;
uniform sampler2D pose_b:filter_linear,repeat_disable;
uniform sampler2D regions_a:filter_nearest,repeat_disable;
uniform sampler2D regions_b:filter_nearest,repeat_disable;
uniform sampler2D detach_mask:filter_nearest,repeat_disable;
uniform float blend=0.;
uniform float region=1.;
uniform float heat=0.;
uniform float death_age=-1.;
uniform float opacity=1.;
uniform float handoff_role=0.;
uniform float handoff=0.;
uniform vec2 core=vec2(0.);
uniform vec2 foot=vec2(0.);
uniform bool plain=false;
uniform bool skinned=false;
uniform bool remove_arms=false;
uniform sampler2D skin_pack_0:filter_linear,repeat_disable;
uniform sampler2D skin_pack_1:filter_linear,repeat_disable;
uniform sampler2D skin_pack_2:filter_linear,repeat_disable;
uniform sampler2D skin_pack_3:filter_linear,repeat_disable;
uniform vec4 bone_rows[26];
varying vec2 uv_b;
varying vec2 world;
vec2 skin_point(vec2 point,int index){
 vec3 p=vec3(point,1.);
 vec2 moved=vec2(dot(bone_rows[index*2].xyz,p),dot(bone_rows[index*2+1].xyz,p));
 if(index==7 && moved.y>-.8){moved.x+=(moved.y+.8)*.38;moved.y=-.8;}
 return moved;
}
void vertex(){
 uv_b=CUSTOM0.xy;
 if(skinned){
  vec4 w0=textureLod(skin_pack_0,UV,0.);
  vec4 w1=textureLod(skin_pack_1,UV,0.);
  vec4 w2=textureLod(skin_pack_2,UV,0.);
  vec4 w3=textureLod(skin_pack_3,UV,0.);
  float sum=dot(w0,vec4(1.))+dot(w1,vec4(1.))+dot(w2,vec4(1.))+w3.x;
  vec2 rest=VERTEX;
  VERTEX=vec2(0.);
  for(int i=0;i<13;i++){
   float w=i<4?w0[i]:(i<8?w1[i-4]:(i<12?w2[i-8]:w3.x));
   VERTEX+=skin_point(rest,i)*w/max(sum,.001);
  }
  uv_b=UV;
 }
 world=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;
}
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
// 毁伤纹理固定于源表面，避免世界格点导致逐帧数字噪点。
float char_noise(vec2 p){
 vec2 c=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(hash(c),hash(c+vec2(1.,0.)),f.x),mix(hash(c+vec2(0.,1.)),hash(c+vec2(1.)),f.x),f.y);
}
float region_mask(sampler2D tex,vec2 uv){
	vec2 px=1./vec2(textureSize(tex,0));
	float m=1.-step(.45,abs(texture(tex,uv).r*255.-region));
	m=max(m,1.-step(.45,abs(texture(tex,uv+vec2(px.x,0.)).r*255.-region)));
	m=max(m,1.-step(.45,abs(texture(tex,uv-vec2(px.x,0.)).r*255.-region)));
	m=max(m,1.-step(.45,abs(texture(tex,uv+vec2(0.,px.y)).r*255.-region)));
	return max(m,1.-step(.45,abs(texture(tex,uv-vec2(0.,px.y)).r*255.-region)));
}
void fragment(){
	vec4 a=texture(pose_a,UV),b=texture(pose_b,uv_b);
	float ma=skinned?1.:region_mask(regions_a,UV);
	float mb=skinned?1.:region_mask(regions_b,uv_b);
	a.a*=ma;b.a*=mb;
	if(remove_arms){
	 float id=texture(regions_a,UV).r*255.;
	 float arm=max(step(3.5,id)*(1.-step(7.5,id)),step(9.5,id));a.a*=1.-arm;b.a*=1.-arm;
	}
	vec4 s=mix(vec4(a.rgb*a.a,a.a),vec4(b.rgb*b.a,b.a),blend);
	vec3 rgb=s.rgb/max(.0001,s.a);
	if(!plain)rgb=joe_shade(rgb,world,furnace_skill_gradient(s.a,world));
	float dist=distance(world,core);
	float inner=exp(-pow(dist/22.,2.));
	float rim=exp(-pow((dist-23.)/18.,2.));
	if(!plain){
		rgb+=heat*(vec3(.08,.38,.55)*rim*.28+vec3(.30,.72,1.)*inner*.28);
	}
	if(death_age>=0.){
		vec2 pixel=UV*vec2(textureSize(pose_a,0));
		float rough=char_noise(pixel/13.)*.65+char_noise(pixel/5.)*.35;
		// 硬壳先剥离；残体保持可读，再从破口向外发生连续焦蚀。
		float born=.58+clamp(dist/185.,0.,1.)*.48+rough*.09;
		float age=death_age-born;
		float edge=exp(-pow((age+.008)/.028,2.));
		rgb=mix(rgb,vec3(.10,.085,.105),smoothstep(-.16,.02,age)*.85);
		if(!plain)rgb+=vec3(.29,.65,.86)*edge*.28;
		s.a*=1.-smoothstep(.0,.15,age);
		if(death_age>=.02)s.a*=1.-texture(detach_mask,uv_b).r;
	}
	// 两个连续骨架采用同一世界高度移交面，不全幅交叉淡入。
 float height=clamp((foot.y-world.y)/270.,0.,1.);
 float transfer=smoothstep(height-.16,height+.16,handoff*1.36-.18);
 float takeover=handoff_role>.5?transfer:(handoff_role<-.5?1.-transfer:1.);
 COLOR=vec4(rgb,s.a*opacity*takeover);
}

