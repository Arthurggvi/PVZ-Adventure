// 苍穹公爵身后的吸积场。以实际物体局部中心成环，外缘在任何方向自然散开。
shader_type canvas_item;
render_mode unshaded;

// 同一张云纹提供不同频率的云团、折缝和细颗粒。
uniform sampler2D wind_grain : repeat_enable, filter_linear;
// 演出秒、照度、向内收束、正式指令后的湍流增强。
uniform vec4 flow = vec4(0.0);

void fragment() {
	vec2 plane = (UV - vec2(0.5)) * 2.0; // 光斑面片上以圆心为原点的坐标。
	float radius = length(plane); // 圆心到当前像素的归一化距离。
	float heading = atan(plane.y, plane.x + 0.00001); // 当前像素的绕心角度。
	float time = flow.x; // 只用演出时钟，世界暂停时停在当前形状。
	float swirl = heading + 1.82 * log(max(0.075, radius)) - time * (0.66 + 0.34 * flow.w); // 令云纹沿对数螺线转动。
	float angular_push = swirl - flow.z * radius * 1.7; // 收束时外缘更快向内卷叠。
	vec2 curl = vec2(cos(angular_push), sin(angular_push)); // 为循环云纹构造连续的角向采样。
	// 从大片云团到细颗粒分三层取样。
	float cloud = texture(wind_grain, curl * (0.64 + radius * 0.92) + vec2(0.13 * time, -0.17 * radius)).r;
	float crease = texture(wind_grain, curl.yx * (1.31 + radius * 1.35) + vec2(radius * 2.08, -time * 0.14)).r;
	float grain = texture(wind_grain, curl * (2.31 + radius * 2.10) + vec2(time * 0.10, radius * 2.82)).r;

	float outer = 1.0 - smoothstep(0.62, 0.99, radius + (cloud - 0.50) * 0.162); // 自然散开的外缘。
	float annulus = smoothstep(0.082, 0.24, radius) * outer; // 留出中心的环状气流。
	float pressure = 0.67 + 0.33 * cos(2.0 * swirl - 0.34 * time + crease * 1.23); // 大尺度的螺旋气压带。
	float fields = smoothstep(0.15, 0.89, cloud * 0.62 + crease * 0.37 + pressure * 0.28); // 压力带上的不均匀云密度。
	float seams = pow(0.5 + 0.5 * cos(2.0 * swirl + (crease - 0.5) * 2.1), 3.8); // 螺旋高亮的细折缝。
	float threads = pow(0.5 + 0.5 * cos(radius * 31.0 + 2.0 * swirl + cloud * 2.1), 5.4); // 折缝中更窄的线状结构。
	float embers = seams * threads * smoothstep(0.32, 0.83, grain + cloud * 0.17); // 两种结构相交时才露出细碎光点。
	float core_edge = exp(-pow((radius - 0.133 - 0.012 * sin(heading * 3.0 - time * 3.3)) * 29.0, 2.0)); // 略微起伏的暗核边缘。
	float shadow = (1.0 - smoothstep(0.062, 0.232, radius)) * 0.76; // 围绕角色胸口的暗核。
	float rim = core_edge * (0.39 + 0.61 * smoothstep(-0.62, 0.94, cos(heading * 2.0 + 3.2 * time))); // 沿暗核边缘流动的受光。

	vec3 cool_ink = mix(vec3(0.026, 0.023, 0.060), vec3(0.14, 0.072, 0.153), cloud * cloud); // 云团的深蓝紫底色。
	vec3 hot_ink = mix(vec3(0.50, 0.132, 0.28), vec3(0.98, 0.51, 0.39), smoothstep(0.55, 1.0, seams)); // 暖色只留在明亮折缝。
	vec3 color = mix(cool_ink, hot_ink, embers * 0.70); // 在云团基底上叠加受光结构。
	color = mix(color, vec3(0.89, 0.29, 0.46), rim * 0.83);
	float air = annulus * fields * (0.40 + 0.19 * pressure) + annulus * embers * 0.25; // 暗核外的风层透光比例。
	float opacity = clamp(air + shadow * (1.0 - air) + rim * 0.44, 0.0, 0.86); // 合成暗核和云层，同时保留战场细节。
	COLOR = vec4(color, opacity * flow.y);
}
