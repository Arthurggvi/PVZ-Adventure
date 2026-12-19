shader_type canvas_item;
render_mode unshaded;

// 只在现有地图对白期间使用屏幕取样。角色、气泡与高亮都在其上独立绘制。
uniform sampler2D stage_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float clock_seconds = 0.0;
uniform float board_roll = 0.0;
uniform float portal_impulse = 0.0;

#include "res://shaders/canvas_frame.gdshaderinc"

void fragment() {
	vec2 centered = game_uv(SCREEN_UV) - 0.5;
	float angle = board_roll * sin(clock_seconds * 4.7) * 0.043;
	mat2 roll = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
	vec2 screen_point = vec2(0.5) + (roll * centered) * (1.0 - abs(board_roll) * 0.10);
	vec2 from_portal = screen_point - vec2(0.192, 0.53);
	float shockwave = sin(length(from_portal) * 86.0 - clock_seconds * 42.0) * portal_impulse;
	float local_wave = exp(-dot(from_portal, from_portal) * 11.0);
	screen_point += from_portal * shockwave * local_wave * 0.079;
	vec3 background = texture(stage_texture, game_sample(screen_point)).rgb;
	vec2 edge = abs(centered) * vec2(1.32, 1.06);
	float vignette = smoothstep(0.18, 0.72, length(edge));
	float stage_pool = exp(-dot(from_portal * vec2(2.7, 2.0), from_portal * vec2(2.7, 2.0)));
	background *= 0.69 + stage_pool * 0.15 - vignette * 0.36;
	background += vec3(0.013, 0.027, 0.036) + vec3(0.12, 0.35, 0.28) * portal_impulse * stage_pool;
	COLOR = vec4(background, 1.0);
}
