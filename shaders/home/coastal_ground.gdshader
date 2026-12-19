shader_type spatial;
render_mode diffuse_burley, specular_disabled;

#include "res://shaders/home/coastal_haze.gdshaderinc"

// 顶点色给草坡、街面与小镇屋檐定义底色，草地叠加共享贴图。
uniform bool use_turf = false;
uniform sampler2D turf_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float palette_value : hint_range(0.0, 1.0) = 1.0;
varying vec3 world_position;
varying vec3 surface_tint;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	surface_tint = COLOR.rgb;
	// 与家园的裁墙材质使用同样的 glTF 线性顶点色转换。
	if (OUTPUT_IS_SRGB) {
		vec3 linear_tint = max(surface_tint, vec3(0.0));
		surface_tint = mix(12.92 * linear_tint, 1.055 * pow(linear_tint, vec3(1.0 / 2.4)) - 0.055,
			step(vec3(0.0031308), linear_tint));
	}
}

void fragment() {
	vec3 color = surface_tint;
	if (use_turf) {
		float grass = smoothstep(-0.08, 0.018, color.g - color.r);
		vec2 uv = world_position.xz * 0.29;
		vec2 crossed_uv = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * uv * 0.73 + vec2(0.28, 0.43);
		vec3 grain = mix(texture(turf_albedo, uv).rgb, texture(turf_albedo, crossed_uv).rgb, 0.40);
		float pigment = dot(grain, vec3(0.2126, 0.7152, 0.0722));
		float detail = clamp(1.0 + (pigment - 0.57) * 0.83, 0.84, 1.14);
		color *= mix(1.0, detail, mix(0.45, 1.0, grass) * scenery_detail);
	}
	float quiet = (1.0 - scenery_detail) * 0.36;
	color = mix(color, vec3(dot(color, vec3(0.2126, 0.7152, 0.0722))), quiet);
	float fog = coastal_haze(world_position, CAMERA_POSITION_WORLD, -VERTEX.z);
	ALBEDO = color * palette_value * (1.0 - fog);
	ROUGHNESS = 1.0;
	EMISSION = haze_color * fog;
}
