shader_type canvas_item;
render_mode unshaded;

// 同一地面矩形的实际世界尺寸。
uniform vec2 road_size = vec2(2021.333, 558.0);
// 公路累计行程，事件切换不允许重设。
uniform float travel = 0.0;

void fragment() {
	// 同一轻俯视地面：近处纹理与标线略大，远处压缩。
	float depth = clamp(UV.y, 0.0, 1.0);
	float projection = mix(0.48, 1.14, depth);
	float plane_x = (UV.x - 0.5) * road_size.x / projection - travel;
	// 同一个地面单应变换的逆映射；横纵纹理同时服从透视。
	float depth_normalizer = 1.0 / 0.48 - 1.0 / 1.14;
	float plane_y = road_size.y * (1.0 / 0.48 - 1.0 / projection) / depth_normalizer;
	vec2 material_uv = vec2(plane_x / 560.0, plane_y / 330.0);
	vec3 asphalt = texture(TEXTURE, material_uv).rgb * vec3(0.91, 0.98, 1.05);
	// 稳定车道属于同一平面，不把烘焙标线再叠一套不同速度。
	float stripe = 0.0;
	float lane_spacing = road_size.y / 6.0;
	float line_aa = max(fwidth(plane_y), 0.6);
	for (int lane = 1; lane < 6; lane++) {
		float lane_distance = abs(plane_y - float(lane) * lane_spacing);
		stripe += 1.0 - smoothstep(1.8 - line_aa, 1.8 + line_aa, lane_distance);
	}
	float dash_phase = mod(plane_x, 242.0);
	float dash = smoothstep(1.0, 4.0, dash_phase) * (1.0 - smoothstep(86.0, 90.0, dash_phase));
	float wear = 0.72 + 0.28 * texture(TEXTURE, material_uv * 2.9).r;
	asphalt = mix(asphalt, vec3(0.45, 0.49, 0.52), clamp(stripe * dash * wear * 0.48, 0.0, 0.48));
	COLOR = vec4(asphalt, 1.0);
}
