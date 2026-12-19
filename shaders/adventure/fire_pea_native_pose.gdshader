shader_type canvas_item;
#include "res://shaders/adventure/torchwood_heat.gdshaderinc"
#include "res://shaders/adventure/torchwood_flame_color.gdshaderinc"
uniform sampler2D pose_keys : filter_nearest, repeat_disable;
uniform vec4 shot_state = vec4(0.0,0.0,4.0,0.0);
varying vec4 pose_tint;
uniform vec4 flame_color : source_color = vec4(0.0);
varying vec3 flame_tint;
varying float active_part;
vec4 atlas_region(int i) {
	if (i==0) return vec4(0.0078125,0.015625,0.109375,0.21875);
	if (i==1) return vec4(0.1328125,0.015625,0.08203125,0.0703125);
	if (i==2) return vec4(0.23046875,0.015625,0.0703125,0.1171875);
	if (i==3) return vec4(0.31640625,0.015625,0.2265625,0.3046875);
	if (i==4) return vec4(0.55859375,0.015625,0.1484375,0.296875);
	if (i==5) return vec4(0.72265625,0.015625,0.2265625,0.3046875);
	return vec4(0.0078125,0.3515625,0.2265625,0.3046875);
}
void vertex() {
	int part=int(floor(UV.y*0.5));
	vec2 base=vec2(UV.x,UV.y-float(part)*2.0);
	float phase=shot_state.x;
	int tex_id=0;
	active_part=1.0;
	pose_tint=COLOR;
	flame_tint=vec3(0.0);
	int row=part*3;
	int k=clamp(int(floor(phase*12.0)),0,23);
	if (phase<texelFetch(pose_keys,ivec2(k,row+1),0).z) k=max(0,k-1);
	if (phase>texelFetch(pose_keys,ivec2(k+1,row+1),0).z) k=min(23,k+1);
	vec4 a=texelFetch(pose_keys,ivec2(k,row+1),0);
	vec4 b=texelFetch(pose_keys,ivec2(k+1,row+1),0);
	float f=clamp((phase-a.z)/max(b.z-a.z,0.000001),0.0,1.0);
	vec4 p=mix(texelFetch(pose_keys,ivec2(k,row),0),texelFetch(pose_keys,ivec2(k+1,row),0),f);
	vec2 ang=mix(a.xy,b.xy,f);
	vec4 tint=mix(texelFetch(pose_keys,ivec2(k,row+2),0),texelFetch(pose_keys,ivec2(k+1,row+2),0),f);
	int state=int(round(shot_state.z));
	if (part<3) {
		tex_id=2;
		if ((state&(1<<part))==0) active_part=0.0;
	} else if (part==3) {
		int flame=(state>>3)&3;
		tex_id=flame==0?3:(flame==1?5:6);
	} else {
		tex_id=4;
	}
	vec2 size=atlas_region(tex_id).zw*vec2(256.0,128.0);
	vec2 v=base*size*p.zw;
	VERTEX=p.xy+vec2(-40.0,-39.0)+vec2(cos(ang.x),sin(ang.x))*v.x+vec2(-sin(ang.x+ang.y),cos(ang.x+ang.y))*v.y;
	pose_tint*=tint;
	if (part==3) flame_tint=flame_color.rgb*flame_color.a;
	if (active_part<0.5) VERTEX=vec2(0.0);
	vec4 region=atlas_region(tex_id);
	UV=region.xy+base*region.zw;
}
void fragment() {
	vec4 src=texture(TEXTURE,UV)*pose_tint;
	if (dot(flame_tint,flame_tint)>0.001) {
		COLOR=torchwood_flame_color(src,flame_tint);
	} else {
		COLOR=vec4(src.rgb,src.a*active_part);
	}
	COLOR = torchwood_surface_heat(COLOR, FRAGCOORD.xy, TIME);
}
