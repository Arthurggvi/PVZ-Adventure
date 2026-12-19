
shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, cull_disabled;

uniform float contact_opacity : hint_range(0.0, 1.0) = 1.0;

// 局部接触暗部随椅脚和箱底移动，补足斜向日光下的细小缝隙。
void fragment() {
	float edge = length((UV - vec2(0.5)) * 2.0);
	ALBEDO = vec3(0.11, 0.083, 0.068);
	ALPHA = (1.0 - smoothstep(0.16, 0.99, edge)) * 0.21 * contact_opacity;
}
