// 豆娘细长的分节腹部、复眼和金属胸板，近叶时与下方叶片共享波高。
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/adventure/sunlit_stream/current.gdshaderinc"

varying float sky; // 当前飞行高度的树隙光。
varying vec3 point; // 旋转后的表面点。
varying float part; // 甲、眼、足。

void vertex(){
	vec2 push; // 同一波峰的水平推进。
	vec2 contact = INSTANCE_CUSTOM.xy; // 停栖或点水的水平中心。
	vec3 wave = river(contact,push); // 脚下水面的高程。
	point = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	point.y += wave.z*INSTANCE_CUSTOM.z;
	sky = clearing(point);
	part = UV2.x;
	POSITION = PROJECTION_MATRIX*VIEW_MATRIX*vec4(point,1.);
}

void fragment(){
	vec3 n = normalize(NORMAL); // 局部切面。
	float face = abs(dot(n,VIEW)); // 甲壳的正面朝向。
	float spec = pow(abs(dot(n,normalize(vec3(-.29,.64,.72)))),29.); // 复眼和节间反亮的太阳。
	vec3 tint = COLOR.rgb*(.51+.65*sky+.25*face); // 蓝黑环纹。
	if (part<.5) {
		tint += vec3(.014,.44,.32)*(1.-face)*(.52+sky);
		tint += vec3(.49,.88,1.)*spec;
	} else if (part<1.5) {
		tint *= .49+.53*smoothstep(.14,.79,UV.y);
		tint += vec3(.92,.93,.65)*spec*1.53;
	}
	ALBEDO = skylight(tint,sky);
}
