shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never, shadows_disabled, specular_disabled;

#include "res://shaders/home/cutaway_dither.gdshaderinc"

uniform sampler2D color_atlas : source_color, filter_linear, repeat_disable;
uniform sampler2D paint_atlas : filter_nearest, repeat_disable;
// 每侧：实体封墙、门洞0打开/门扇、门洞1打开/门扇。
uniform vec4 rects[10];
uniform vec4 portal_ranges = vec4(-2.0);
uniform ivec2 portal_states = ivec2(0);
uniform vec4 paint_tints[16];
uniform float solid_coverage : hint_range(0.0, 1.0) = 1.0;
uniform float proxy_opacity : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	// 与原实体使用互补的屏幕掩码；实体和代理不会在同一像素叠加。
	if (home_dither(FRAGCOORD.xy) < solid_coverage) {
		discard;
	}
	int state = 0;
	vec2 uv = UV;
	if (portal_states.x > 0 && UV.x >= portal_ranges.x && UV.x <= portal_ranges.y) {
		state = portal_states.x;
		uv.x = (UV.x - portal_ranges.x) / max(0.0001, portal_ranges.y - portal_ranges.x);
	} else if (portal_states.y > 0 && UV.x >= portal_ranges.z && UV.x <= portal_ranges.w) {
		state = 2 + portal_states.y;
		uv.x = (UV.x - portal_ranges.z) / max(0.0001, portal_ranges.w - portal_ranges.z);
	}
	int side = FRONT_FACING ? 5 : 0;
	vec4 tile = rects[side + state];
	vec2 coord = tile.xy + uv * tile.zw;
	vec4 pixel = texture(color_atlas, coord);
	if (pixel.a <= 0.001) {
		discard;
	}
	int mask = int(round(texture(paint_atlas, coord).r * 255.0));
	int paint = (mask >> 4) & 15;
	float tint_weight = float(mask & 15) / 15.0;
	ALBEDO = pixel.rgb * mix(vec3(1.0), paint_tints[paint].rgb, tint_weight);
	ROUGHNESS = 1.0;
	ALPHA = pixel.a * proxy_opacity;
}