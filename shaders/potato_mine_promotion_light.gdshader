// 分别给灰色灯罩和原红色闪光着色，透明度和亮灭节奏仍来自原分件。
shader_type canvas_item;

// 当前转职的暗部、主体和亮部颜色。
uniform vec4 shade_tone : source_color;
uniform vec4 body_tone : source_color;
uniform vec4 light_tone : source_color;
// 闪光层高光更亮，轮廓外的低透明度光晕沿用转职色。
uniform bool glowing = false;

// 保留原动画和各显示入口的颜色乘数。
varying vec4 sprite_tint;

void vertex() {
	sprite_tint = COLOR;
}

void fragment() {
	vec4 source = texture(TEXTURE, UV); // 保留原灯的轮廓、亮度分布和渐隐边缘。
	float value = dot(source.rgb, vec3(0.50, 0.38, 0.12)); // 红色闪光原图的绿色通道仍能区分亮部。
	float body_end = glowing ? 0.48 : 0.68; // 灯罩较暗，点亮后才显出较大面积的高亮。
	float glint = smoothstep(glowing ? 0.50 : 0.61, 0.99, value) * (glowing ? 1.0 : 0.58);
	vec3 color = mix(shade_tone.rgb * 0.45, body_tone.rgb, smoothstep(0.04, body_end, value));
	color = mix(color, light_tone.rgb, glint);
	if (glowing) {
		color = mix(light_tone.rgb, color, smoothstep(0.0, 0.78, source.a));
	}
	COLOR = vec4(color, source.a) * sprite_tint;
}
