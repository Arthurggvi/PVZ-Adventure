shader_type canvas_item;
render_mode unshaded, blend_add;

// 局部坐标下托盘的中心高度与半宽，布局改变才更新。
uniform float plinth_y = 0.78;
uniform float plinth_radius = 0.26;

void fragment() {
	// 装配垫上方的离轴光到达托盘时逐渐展开，入口和远处边界均做羽化。
	float travel = smoothstep(0.13, plinth_y, UV.y);
	float axis = mix(0.43, 0.50, travel);
	float span = mix(0.11, plinth_radius * 1.24, travel);
	float ray = (UV.x - axis) / span;
	float shaft = exp(-ray * ray * 1.9) * smoothstep(0.10, 0.47, UV.y);
	shaft *= 1.0 - smoothstep(plinth_y - 0.015, plinth_y + 0.14, UV.y);

	// 托盘沿椭圆受光，帆布保留底图的褶皱与明暗，不显示发光的光源。
	vec2 pool_coord = (UV - vec2(0.50, plinth_y)) / vec2(plinth_radius, 0.13);
	float pool = exp(-dot(pool_coord, pool_coord) * 1.45);
	vec2 bounce_coord = (UV - vec2(0.50, plinth_y - 0.17)) / vec2(plinth_radius * 1.42, 0.32);
	float bounce = exp(-dot(bounce_coord, bounce_coord) * 1.65);
	// 透出灯下布面颜色；舞台矩形边缘完全衰减。
	float edge = smoothstep(0.0, 0.11, UV.x) * (1.0 - smoothstep(0.89, 1.0, UV.x));
	edge *= 1.0 - smoothstep(0.90, 1.0, UV.y);
	float amount = edge * (0.22 * shaft + 0.245 * pool + 0.145 * bounce);
	COLOR = vec4(COLOR.rgb, COLOR.a * amount);
}
