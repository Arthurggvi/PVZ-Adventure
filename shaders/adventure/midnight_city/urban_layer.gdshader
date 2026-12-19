shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "res://shaders/adventure/midnight_city/city_overflight.gdshaderinc"

// Separate geometry/color, luminous apertures and filtered light energy.
uniform sampler2D facade_base : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D facade_emission : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D facade_glow : source_color, filter_linear, repeat_enable;
uniform sampler2D street_light : source_color, filter_linear, repeat_enable;
uniform float strip_width = 4096.0;
uniform float art_height = 760.0;
uniform float ground_y = 390.0;
uniform float phase = 0.0;
uniform float street_phase = 0.0;
uniform float transmission = 1.0;
uniform float emission_gain = 1.0;
uniform float haze_gain = 0.0;
uniform float blur_pixels = 0.0;
uniform bool is_sky = false;
uniform bool is_street = false;
uniform bool reduced = false;
uniform vec2 wall_spot = vec2(-3000.0);
uniform float wall_light = 0.0;
varying vec2 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

// Directional exposure is calculated in screen/world pixels. Work in
// premultiplied space to avoid light fringes on occluding geometry.
vec4 facade_sample(vec2 uv, vec3 local) {
	vec4 b = texture(facade_base, uv);
	vec3 e = texture(facade_emission, uv).rgb;
	vec3 g = reduced ? vec3(0.0) : texture(facade_glow, uv).rgb;
	vec3 reflectance = b.rgb * vec3(0.76, 0.86, 1.02);
	vec3 air = (vec3(0.027, 0.036, 0.057) + local * 0.17 + g * 0.25);
	reflectance = reflectance * transmission + air * (1.0 - transmission);
	if (is_street && !reduced) {
		vec2 q = (world - wall_spot) / vec2(83.0, 112.0);
		float spot = exp(-dot(q, q)) * wall_light;
		reflectance *= 1.0 - rotor_penumbra(world, vec2(-174.0,-302.0),vec2(1.13,1.52));
		reflectance += (b.rgb * (local * 1.7 + spot * vec3(1.8,2.1,2.5)));
	}
	vec3 lit = reflectance * b.a + e * emission_gain * mix(0.72, 1.0, transmission);
	// The glow is not part of the albedo and may extend beyond its silhouette.
	lit += g * haze_gain;
	if (is_sky) {
		float vertical = clamp((world.y + 30.0) / 420.0, 0.0, 1.0);
		vec3 horizon = vec3(0.019, 0.015, 0.027) + local * pow(vertical, 1.55) * 0.55;
		horizon += g * 0.65;
		lit += horizon * (1.0 - b.a);
		return vec4(lit, 1.0);
	}
	return vec4(lit, b.a);
}

void fragment() {
	vec2 uv = vec2((world.x - phase) / strip_width, clamp(1.0 + (world.y-ground_y)/art_height, 0.0001, 0.9999));
	vec3 local = texture(street_light, vec2((world.x - street_phase) / 4096.0, 0.5)).rgb;
	vec4 c = facade_sample(uv,local);
	if (blur_pixels > 0.1 && !reduced) {
		vec2 dx = vec2(blur_pixels / strip_width, 0.0);
		c = c * 0.50 + facade_sample(uv-dx,local) * 0.25 + facade_sample(uv+dx,local) * 0.25;
	}
	COLOR = c;
}
