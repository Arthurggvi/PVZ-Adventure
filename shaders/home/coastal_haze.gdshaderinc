// 薄雾主要收住街区以外的树线，屋基在缩远时仍有清楚的接地阴影。
uniform vec3 haze_color : source_color = vec3(0.57, 0.67, 0.69);
uniform float scenery_detail : hint_range(0.0, 1.0) = 1.0;
uniform float far_depth = 65.0;

float coastal_haze(vec3 point, vec3 camera, float view_z) {
	float from_home = length(point.xz);
	float beyond_plot = smoothstep(7.8, 19.0, from_home);
	float low_air = 1.0 - smoothstep(-0.5, 5.2, point.y);
	float view_depth = smoothstep(23.0, 47.0, length(camera - point));
	float street_mist = (0.07 + 0.13 * low_air) * smoothstep(12.0, 35.0, from_home);
	float focus_haze = (1.0 - scenery_detail) * 0.24 * smoothstep(3.8, 19.0, from_home);
	float amount = beyond_plot * (0.45 * view_depth + street_mist) + focus_haze;
	// 地网或视锥首先到达的边缘都提前进入天际色，远裁面不会变成一条接缝。
	float edge = max(smoothstep(38.0, 57.0, from_home), smoothstep(far_depth - 19.0, far_depth - 1.0, view_z));
	return mix(amount, 1.0, edge);
}
