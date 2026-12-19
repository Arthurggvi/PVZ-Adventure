// 只重映射果皮的红色明暗，保留白色反光、牙齿、黄色眼睛和原始轮廓透明度。
shader_type canvas_item;

// 同一转职的两种果实共用以下三档色值。
uniform vec4 shade_tone : source_color;
uniform vec4 body_tone : source_color;
uniform vec4 light_tone : source_color;
// 各物种原画的暗部至高光亮度，用于对齐新色表的取值区间。
uniform vec2 tone_range = vec2(0.18, 0.58);

// 保留角色状态、动画和界面的颜色乘数。
varying vec4 sprite_tint;

void vertex() {
	sprite_tint = COLOR;
}

void fragment() {
	vec4 source = texture(TEXTURE, UV); // 原始贴图和透明度始终由角色动画提供。
	float chroma = source.r - min(source.g, source.b); // 红色果皮的饱和程度。
	float hue_distance = abs(source.g - source.b) / max(chroma, 0.001); // 远离红色的偏移，避免染到黄色和白色。
	float fruit = step(max(source.g, source.b), source.r)
			* smoothstep(0.025, 0.085, chroma)
			* (1.0 - smoothstep(0.52, 0.74, hue_distance));
	float luminance = dot(source.rgb, vec3(0.70, 0.23, 0.07)); // 保留原画红色明暗的层次。
	float level = clamp((luminance - tone_range.x) / (tone_range.y - tone_range.x), 0.0, 1.0);
	vec3 outline = mix(shade_tone.rgb * 0.35, shade_tone.rgb, smoothstep(0.01, tone_range.x, luminance));
	vec3 color = mix(outline, body_tone.rgb, smoothstep(0.0, 0.52, level));
	color = mix(color, light_tone.rgb, smoothstep(0.52, 1.0, level));
	COLOR = vec4(mix(source.rgb, color, fruit), source.a) * sprite_tint;
}
