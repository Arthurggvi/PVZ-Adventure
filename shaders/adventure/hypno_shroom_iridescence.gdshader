// 四转魅惑菇菌盖的缓慢虹彩，保留原画的描边、塑形明暗和透明度。
shader_type canvas_item;

// 保留场景、角色状态与界面自带的颜色乘数。
varying vec4 sprite_tint;

void vertex() {
	sprite_tint = COLOR;
}

void fragment() {
	vec4 source = texture(TEXTURE, UV); // 待机和休眠继续使用原生贴图。
	float brightness = dot(source.rgb, vec3(0.2126, 0.7152, 0.0722)); // 原画刻画菌盖曲面的明暗。
	float phase = dot(UV, vec2(0.70, -0.46)) + TIME * 0.142857; // 彩带在约七秒内完整走过一轮。
	vec3 spectrum = 0.55 + 0.43 * cos(TAU * (phase + vec3(0.0, 0.667, 0.333)));
	float sheen = 0.15 * pow(max(cos(TAU * (phase - 0.21)), 0.0), 7.0); // 柔和的局部珠光掠过曲面。
	vec3 lit = spectrum * (0.48 + brightness * 0.50) + vec3(0.07 + brightness * 0.11 + sheen);
	float fill = 0.92 * smoothstep(0.09, 0.32, brightness); // 深色描边保留原画色。
	COLOR = vec4(mix(source.rgb, clamp(lit, vec3(0.0), vec3(1.0)), fill), source.a) * sprite_tint;
}
