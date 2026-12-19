// 重映射菌盖的暖色像素，保留深色描边、原始斑点和透明度。
shader_type canvas_item;

// 与向日葵同转职的暗部、主体和高光颜色。
uniform vec4 edge_color : source_color;
uniform vec4 main_color : source_color;
uniform vec4 highlight_color : source_color;

// 保留身体状态与产阳光时的发光乘数。
varying vec4 sprite_tint;

void vertex() {
	sprite_tint = COLOR;
}

void fragment() {
	vec4 source = texture(TEXTURE, UV); // 各成长帧提供原画及透明度。
	float brightness = dot(source.rgb, vec3(0.2126, 0.7152, 0.0722)); // 斑点、帽面和高光各有原画明度。
	float cap_color = smoothstep(0.03, 0.20, source.r - source.b); // 中性的黑色描边保留原值。
	vec3 shade = edge_color.rgb * mix(0.54, 1.0, smoothstep(0.16, 0.55, brightness)); // 保留斑点内的暗部层次。
	vec3 rgb = mix(shade, main_color.rgb, smoothstep(0.40, 0.76, brightness));
	rgb = mix(rgb, highlight_color.rgb, smoothstep(0.76, 0.97, brightness));
	COLOR = vec4(mix(source.rgb, rgb, cap_color), source.a) * sprite_tint;
}
