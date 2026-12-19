// 立面只接受照到实体石材的光。远处天际线不受近处旋翼投影，窗灯和广告保持自发光。
shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/adventure/midnight_city/city_overflight.gdshaderinc"
uniform vec2 wall_spot = vec2(-3000.0);
uniform float wall_light = 0.0;
varying vec2 world;
varying vec4 surface_tint;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	surface_tint = COLOR;
}
void fragment() {
	vec4 source = texture(TEXTURE, UV);
	vec3 rgb = source.rgb;
	float peak = max(rgb.r, max(rgb.g, rgb.b));
	float amber = smoothstep(0.075, 0.25, rgb.r-rgb.b) * smoothstep(0.045, 0.17, rgb.g-rgb.b) * smoothstep(0.15, 0.55, rgb.r);
	float red = smoothstep(0.14, 0.34, rgb.r-max(rgb.g, rgb.b)) * smoothstep(0.35, 0.77, rgb.r);
	float green = smoothstep(0.045, 0.16, rgb.g-max(rgb.r, rgb.b)) * smoothstep(0.40, 0.74, rgb.g);
	float emitter = max(max(amber, red), max(green, smoothstep(0.73, 0.94, peak)));
	vec3 night = rgb * vec3(0.36, 0.48, 0.62) + vec3(0.003, 0.006, 0.009) * smoothstep(0.045, 0.32, peak);
	vec2 wall_delta = (world - wall_spot) / vec2(66.0, 103.0);
	float wall_key = exp(-dot(wall_delta, wall_delta)) * wall_light;
	night *= 1.0 - rotor_penumbra(world, vec2(-174.0, -302.0), vec2(1.13, 1.52));
	night += (vec3(0.075, 0.095, 0.15) + rgb * vec3(0.62, 0.80, 0.92)) * wall_key;
	COLOR = vec4(mix(night, rgb, emitter), source.a) * surface_tint;
}
