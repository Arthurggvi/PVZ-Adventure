// 被枝叶筛下来的短雨丝。宽度保留约一个像素，方向来自各滴自己的三维切速，落点与涟漪共用。
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/adventure/sunlit_stream/current.gdshaderinc"

varying vec3 shine; // 逆光方向透过枝梢的冷暖变化。
varying float density; // 速度、大小和入画过程共同决定亮度。

void vertex() {
	vec3 p = MODEL_MATRIX[3].xyz; // 从离叶到触水的瞬时世界坐标。
	float energy = clamp(clearing(p),.0,1.); // 阴影里的小雨只反射天空的散射光。
	shine = mix(vec3(.64,.849,.97),vec3(.99,1.,.88),energy);
	shine = mix(shine,vec3(.53,.753,.994),weather.y);
	density = INSTANCE_CUSTOM.r*INSTANCE_CUSTOM.g*(.336+.219*energy);
}

void fragment() {
	float strand = 1.-smoothstep(.03,.98,abs(UV.x*2.-1.)); // 较柔和的两侧。
	float tail = smoothstep(.0,.84,UV.y)*(1.-smoothstep(.86,1.,UV.y)); // 丝尖比拖尾更亮。
	float bead = 1.-smoothstep(.0,.134,abs(UV.y-.868)); // 曝光末端的小亮部。
	ALBEDO = shine;
	ALPHA = density*strand*(tail+bead*.677);
}
