shader_type canvas_item;
render_mode unshaded;
uniform float clock = 0.0;
varying vec4 particle_color;
varying float phase;
float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float field(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0)), f.x), f.y);
}
void vertex() {
	particle_color = COLOR;
	phase = INSTANCE_CUSTOM.r * 30.0;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	// Ragged, stretched body with thin layers and a soft feathered edge.
	float n = field(vec2(UV.x * 7.5 - clock * 0.47 + phase, UV.y * 4.0 + phase));
	float q = field(vec2(UV.x * 13.0 - clock * 0.69 + phase, UV.y * 6.0));
	p.y += (n - 0.5) * 0.48;
	float envelope = pow(max(0.0, 1.0 - abs(p.x)), 0.56) *
		exp(-p.y * p.y * 3.1) * (1.0 - smoothstep(0.65, 1.0, abs(p.y)));
	float grain = smoothstep(0.08, 0.67, n * 0.72 + q * 0.28);
	// Fine longitudinal filaments inside a broad, soft, turbulent dust body.
	float streaks = 0.72 + 0.28 * field(vec2(UV.x * 3.5 - clock * 0.9 + phase, UV.y * 15.0));
	COLOR = vec4(particle_color.rgb, particle_color.a * envelope * grain * streaks);
}
