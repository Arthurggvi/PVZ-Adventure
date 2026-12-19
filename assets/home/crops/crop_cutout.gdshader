shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;

#include "res://shaders/home/cutaway_dither.gdshaderinc"

uniform sampler2D art_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform float coverage : hint_range(0.0, 1.0) = 1.0;

void vertex() {
	// 围绕盆的本地竖轴转向镜头。搬盆、投掷和房间运镜仍使用实际的世界坐标。
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 up = normalize(MODEL_MATRIX[1].xyz);
	vec3 right = cross(up, INV_VIEW_MATRIX[3].xyz - origin);
	right = dot(right, right) > 0.0001 ? normalize(right) : normalize(MODEL_MATRIX[0].xyz);
	vec3 front = cross(right, up);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(right * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(up * length(MODEL_MATRIX[1].xyz), 0.0),
		vec4(front * length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(origin, 1.0)
	);
}

void fragment() {
	vec4 ink = texture(art_texture, UV);
	// 透明边沿、房间切换和盆口均经深度检测，作物画面不使用透明排序。
	if (ink.a < 0.47 || home_dither(FRAGCOORD.xy) >= coverage) {
		discard;
	}
	ALBEDO = ink.rgb;
}
