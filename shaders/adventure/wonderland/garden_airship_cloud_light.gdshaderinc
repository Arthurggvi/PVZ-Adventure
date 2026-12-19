// 同一头顶云的战场投影。XY 为影心，Z 为按云体浓度加权的暗度，W 为水平半宽。
uniform vec4 passing_cloud = vec4(0.0);
// 局内共享的二阶段局部光场。船体和平台只接收弱反光。
uniform sampler2D light_field : filter_linear, repeat_disable;
uniform bool light_field_active = false;

// 和局内角色环境色取样使用同一椭圆、渐变和色值。
vec3 airship_cloud_light(vec2 point) {
	if (passing_cloud.z <= 0.001) {
		return vec3(1.0);
	}
	vec2 relative = (point - passing_cloud.xy) / vec2(max(passing_cloud.w, 1.0), 353.0);
	float mask = (1.0 - smoothstep(0.20, 1.0, dot(relative, relative))) * passing_cloud.z;
	return mix(vec3(1.0), vec3(0.73, 0.79, 0.87), mask);
}

// 保留金属和木纹本身的对比，暖光从底缘反射并受各面亮度限制。
vec3 airship_crimson_bounce(vec3 paint, vec2 screen_uv, float weight) {
	if (!light_field_active) {
		return paint;
	}
	vec3 field = texture(light_field, screen_uv).rgb; // 直射、散射、余辉均为归一化的光能。
	float warmth = min(1.0, field.g * 0.88 + field.b * 0.62 + field.r * 0.13) * weight; // 反光主要由散射支撑。
	return paint + (vec3(1.0) - paint) * (paint * vec3(1.08, 0.43, 0.16)) * warmth;
}
