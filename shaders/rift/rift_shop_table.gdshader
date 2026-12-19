shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D paint : source_color, filter_linear, repeat_disable;
uniform vec3 light_dir = vec3(0.74, 0.54, 0.41);
uniform float layout_z = 15.115;
uniform bool close_view = false;
// 扩展桌面在原稿边缘渐变为底图，避免透明子视口的直角接缝。
uniform bool expanded_table = false;
uniform float focus : hint_range(0.0, 1.0) = 0.0;
varying vec3 print_uv;
varying vec3 table_normal;
varying vec3 eye;
varying vec2 surface;

void vertex() {
	// 固定布局机位校正透视采样，桌面上的原画毫无拉伸地贴在三维几何上。
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float depth = layout_z - world.z;
	print_uv = vec3(UV * depth, depth);
	table_normal = MODEL_NORMAL_MATRIX * NORMAL;
	eye = CAMERA_POSITION_WORLD - world;
	surface = vec2(COLOR.g, COLOR.a);
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (close_view) {
		// 靠墙的后缘、桌边和固定货架匹配原画。验货区才完整接收移动机位的视差。
		vec4 home = PROJECTION_MATRIX * vec4(world.xy, world.z - layout_z, 1.0);
		vec2 rest = home.xy * (POSITION.w / home.w);
		float across = smoothstep(0.39, 0.66, UV.x) * (1.0 - smoothstep(0.91, 1.0, UV.x));
		float inset = smoothstep(0.0, 0.38, COLOR.g) * (1.0 - smoothstep(0.71, 1.0, COLOR.g));
		POSITION.xy = mix(rest, POSITION.xy, across * inset);
	}
}

void fragment() {
	vec2 coord = print_uv.xy / max(0.01, print_uv.z);
	vec3 paper = texture(paint, coord).rgb;
	vec3 normal = normalize(table_normal);
	vec2 from_lamp = (coord - vec2(0.84, 0.36)) * vec2(2.8, 2.55);
	float pool = exp(-dot(from_lamp, from_lamp));
	float diffuse = abs(dot(normal, light_dir));
	float facing = abs(dot(normal, normalize(light_dir + normalize(eye))));
	float polish = pow(facing, 18.0) * pool * smoothstep(0.45, 0.60, coord.x) * surface.y;
	// 阴面保留木纹和布褶，右侧亮面和前沿倒角承接同一盏暖灯。
	vec3 light = vec3(0.76, 0.78, 0.77) + vec3(0.58, 0.42, 0.27) * pool * (0.58 + 0.42 * diffuse);
	float top = mix(0.72 + diffuse * 0.15, 0.87 + diffuse * 0.19, surface.y);
	vec3 lit = paper * light * top + vec3(0.22, 0.13, 0.047) * polish;
	float contact_edge = mix(1.0, smoothstep(0.0, 0.12, surface.x), surface.y);
	ALBEDO = mix(paper, lit, contact_edge);
	// 近景只接右侧木桌，左边的原货架始终留在布局相机。
	ALPHA = close_view ? smoothstep(0.44, 0.56, SCREEN_UV.x) * smoothstep(0.0, 0.62, focus) : 1.0;
	if (expanded_table) {
		vec2 edge = min(coord, vec2(1.0) - coord);
		ALPHA *= smoothstep(0.0, 0.068, min(edge.x, edge.y));
	}
}
