// 原始火舌和网格裁片共用一次分支色阶映射，透明度来自原画。
vec4 torchwood_flame_color(vec4 src, vec3 tint) {
	float energy = max(src.r, max(src.g, src.b));
	float hot = clamp(src.g * 0.72 + src.b * 0.45, 0.0, 1.0);
	vec3 cool_edge = tint * (0.45 + energy * 0.32);
	vec3 core = mix(cool_edge, tint * 1.12, smoothstep(0.20, 0.75, hot));
	core = mix(core, vec3(1.0, 0.97, 0.85), smoothstep(0.70, 1.0, hot) * 0.85);
	return vec4(core, src.a);
}
