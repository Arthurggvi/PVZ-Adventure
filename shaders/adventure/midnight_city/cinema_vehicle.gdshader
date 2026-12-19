// 漆面、车轮和甲板共享街边实灯的位置。种植网格只绘在种植平面。
shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/adventure/midnight_city/city_overflight.gdshaderinc"

uniform sampler2D street_light : source_color, filter_linear, repeat_enable;
uniform float street_phase = 0.0;
uniform float lamp_period = 1544.0;
uniform float bridge_shade = 0.0;
uniform vec2 spotlight = vec2(-2500.0);
uniform bool planted_surface = false;
uniform sampler2D loam_texture : source_color, filter_linear_mipmap, repeat_disable;
varying vec2 world;
varying vec4 tint;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	tint = COLOR;
}

void fragment() {
	vec4 texel = texture(TEXTURE, UV);
	if (planted_surface) {
		// 画中的细长土面重投影后，仍以独立湿土纹理提供等比土粒；车床四边保留原画的金属。
		vec2 soil_uv = (world - vec2(230.0, 336.0)) / vec2(720.0, 360.0);
		vec2 inward = min(soil_uv, 1.0 - soil_uv) * vec2(720.0, 360.0);
		float bed = smoothstep(-6.0, 5.0, min(inward.x, inward.y));
		vec3 loam = texture(loam_texture, clamp(soil_uv, vec2(0.0), vec2(1.0))).rgb;
		texel.rgb = mix(texel.rgb, loam * vec3(1.10, 0.94, 0.84) + texel.rgb * 0.20, bed * 0.87);
	}
	vec3 local_light = texture(street_light, vec2((world.x - street_phase) / lamp_period, 0.5)).rgb;
	vec2 offset = (world - spotlight) / vec2(94.0, 55.0);
	float key = exp(-dot(offset, offset));
	float luma = dot(texel.rgb, vec3(0.26, 0.53, 0.21));
	vec3 base = texel.rgb * vec3(0.77, 0.86, 1.0) * (1.0 - bridge_shade * 0.28);
	base += local_light * (0.045 + luma * 0.88);
	base *= 1.0 - rotor_penumbra(world, vec2(-14.0, -26.0), vec2(1.0, 0.83));
	base += vec3(0.68, 0.82, 0.88) * key * (0.06 + luma * 0.75);
	if (planted_surface && world.x >= 230.0 && world.x <= 950.0 && world.y >= 336.0 && world.y <= 696.0) {
		vec2 tile = (world - vec2(230.0, 336.0)) / vec2(80.0, 72.0);
		vec2 edges = min(fract(tile), 1.0 - fract(tile)) * vec2(80.0, 72.0);
		float seam = 1.0 - smoothstep(0.4, 1.5, min(edges.x, edges.y));
		float alternate = mod(floor(tile.x) + floor(tile.y), 2.0);
		base = mix(base * (0.86 + 0.14 * alternate), vec3(0.31, 0.33, 0.30), seam * 0.44);
	}
	COLOR = vec4(base * tint.rgb, texel.a * tint.a);
}
