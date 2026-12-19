// 房间静态反射场：暖色长窗、冷色边窗与深色下半球。
shader_type sky;
uniform bool forge_reflections = false;

void sky() {
	vec3 d = EYEDIR;
	float warm = (1.0-smoothstep(0.0, 0.22, abs(d.y - 0.54))) * (1.0-smoothstep(0.52, 0.78, abs(d.x + 0.32))) * smoothstep(0.16, 0.69, d.z);
	float rim = (1.0-smoothstep(0.015, 0.08, abs(d.x - 0.76))) * (1.0-smoothstep(0.25, 0.62, abs(d.y - 0.12))) * smoothstep(0.0, 0.4, d.z);
	vec3 room = mix(vec3(0.025,0.018,0.016), vec3(0.19,0.17,0.145), smoothstep(-0.70, 0.75, d.y));
	// 原灯板是固定且无动态倒影的窗光，在方向场中保留暖窗、冷侧窗和低处回光。
	if (forge_reflections) {
		room += vec3(0.065, 0.044, 0.026) * smoothstep(0.05, 0.75, -d.y);
		warm *= 1.14;
		rim *= 1.10;
	}
	COLOR = room + vec3(2.45, 1.72, 0.88)*warm + vec3(0.91, 1.39, 1.8)*rim;
}
