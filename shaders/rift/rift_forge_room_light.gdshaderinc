// 中心光池与低彩边缘共用一套色调，运镜尾帧与工坊背景逐像素一致。
vec3 rift_forge_room_light(vec3 picture, vec2 uv) {
	vec2 oval = (uv - vec2(0.452,0.557)) * vec2(2.29,2.56);
	float table_light = 1.0 - smoothstep(0.24,1.10,length(oval));
	float luma = dot(picture, vec3(0.24,0.66,0.10));
	picture = mix(vec3(luma), picture, 0.71 + 0.29 * table_light);
	picture *= mix(vec3(0.54,0.55,0.59),vec3(1.02,0.97,0.91),table_light);
	return picture + vec3(0.041,0.024,0.011) * table_light * sqrt(luma);
}
