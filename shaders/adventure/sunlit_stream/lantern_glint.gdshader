// 在亮点镜像附近的一小块实际波面上求半角，波峰会把倒影拆成断开的细点。
shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never,shadows_disabled,fog_disabled;
#include "res://shaders/adventure/sunlit_stream/current.gdshaderinc"
varying vec4 emitter; // 发光点世界 XYZ 与亮度。
varying vec3 section; // 接收微光的实际水面。
varying vec2 incline; // 同一长波的斜率。

void vertex() {
	emitter = INSTANCE_CUSTOM;
	section = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	vec2 move; // 水平波动量。
	vec3 wave = river(section.xz,move); // 与可见的水面使用相同的波相。
	section += vec3(move.x,wave.z,move.y);
	incline = wave.xy;
	POSITION = PROJECTION_MATRIX*VIEW_MATRIX*vec4(section,1.);
}
void fragment() {
	vec3 to_light = emitter.xyz-section; // 从水面指向发光器。
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD-section); // 接收水光的方向。
	vec3 half_vec = normalize(normalize(to_light)+to_eye); // 完全镜面反射所需的法线。
	vec2 slope = incline+wind_slope(section.xz)*vec2(.127,.167)+ripples(section.xz).xy; // 拨水时抖开倒影。
	vec2 err = half_vec.xz+slope; // 水面这一点的角度偏离。
	float d = dot(err,err); // 角距平方。
	float footprint = min(.018,dot(fwidth(err),fwidth(err))*.048); // 细小亮点随像素足迹展宽。
	float k = .0034/(.0034+d+footprint); // 仅保留接近镜面方向的碎光。
	float edge = 1.-smoothstep(.26,.487,length(UV-.5)); // 小平面的边缘柔和收住。
	float power = (1.62*k*k+.26*k+.027*exp(-6.*d))/(1.+dot(to_light,to_light)*2.6); // 离水越近，亮痕越短越亮。
	ALBEDO = vec3(1.,.771,.244);
	ALPHA = min(1.,power)*edge*emitter.w;
}
