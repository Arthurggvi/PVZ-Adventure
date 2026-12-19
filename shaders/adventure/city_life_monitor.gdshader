// TMC-112 的显示器扫描。只处理这一场自己的镜片，时钟来自行动减速。
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen_texture : hint_screen_texture, filter_linear, repeat_disable;
uniform float strength = 1.0;
uniform float seconds = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV; // 全视口采样，不假设屏幕比例。
	vec2 design = vec2(uv.x * SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, uv.y) * 600.0; // 逻辑像素。
	float gate = smoothstep(0.05, 0.68, seconds) * strength; // 进场和减速自然到期。
	vec2 q = abs(uv - 0.5) * 2.0; // 画心保持干净。
	float edge = smoothstep(0.55, 1.27, length(q * q)); // 角部荧光。
	float x = (seconds - 0.74) / 1.38; // 和像素猫同步由左到右扫过。
	float block = floor(design.y / 11.0); // 同一高度的像素块同向移动。
	float dist = uv.x - x + 0.014 * sin(block * 54.37);
	float scan = (1.0 - smoothstep(0.002, 0.063, abs(dist))) * gate; // 短暂扫描带。
	float delta = max(1.0, floor(1.0 + 5.0 * scan)); // 局部暂停残像，平时保持一比一采样。
	vec2 pixel = (floor(FRAGCOORD.xy / delta) + 0.5) * delta * SCREEN_PIXEL_SIZE;
	vec3 base = textureLod(screen_texture, mix(uv, pixel, scan), 0.0).rgb; // 只读当前帧。
	float line = 0.5 + 0.5 * cos(design.y * 2.0944); // 细扫描线。
	float y = dot(base, vec3(0.21, 0.72, 0.07)); // 保留植物和敌人的辨识度。
	vec3 night = mix(base, vec3(0.07, 0.065, 0.22) + vec3(0.48, 0.80, 0.97) * y, 0.42);
	night *= 1.0 - 0.042 * line - 0.37 * edge;
	vec3 color = mix(base, night, gate);
	color += scan * vec3(0.20, 0.34, 0.35) * (1.0 - 0.65 * line);
	color += vec3(0.08, 0.52, 0.52) * gate * edge * (0.4 + 0.35 * step(0.7, line));
	COLOR = vec4(color, 1.0);
}
