shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/ui/boss_chrome.gdshaderinc"

uniform sampler2D picture : source_color, filter_linear, repeat_disable;
uniform bool has_picture = false;
uniform vec4 source_uv = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec2 source_aspect = vec2(1.0);
uniform vec4 accent : source_color = vec4(0.81, 0.67, 0.45, 1.0);
uniform float phase_mix : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = UV * 100.0;
	float aa = max(fwidth(p.x), fwidth(p.y)) * 0.45;
	float shell = boss_chamfer(p, vec2(1.2), vec2(97.6), 15.0);
	float aperture = boss_chamfer(p, vec2(7.0), vec2(86.0), 11.0);
	vec3 ink = boss_phase_ink(accent.rgb, phase_mix);
	float bevel_light = clamp(1.03 - UV.y * 0.74 - UV.x * 0.30, 0.0, 1.0);
	vec3 brass = mix(boss_brass(bevel_light), ink, 0.07 + 0.15 * phase_mix);
	float polished = 1.0 - smoothstep(0.04, 0.32, abs(UV.x + UV.y * 0.46 - 0.31));
	brass += vec3(0.135, 0.088, 0.060) * polished;
	vec3 frame = mix(vec3(0.085, 0.051, 0.042), brass, boss_coverage(shell - 1.4, aa));
	frame = mix(frame, vec3(0.11, 0.065, 0.058), boss_coverage(aperture + 1.5, aa));
	float pins = max(2.1 - length(p - vec2(10.7, 12.5)), 2.1 - length(p - vec2(89.3, 87.5)));
	frame = mix(frame, boss_brass(0.87), boss_coverage(pins, aa) * 0.83);
	vec2 center = (UV - vec2(0.50, 0.43)) * vec2(1.03, 0.94);
	float radial = 1.0 - smoothstep(0.06, 0.63, length(center));
	vec3 field = mix(vec3(0.105, 0.086, 0.082), ink * 0.59 + vec3(0.07, 0.05, 0.04), radial);
	float circle = 1.0 - smoothstep(0.003, 0.016, abs(length(center) - 0.35));
	field += ink * circle * 0.12;
	if (has_picture) {
		vec2 coord = (UV - vec2(0.5)) / (0.86 * source_aspect) + vec2(0.5);
		vec2 inside = step(vec2(0.0), coord) * step(coord, vec2(1.0));
		vec4 art = texture(picture, source_uv.xy + clamp(coord, vec2(0.0), vec2(1.0)) * source_uv.zw);
		float value = dot(art.rgb, vec3(0.213, 0.715, 0.072));
		vec3 toned = mix(art.rgb, value * vec3(1.10, 1.01, 0.88), 0.21);
		toned *= mix(0.72, 1.07, radial);
		toned += ink * (0.085 * radial);
		field = mix(field, toned, art.a * inside.x * inside.y);
	} else {
		float seal = abs(p.x - 50.0) + abs(p.y - 50.0);
		float outline = boss_coverage(19.0 - seal, aa) - boss_coverage(16.2 - seal, aa);
		float core = boss_coverage(6.0 - seal, aa);
		field = mix(field, ink, clamp(outline * 0.58 + core * 0.85, 0.0, 1.0));
	}
	vec3 result = mix(frame, field, boss_coverage(aperture, aa));
	COLOR = vec4(result, boss_coverage(shell, aa)) * COLOR;
}
