// 纸、卡芯及金属箔的局部圆柱弯折。单位是工装世界长度，推进距离由真实滚距给出。
shader_type spatial;
render_mode cull_disabled;
uniform vec4 stock : source_color = vec4(.78,.62,.4,1.);
uniform vec4 metal_color : source_color = vec4(.9,.74,.36,1.);
uniform sampler2D design : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
#include "res://scripts/rift/ui/commerce/rift_portrait_patch.gdshaderinc"
uniform bool printed = false;
uniform bool sideways_print = false;
uniform float metal = .0;
uniform float rough = .75;
uniform float length_x = 1.;
uniform float width_y = .5;
uniform float fold_x = 1.;
uniform float radius = .12;
uniform float bend_angle = 0.;
uniform float corner = 0.;
uniform float cut_lo = -.1;
uniform float cut_hi = 1.1;
uniform float ink_front = 1.1;
uniform float wetness = 0.;
varying vec2 sheet_uv;
void vertex() {
	sheet_uv = vec2(VERTEX.x / length_x + .5, .5 - VERTEX.y / width_y);
	float reach = max(0.,VERTEX.x - fold_x);
	float travel = min(reach,abs(bend_angle)*radius);
	float theta = sign(bend_angle)*travel/max(radius,.001);
	float straight = reach-travel;
	if (reach>0. && abs(bend_angle)>.001) {
		VERTEX.x = fold_x + abs(sin(theta))*radius + straight*cos(theta);
		if(abs(theta)>3.14159){ VERTEX.x = fold_x - abs(sin(theta))*radius + straight*cos(theta); }
		VERTEX.z += sign(bend_angle)*radius*(1.-cos(theta))+straight*sin(theta);
		NORMAL = normalize(vec3(NORMAL.x*cos(theta)-NORMAL.z*sin(theta),NORMAL.y,NORMAL.x*sin(theta)+NORMAL.z*cos(theta)));
	}
	float free_edge = smoothstep(.02,1.,sheet_uv.x);
	VERTEX.z += corner*free_edge*free_edge*(.35+.65*sheet_uv.y);
}
void fragment() {
	if(sheet_uv.x<cut_lo || sheet_uv.x>cut_hi){discard;}
	vec2 uv = sideways_print ? vec2(sheet_uv.y,1.-sheet_uv.x) : sheet_uv;
	vec3 print_rgb = rift_portrait_ink(texture(design,uv).rgb,uv);
	float line=1.-smoothstep(ink_front-.012,ink_front,sheet_uv.x);
	float damp=wetness*line*(1.-smoothstep(.015,.20,ink_front-sheet_uv.x));
	float edge=smoothstep(.490,.496,abs(sheet_uv.y-.5));
	float grain=(sin(sheet_uv.y*430.)*.5+.5)*.015;
	ALBEDO=mix(stock.rgb,print_rgb,printed?line:0.)*(1.-grain);
	ALBEDO=mix(ALBEDO,metal_color.rgb,edge*metal*.4);
	METALLIC=metal;
	ROUGHNESS=clamp(rough-damp*.36+grain,.12,1.);
}
