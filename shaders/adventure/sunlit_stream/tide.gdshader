// 波次字下方先聚成一条带波纹的墨青水线，退去时只留亮边，开合始终由原生提示的透明度控制。
shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform sampler2D grove : source_color, filter_linear, repeat_disable; // 和水面同步的枝影。
uniform float extent; // 字及两侧镂空纹样所占的像素宽度。
uniform float raised; // 弹出阶段外沿墨色的铺开程度。
uniform float seconds; // 本次预警时钟。
uniform bool last; // 最后一波增加琥珀色。

void fragment() {
	vec2 p = UV*2.-1.; // 中心对齐。
	float along = p.x*extent*.005; // 沿水线的等距位置。
	float r = abs(p.x); // 与侧缘的距离。
	float a = sin(along*8.2-seconds*1.45)*.049+sin(along*3.24+seconds*1.12)*.041; // 外沿大波。
	float b = sin(along*12.7+seconds*2.53)*.026; // 亮线与大波交错。
	float y = abs(p.y+a*r*r*1.5); // 上下侧水线。
	float w = .48-.03*r-.38*pow(r,4.); // 收尖的端部。
	float wash = (1.-smoothstep(.0,.33,y-w))*smoothstep(.0,.24,1.-r); // 侧面渐隐。
	float bright = (1.-smoothstep(.0,.037,abs(y-w-b-a*.52)))*.79; // 金线。
	bright += .53*(1.-smoothstep(.0,.026,abs(y-w+.085+b*2.24)))*smoothstep(.28,.86,r);
	float ink = 1.-smoothstep(.31+raised*.66,.52+raised*.66,r); // 随字幕展开。
	vec3 plane = texture(grove,vec2(UV.x,.42+sin(p.y*2.03+along)*.15+b)).rgb; // 同步余光。
	vec3 lacquer = mix(vec3(.017,.129,.149),vec3(.047,.279,.219),UV.y)+plane*.113; // 层次清透的底色。
	float spark = pow(max(.0,cos(along*2.1-seconds*3.)),12.); // 金边流光。
	vec3 rim = mix(vec3(.963,.844,.546),vec3(1.,.647,.324),last?.61:.0)+spark*.42; // 末波更暖。
	float alpha = max(.92*wash,bright)*(1.-smoothstep(.69,1.,r))*ink; // 刻意不出现一整圈边框。
	COLOR *= vec4(mix(lacquer,rim,bright),alpha);
}
