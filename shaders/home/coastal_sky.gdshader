shader_type sky;
render_mode disable_fog;

// 海滨日周期传入的天顶、地平与高云色。
uniform vec3 zenith_color : source_color = vec3(0.37, 0.55, 0.72);
uniform vec3 horizon_color : source_color = vec3(0.66, 0.77, 0.82);
uniform vec3 cloud_color : source_color = vec3(0.91, 0.92, 0.90);
// 光源方向使用世界坐标，夜间只保留天顶的冷色层次。
uniform vec3 light_color : source_color = vec3(1.0, 0.92, 0.78);
uniform vec3 light_direction = vec3(-0.43, 0.68, 0.58);
uniform float night_amount : hint_range(0.0, 1.0) = 0.0;

// 同一网格角点在各视角固定，天空绕行时云形不会滑动。
float cloud_hash(vec2 corner) {
	vec3 folded = fract(corner.xyx * vec3(0.1031, 0.1137, 0.1379));
	folded += dot(folded, folded.yzx + 19.19);
	return fract((folded.x + folded.y) * folded.z);
}

float cloud_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 weight = fract(point);
	weight *= weight * (3.0 - 2.0 * weight);
	float lower = mix(cloud_hash(cell), cloud_hash(cell + vec2(1.0, 0.0)), weight.x);
	float upper = mix(cloud_hash(cell + vec2(0.0, 1.0)), cloud_hash(cell + vec2(1.0, 1.0)), weight.x);
	return mix(lower, upper, weight.y);
}

// 将观察射线投到高空云层，两个尺度的长条顺同一风向交叠。
float cirrus_coverage(vec3 ray) {
	vec2 plane = ray.xz / (max(ray.y, 0.0) + 0.28);
	float along_wind = dot(plane, vec2(0.88, 0.48));
	float across_wind = dot(plane, vec2(-0.48, 0.88));
	vec2 cloud_plane = vec2(along_wind, across_wind + 0.13 * along_wind * along_wind);
	float broad = cloud_noise(cloud_plane * vec2(1.52, 5.1) + vec2(3.7, 8.2));
	float wisps = cloud_noise(cloud_plane * vec2(3.8, 13.1) + vec2(-5.4, 4.9));
	float layered = smoothstep(0.47, 0.79, broad * 0.76 + wisps * 0.24);
	// 轻云在地平线前逐渐融入纯雾色，天顶保留较干净的颜色。
	return layered * smoothstep(0.022, 0.130, ray.y) * (1.0 - smoothstep(0.76, 0.98, ray.y));
}

void sky() {
	float elevation = max(EYEDIR.y, 0.0);
	// 平面以下和地平线附近沿用街区边缘的雾色。
	float gradient = 1.0 - exp(-3.1 * max(elevation - 0.016, 0.0));
	vec3 sky_color = mix(horizon_color, zenith_color, gradient);
	COLOR = sky_color;

	// 背景静止在世界方位，辐照贴图只需使用同色的全天梯度。
	if (!AT_CUBEMAP_PASS && elevation > 0.022) {
		float cloud = cirrus_coverage(EYEDIR) * mix(0.38, 0.21, night_amount);
		vec3 toward_light = normalize(light_direction);
		float toward_disk = max(dot(EYEDIR, toward_light), 0.0);
		float day_light = (1.0 - smoothstep(0.43, 0.94, night_amount))
			* smoothstep(0.045, 0.14, toward_light.y) * smoothstep(0.04, 0.14, elevation);
		float aura = 0.067 * pow(toward_disk, 92.0);
		float disk = 0.22 * smoothstep(0.99981, 0.99994, toward_disk);
		COLOR = mix(sky_color, cloud_color, cloud) + light_color * day_light * (aura + disk) * (1.0 - cloud);
	}
}
