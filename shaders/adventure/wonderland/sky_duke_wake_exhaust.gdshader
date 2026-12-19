shader_type canvas_item;

#include "res://shaders/adventure/wonderland/sky_duke_opening_wake.gdshaderinc"

varying vec4 exhaust_tint;

void vertex() {
	exhaust_tint = COLOR;
}

#include "res://shaders/canvas_frame.gdshaderinc"

void fragment() {
	vec4 exhaust = texture(TEXTURE, UV) * exhaust_tint;
	if (opening_wake_enabled) {
		vec2 wake = sky_duke_opening_wake(game_uv(SCREEN_UV));
		exhaust.rgb = mix(exhaust.rgb, vec3(0.73, 0.88, 0.93), wake.y * 0.18);
		exhaust.a *= wake.x;
	}
	COLOR = exhaust;
}
