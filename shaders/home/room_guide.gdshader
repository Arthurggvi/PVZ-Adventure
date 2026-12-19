shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 ink : source_color = vec4(0.91, 0.76, 0.53, 1.0);
uniform vec2 area = vec2(3.0);
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform bool threshold = false;
uniform bool destination = false;

void fragment() {
	vec2 distance_to_edge = min(UV, vec2(1.0) - UV) * area;
	float edge = min(distance_to_edge.x, distance_to_edge.y);
	float pixels = max(fwidth(edge), 0.011);
	float corner = 1.0 - smoothstep(0.32, 0.45, max(distance_to_edge.x, distance_to_edge.y));
	float thickness = destination ? 0.058 + corner * 0.046 : 0.054;
	float outline = 1.0 - smoothstep(thickness - pixels, thickness + pixels, edge);
	float border = smoothstep(0.0, pixels, edge);
	float middle = 1.0 - smoothstep(0.18, 0.47, abs(UV.y - 0.50));
	ALBEDO = ink.rgb;
	ALPHA = border * strength * (threshold ? middle * 0.81 : 0.10 + 0.87 * outline);
}
