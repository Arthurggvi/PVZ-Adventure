shader_type canvas_item;
render_mode unshaded;

// 各个楼屏采样同一张较早的机载录像纹理，内容不含楼屏自身与HUD。
uniform sampler2D air_frame : filter_linear, repeat_disable;
// 包装画布的本地尺寸，结合真实挂点缩放求出各楼屏的宽高比。
uniform vec2 panel_design_size = vec2(512.0, 288.0);
// 本材质是否位于街角侧面；所有侧面只延续源节目靠右的一段。
uniform bool folded_face = false;
// 本块楼屏可见面的真实宽高比，独立于相邻楼屏。
varying float panel_aspect;

void vertex() {
	// 方向向量忽略平移，只取真实模型对应楼屏的缩放。
	vec2 width = (MODEL_MATRIX * vec4(panel_design_size.x, 0.0, 0.0, 0.0)).xy;
	vec2 height = (MODEL_MATRIX * vec4(0.0, panel_design_size.y, 0.0, 0.0)).xy;
	panel_aspect = max(length(width), 0.001) / max(length(height), 0.001);
}

void fragment() {
	// 机载节目的16:9内容完整入画，超宽灯箱两端为暗色LED基底。
	const float film_aspect = 16.0 / 9.0;
	vec2 fit = min(vec2(1.0), vec2(film_aspect / panel_aspect, panel_aspect / film_aspect));
	vec2 frame_uv = folded_face ? UV : (UV - 0.5) / fit + 0.5;
	if (any(lessThan(frame_uv, vec2(0.0))) || any(greaterThan(frame_uv, vec2(1.0)))) {
		COLOR = vec4(0.019, 0.012, 0.031, 1.0);
	} else {
		// 预留节目右侧14%绕过墙角；两面纵向裁去相同的7%安全边，正面人物维持原比例。
		vec2 source_uv = vec2(folded_face ? mix(0.86, 1.0, frame_uv.x) : frame_uv.x * 0.86, 0.07 + frame_uv.y * 0.86);
		// 暗部略提、保留鲜明的豌豆与角色轮廓；微弱的LED纹理不闪场。
		vec3 film = texture(air_frame, source_uv).rgb;
		float phosphor = 0.975 + 0.025 * cos(frame_uv.y * 565.4867);
		// 从侧面观看LED的可见发光面积降低，转折缝足够清楚，外边沿保留反光轮廓。
		vec3 face_light = folded_face ? mix(vec3(0.71, 0.74, 0.78), vec3(0.45, 0.52, 0.62), frame_uv.x) : vec3(1.0);
		COLOR = vec4(clamp(pow(max(film, vec3(0.0)), vec3(0.89)) * phosphor * face_light, vec3(0.0), vec3(1.0)), 1.0);
	}
}
