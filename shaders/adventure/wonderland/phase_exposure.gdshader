// Silver gelatin print: each real sample is an exposure, not a new projectile.
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D phase_noise : repeat_enable, filter_linear;
varying vec4 exposure_tint;
varying vec2 exposure_world;
void vertex() {
	exposure_tint = COLOR;
	exposure_world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}
void fragment() {
	vec4 original = texture(TEXTURE, UV);
	float grain = texture(phase_noise, exposure_world / 17.0).r;
	float lum = dot(original.rgb, vec3(0.2126,0.7152,0.0722));
	float silver = clamp(0.34 + lum * 0.62 + (grain - 0.5) * 0.18, 0.0, 1.0);
	COLOR = vec4(vec3(silver) * exposure_tint.rgb, original.a * exposure_tint.a * mix(0.83, 1.0, grain));
}
