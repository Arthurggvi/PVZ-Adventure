shader_type canvas_item;
render_mode unshaded;

// 离开实景后延续同一块海图水域，再升高到正式俯瞰机位。
uniform sampler2D chart_art : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D harbor_edge : filter_linear, repeat_disable;
uniform vec4 chart_frame;
uniform vec4 sheet_frame;
uniform vec4 town_frame;
uniform vec2 viewport_ratio = vec2(1.78, 1.0);
uniform vec4 matte : source_color;
uniform float travel;
uniform float deck_light;

float rect_distance(vec2 point, vec4 frame) {
	vec2 offset = min(point - frame.xy, frame.xy + frame.zw - point);
	return min(offset.x * viewport_ratio.x, offset.y);
}

void fragment() {
	vec2 texel = max(fwidth(UV), vec2(0.00001));
	float pixel = max(texel.x * viewport_ratio.x, texel.y);
	float coverage = smoothstep(-pixel, pixel, rect_distance(UV, sheet_frame));
	float from_town = UV.x - town_frame.x - town_frame.z;
	if (travel <= 0.51) {
		// 实景随镜头离开，只在它的最后两列像素处连接外海。
		coverage *= smoothstep(-texel.x * 1.3, texel.x * 0.7, from_town);
	}
	if (coverage <= 0.0) {
		discard;
	}

	vec2 ink_uv = (UV - chart_frame.xy) / chart_frame.zw;
	float raise = smoothstep(0.51, 0.87, travel);
	// 近水处略有水纹折射，海图和岸线接稳时恢复原采样。
	float ripple = (1.0 - raise) * sin(ink_uv.y * 140.0 + ink_uv.x * 50.0);
	ink_uv.x += ripple * 0.0019;
	vec2 in_chart = min(ink_uv, 1.0 - ink_uv) * chart_frame.zw * viewport_ratio;
	float edge = min(in_chart.x, in_chart.y);
	float inside = smoothstep(-pixel * 0.7, pixel * 0.7, edge);
	vec3 ink = texture(chart_art, clamp(ink_uv, 0.0, 1.0)).rgb;
	vec3 color = mix(matte.rgb, ink, inside);

	float shore = 1.0 - smoothstep(0.0, 0.14, from_town);
	float light = 1.0 - smoothstep(0.46, 0.69, travel);
	if (light > 0.0 && inside > 0.0) {
		// 外海的明暗延续真实画面边缘，远处保留原画的水纹。
		float row = (UV.y - town_frame.y) / town_frame.w;
		vec3 local_sea = texture(harbor_edge, vec2(0.999, clamp(row, 0.0, 1.0))).rgb;
		vec3 neutral = vec3(0.062, 0.215, 0.313) + vec3(0.153, 0.309, 0.405) * deck_light;
		float sky = (1.0 - smoothstep(0.132, 0.147, row)) * (1.0 - smoothstep(0.33, 0.47, travel));
		vec3 offset = (ink - vec3(0.038, 0.212, 0.247)) * mix(0.38, 0.82, 1.0 - shore) * (1.0 - sky);
		vec3 reflection = mix(neutral, local_sea, max(shore * (1.0 - smoothstep(0.39, 0.53, travel)), sky));
		color = mix(color, reflection + offset, light);
	}
	float rim = 1.0 - smoothstep(0.15, 1.2, abs(edge) / pixel);
	color = mix(color, vec3(0.73, 0.63, 0.42), rim * raise * 0.38 * inside);
	COLOR = vec4(color, coverage);
}
