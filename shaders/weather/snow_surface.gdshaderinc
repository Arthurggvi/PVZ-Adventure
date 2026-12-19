// 数据贴图覆盖完整绘制矩形。与 Sprite2D 的图集 UV 分开，保留原有透明度。
uniform bool snow_surface_enabled = false;
uniform sampler2D snow_state : hint_default_black, filter_linear, repeat_disable;
uniform vec4 snow_ground_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec3 snow_heat_clip = vec3(0.0, 0.0, 4.0); // UV 到战区右界的距离投影。
uniform vec4 snow_ambient : source_color = vec4(0.55, 0.66, 0.65, 0.0);
varying vec2 snow_surface_uv;

// 顶点处归一化实际绘制坐标，片元不依赖视口或镜头位置。
vec2 snow_surface_vertex(vec2 vertex) {
	return (vertex - snow_ground_rect.xy) / snow_ground_rect.zw;
}

// 共用冻土地表合成。各关卡提供自己的地形混合权重，绘制轮廓由各自地板材质处理。
vec3 snow_surface_color(vec3 ground, float brightness, float surface_mask) {
	if (!snow_surface_enabled || surface_mask <= 0.0 || brightness <= 0.22) {
		return ground;
	}
	vec2 state = texture(snow_state, snow_surface_uv).rg; // 松雪厚度和受热潮湿。
	float land = smoothstep(0.22, 0.57, brightness); // 亮地表比裸岩更容易显雪。
	float drift = 0.86 + 0.10 * sin(snow_surface_uv.x * 41.0 - snow_surface_uv.y * 18.0); // 固定风积倾向。
	vec3 snow = mix(ground, vec3(0.77, 0.82, 0.88), state.r * land * drift * 0.36); // 松雪在原图上的浅色。
	float battle = smoothstep(0.0, 3.0, snow_heat_clip.z - dot(snow_heat_clip.xy, snow_surface_uv)); // 战区外缘的潮湿暗色淡出。
	snow = mix(snow, snow * vec3(0.57, 0.69, 0.82), state.g * 0.19 * battle * land);
	float ambient = min(snow_ambient.a, 1.0) * land * (0.014 + (1.0 - state.r) * 0.019); // 低频天空乘色。
	snow = mix(snow, snow * (0.62 + snow_ambient.rgb * 0.55), ambient);
	return mix(ground, snow, surface_mask * 0.94);
}
