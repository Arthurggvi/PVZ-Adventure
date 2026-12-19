// 返回切角内侧的像素距离，单位与传入的界面坐标一致。
float boss_chamfer(vec2 point, vec2 origin, vec2 extent, float corner) {
	vec2 side = min(point - origin, origin + extent - point);
	return min(min(side.x, side.y), (side.x + side.y - corner) * 0.7071068);
}

float boss_coverage(float distance, float antialias) {
	return smoothstep(-antialias, antialias, distance);
}

vec3 boss_brass(float height) {
	vec3 shaded = mix(vec3(0.25, 0.15, 0.12), vec3(0.63, 0.42, 0.26), height);
	return mix(shaded, vec3(0.93, 0.73, 0.48), smoothstep(0.56, 1.0, height));
}

vec3 boss_phase_ink(vec3 accent, float phase) {
	return mix(accent, mix(vec3(0.95, 0.30, 0.19), accent, 0.18), phase);
}
