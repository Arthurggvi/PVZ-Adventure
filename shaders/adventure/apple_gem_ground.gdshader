// 普通地表的逐灯材质。保持原画和透明度，只有 PointLight2D 照到的地面参与光照计算。
shader_type canvas_item;

void light() {
	float level = dot(COLOR.rgb, vec3(0.25, 0.60, 0.15)); // 由同一张地表的明度变化估算草叶和砖缝的起伏。
	vec3 surface = normalize(vec3(-dFdx(level), -dFdy(level), 0.19)); // 屏幕空间的局部法线。
	float incidence = max(0.0, dot(surface, LIGHT_DIRECTION)); // 掠射时亮面缩窄。
	vec3 halfway = normalize(vec3(0.0, 0.0, 1.0) + LIGHT_DIRECTION); // 视线与实际入射光的半角。
	float sheen = pow(max(0.0, dot(surface, halfway)), 12.0); // 粗糙表面的宽反射峰。
	vec3 albedo = mix(COLOR.rgb, vec3(level), 0.22); // 漫反射保留草叶底色。
	vec3 diffuse = albedo * (0.27 + 0.54 * incidence) * (1.0 - 0.62 * level); // 给原画中已有的日光留出余量。
	float specular = (0.045 + 0.10 * sheen) * incidence; // 反射光保留矿物的光谱。
	LIGHT = vec4((diffuse + specular) * LIGHT_COLOR.rgb * LIGHT_ENERGY, LIGHT_COLOR.a);
}
