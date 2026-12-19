shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/home/editor_covering_sample.gdshaderinc"

void fragment() {
	// 样板使用相同的纹理与色调。约 2 米取景保留板缝、釉色和灰泥笔触。
	vec2 point_m = (UV - vec2(0.5)) * vec2(1.95, 1.65);
	vec3 finish;
	if (style_id == 0) {
		vec2 plaster_uv = (vec2(754.5, 294.0) + point_m * vec2(60.0, 96.0)) / 2048.0;
		finish = texture(surface_atlas, plaster_uv).rgb * style_tint.rgb;
	} else if (style_id == 1) {
		finish = home_finish_oak(point_m);
	} else {
		finish = home_finish_tile(point_m);
	}
	// 平坦的展示照明和一像素倒边让实体样板易读。
	vec2 rim = min(UV, vec2(1.0) - UV) / max(fwidth(UV), vec2(0.0001));
	float edge = 1.0 - smoothstep(0.55, 1.5, min(rim.x, rim.y));
	float light = 1.19 - UV.y * 0.16 + UV.x * 0.05;
	vec3 sample_color = finish * light;
	sample_color *= mix(1.0, mix(1.20, 0.72, step(0.5, UV.y)), edge);
	COLOR *= vec4(sample_color, 1.0);
}
