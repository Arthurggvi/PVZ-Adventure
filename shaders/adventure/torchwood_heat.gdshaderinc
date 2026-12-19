// High-temperature surface finish. Source alpha, authored detail and native blend are preserved.
// Regular heated sprites use the same always-on shader; custom surfaces opt in per canvas item.
#ifndef TORCHWOOD_ALWAYS_HEATED
uniform bool torchwood_heat = false;
#endif

vec4 torchwood_surface_heat(vec4 art, vec2 point, float seconds) {
#ifndef TORCHWOOD_ALWAYS_HEATED
	if (!torchwood_heat) {
		return art;
	}
#endif
	if (art.a < 0.003) {
		return art;
	}
	// Luminance preserves dark ink edges. The narrow warm highlight travels through existing pigments.
	float lightness = dot(art.rgb, vec3(0.299, 0.587, 0.114));
	float warmth = smoothstep(0.055, 0.76, lightness);
	float travel = 1.0 - abs(fract(seconds * 1.3 + dot(point, vec2(0.047, -0.029))) * 2.0 - 1.0);
	float band = smoothstep(0.47, 0.94, travel);
	vec3 hot = mix(vec3(1.0, 0.33, 0.075), vec3(1.0, 0.94, 0.68), warmth * 0.70 + band * 0.30);
	float intensity = warmth * (0.24 + band * 0.37);
	return vec4(mix(art.rgb, hot, intensity), art.a);
}
