shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

// 以模型米制单位向外扩背面，在轮廓处露出一条细线。
uniform float width_m : hint_range(0.0, 0.008, 0.0001) = 0.00115;
uniform vec4 line_color : source_color = vec4(0.23, 0.17, 0.15, 1.0);

void vertex() {
	VERTEX += normalize(NORMAL) * width_m;
}

void fragment() {
	ALBEDO = line_color.rgb;
}
