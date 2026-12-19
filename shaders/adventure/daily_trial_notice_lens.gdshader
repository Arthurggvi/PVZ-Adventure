shader_type canvas_item;
render_mode unshaded;

// 城镇母图、高清印版及来源结束时保留的一帧。
uniform sampler2D harbor : filter_linear, repeat_disable;
uniform sampler2D broadside : source_color, filter_linear, repeat_disable;
uniform sampler2D source_frame : filter_linear, repeat_disable;
uniform sampler2D poster : source_color, filter_linear, repeat_disable;
uniform sampler2D poster_side : filter_linear, repeat_disable;
uniform sampler2D poster_edge : filter_linear, repeat_disable;
uniform bool opening = true;
// 屏幕到插画、插画到城镇视口的同一组透视投影。
uniform mat3 view_to_print;
uniform mat3 print_to_town;
uniform vec4 town_extent;
uniform vec4 artwork_window;
uniform vec4 artwork_sample = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec3 paper_light = vec3(0.51, 0.56, 0.58);
uniform float travel = 0.0;

vec2 project(mat3 transform, vec2 point) {
	vec3 ray = transform * vec3(point, 1.0);
	return ray.xy / ray.z;
}

float inside_range(vec2 point) {
	vec2 hit = step(vec2(0.0), point) * step(point, vec2(1.0));
	return hit.x * hit.y;
}

float ink_grain(vec2 at) {
	return fract(sin(dot(floor(at), vec2(29.71,122.3))) * 43758.54);
}

float ink_pool(vec2 at) {
	vec2 cell = floor(at);
	vec2 fractional = fract(at);
	vec2 fade = fractional * fractional * (3.0 - 2.0 * fractional);
	return mix(mix(ink_grain(cell), ink_grain(cell + vec2(1.0, 0.0)), fade.x),
		mix(ink_grain(cell + vec2(0.0, 1.0)), ink_grain(cell + vec2(1.0, 1.0)), fade.x), fade.y);
}

vec3 rivet(vec3 paper, vec2 uv, vec2 center, vec3 light) {
	vec2 at = (uv - center) * vec2(1.0, 0.77);
	float edge = length(at);
	float contact = 1.0 - smoothstep(0.012, 0.020, length(at - vec2(0.001, 0.004)));
	float metal = 1.0 - smoothstep(0.0120, 0.0140, edge);
	float glint = exp(-length(at + vec2(0.004, 0.005)) * 172.0);
	vec3 brass = (mix(vec3(0.18, 0.105, 0.056), vec3(0.63, 0.43, 0.23),
		(1.0 - smoothstep(0.004, 0.013, edge)) * 0.77) + glint * 0.47) * light;
	return mix(paper * (1.0 - contact * 0.29), brass, metal);
}

vec3 print_surround(vec2 ink_uv) {
	vec2 board_uv = artwork_window.xy + ink_uv * artwork_window.zw;
	float focus = smoothstep(0.23, 0.82, travel);
	if (inside_range(board_uv) > 0.5) {
		vec3 light = mix(paper_light, vec3(0.83, 0.78, 0.68), 0.34 * focus);
		vec3 paper = texture(broadside, board_uv).rgb * light;
		vec2 corner = vec2(board_uv.x < 0.5 ? 0.057 : 0.948, board_uv.y < 0.5 ? 0.075 : 0.945);
		return length(board_uv - corner) < 0.043 ? rivet(paper, board_uv, corner, light) : paper;
	}
	vec2 town_uv = project(print_to_town, ink_uv);
	vec2 world_uv = (town_uv - town_extent.xy) / town_extent.zw;
	vec3 color = texture(harbor, world_uv).rgb;
	// 失焦限定在远离纸边的街景，双线性采样合并对角两侧的邻域。
	float paper_distance = max(max(-board_uv.x, board_uv.x - 1.0), max(-board_uv.y, board_uv.y - 1.0));
	float blur = focus * smoothstep(0.006, 0.076, paper_distance);
	if (blur > 0.03) {
		vec2 lens = vec2(1.4, 1.4) * blur / vec2(textureSize(harbor, 0));
		color = color * 0.44 + (texture(harbor, world_uv + lens).rgb
			+ texture(harbor, world_uv - lens).rgb) * 0.28;
	}
	return color;
}

vec3 print_art(vec2 ink_uv, float wet) {
	vec3 color = texture(poster, artwork_sample.xy + ink_uv * artwork_sample.zw).rgb;
	vec4 side_shade = texture(poster_side, vec2(ink_uv.x, 0.5));
	vec4 edge_shade = texture(poster_edge, vec2(0.5, ink_uv.y));
	color = mix(color, side_shade.rgb, side_shade.a);
	color = mix(color, edge_shade.rgb, edge_shade.a);
	if (travel < 0.85) {
		// 近处仍有纸底套色，穿过画框才还原原画色调。
		float printed = 1.0 - smoothstep(0.55, 0.85, travel);
		float hatch = 0.5 + 0.5 * sin(ink_uv.x * 620.0 + ink_uv.y * 830.0);
		vec3 ink_matte = color * vec3(0.79, 0.84, 0.92) * (0.95 + 0.05 * hatch);
		color = mix(color, ink_matte, printed) + vec3(0.16, 0.105, 0.047) * wet * 0.24;
	}
	return color;
}

void fragment() {
	vec2 ink_uv = project(view_to_print, UV);
	vec2 texel = max(fwidth(ink_uv), vec2(0.00001));
	vec2 bounds = min(ink_uv, 1.0 - ink_uv) / texel;
	// 受影响的印框只保留约两个屏幕像素，加大画幅时也不会扩大遮瑕面积。
	float ink_show = smoothstep(-0.55, 1.45, min(bounds.x, bounds.y));
	float wet = 0.0;
	if (travel < 0.675 && ink_show > 0.0) {
		float fibres = ink_grain(ink_uv * vec2(570.0, 395.0));
		float pools = ink_pool(ink_uv * 8.5) * 0.17 + ink_pool(ink_uv * 25.0) * 0.052;
		float impression = length((ink_uv - vec2(0.32, 0.22)) * vec2(0.79, 0.92)) + pools + fibres * 0.026;
		float spread = smoothstep(0.35, 0.675, travel) * 1.20 - impression;
		float band = clamp(max(texel.x, texel.y) * 0.80, 0.001, 0.014);
		ink_show *= smoothstep(-band, band, spread);
		wet = 1.0 - smoothstep(0.0, 0.019, spread);
	}
	vec3 color;
	if (opening && travel < 0.001) {
		color = texture(source_frame, UV).rgb;
	} else {
		color = vec3(0.0);
		if (ink_show < 1.0) {
			color = print_surround(ink_uv);
		}
		if (ink_show > 0.0) {
			vec3 art = !opening && travel >= 0.86 ? texture(source_frame, ink_uv).rgb : print_art(ink_uv, wet);
			color = mix(color, art, ink_show);
		}
	}
	COLOR = vec4(color, 1.0);
}
