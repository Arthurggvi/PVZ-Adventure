#include "res://shaders/home/cutaway_dither.gdshaderinc"

uniform float coverage : hint_range(0.0, 1.0) = 1.0;
uniform vec4 base_color : source_color = vec4(1.0);
uniform sampler2D color_map : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D rough_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D metal_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 rough_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform vec4 metal_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform float rough_value = 1.0;
uniform float metal_value = 0.0;
uniform float specular_value = 0.5;
uniform bool use_vertex_color = false;
uniform bool vertex_color_srgb = false;
uniform vec4 emission_color : source_color = vec4(0.0);
uniform vec3 uv_scale = vec3(1.0);
uniform vec3 uv_offset = vec3(0.0);
varying vec4 vertex_tint;

void vertex() {
	vertex_tint = COLOR;
	if (use_vertex_color && OUTPUT_IS_SRGB && !vertex_color_srgb) {
		vec3 linear_color = max(vertex_tint.rgb, vec3(0.0));
		vertex_tint.rgb = mix(linear_color * 12.92, 1.055 * pow(linear_color, vec3(1.0/2.4)) - 0.055,
			step(vec3(0.0031308), linear_color));
	}
	UV = UV * uv_scale.xy + uv_offset.xy;
}

void fragment() {
	if (home_dither(FRAGCOORD.xy) >= coverage) {
		discard;
	}
	vec4 color = texture(color_map, UV) * base_color;
	if (use_vertex_color) {
		color *= vertex_tint;
	}
	ALBEDO = color.rgb;
	ROUGHNESS = rough_value * dot(texture(rough_map, UV), rough_channel);
	METALLIC = metal_value * dot(texture(metal_map, UV), metal_channel);
	SPECULAR = specular_value;
	EMISSION = emission_color.rgb;
#ifdef HOME_GLASS
	ALPHA = color.a;
#endif
}