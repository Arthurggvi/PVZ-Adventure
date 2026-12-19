shader_type spatial;
render_mode blend_mix, unshaded, shadows_disabled, depth_draw_never, cull_back;

#include "res://shaders/home/cutaway_dither.gdshaderinc"

uniform vec4 ink : source_color = vec4(0.75, 0.86, 0.79, 1.0);
uniform vec3 origin = vec3(0.0);
uniform vec3 extent = vec3(1.0);
uniform vec3 side = vec3(1.0, 0.0, 0.0);
uniform float phase : hint_range(0.0, 1.0) = 0.0;
uniform float level : hint_range(0.0, 1.0) = 0.0;
uniform float wall_coverage : hint_range(0.0, 1.0) = 1.0;
uniform float narrow : hint_range(0.0, 1.0) = 0.5;

varying vec3 position_world;

void vertex() {
	position_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (wall_coverage < home_dither(FRAGCOORD.xy)) {
		discard;
	}
	// 斜掠的暖边只染亮实物表面。矮物件沿地坪展开，避免压成闪白的一帧。
	vec3 offset = position_world - origin;
	float across = dot(offset, side) / max(max(extent.x, extent.z), 0.18);
	float vertical = offset.y / max(extent.y, 0.16);
	float height_weight = smoothstep(0.10, 0.42, extent.y);
	float coord = mix(across + 0.5, vertical + 0.25 * across, height_weight);
	float center = mix(-0.32, 1.34, smoothstep(0.0, 1.0, phase));
	float width = mix(0.24, 0.12, narrow);
	float stripe = 1.0 - smoothstep(0.0, width + fwidth(coord), abs(coord - center));
	float edge = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 2.0);
	ALBEDO = ink.rgb;
	ALPHA = level * (stripe * (0.14 + 0.20 * edge) + edge * 0.05);
}
