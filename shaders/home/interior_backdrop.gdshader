
shader_type spatial;
render_mode diffuse_burley, specular_disabled;

// 独立房间脚下的磨砂底色，镜头切换后仍以房间为中心承接投影。
varying vec3 world_position;
uniform vec2 focus_anchor = vec2(0.50, -1.92);

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float falloff = smoothstep(1.6, 12.8, length((world_position.xz - focus_anchor) * vec2(0.83, 1.0)));
	vec3 center = vec3(0.298, 0.359, 0.350);
	vec3 distant = vec3(0.117, 0.172, 0.182);
	ALBEDO = mix(center, distant, falloff);
	ROUGHNESS = 1.0;
}
