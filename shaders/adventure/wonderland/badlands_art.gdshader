shader_type canvas_item;
render_mode unshaded;

// Same world-space cloud field on sky, ground and the separated foreground.
// Only the distant skybox may refract; never read the screen texture.
uniform float clock = 0.0;
uniform float gust = 0.0;
uniform float heat = 0.0;
uniform vec2 world_origin = vec2(0.0);
uniform vec2 world_extent = vec2(1500.0, 750.0);
varying vec4 tint;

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
void vertex() { tint = COLOR; }
void fragment() {
	vec2 world = world_origin + UV * world_extent;
	vec2 uv = UV;
	// Thin horizon band, tapered away from the sky and the near ground.
	float horizon = smoothstep(0.18, 0.29, UV.y) * (1.0 - smoothstep(0.40, 0.49, UV.y));
	float ripple = sin(world.y * 0.126 + clock * 3.1 + sin(world.x * 0.018 - clock))
		+ 0.38 * sin(world.y * 0.239 - clock * 2.4 + world.x * 0.011);
	uv.x += heat * horizon * ripple * 0.0030 * (1.0 - gust * 0.35);
	uv.x = clamp(uv.x, 0.0, 1.0);
	vec4 texel = texture(TEXTURE, uv);
	vec2 p = (world - vec2(clock * 20.0, clock * 3.0)) / vec2(490.0, 310.0);
	float cloud = smoothstep(0.38, 0.72, field(p) * 0.72 + field(p * 1.9 + 6.3) * 0.28);
	float on_ground = smoothstep(115.0, 350.0, world.y);
	float shade = cloud * (0.18 + 0.05 * gust) * on_ground;
	texel.rgb *= vec3(1.0 - shade, 1.0 - shade * 0.92, 1.0 - shade * 0.79);
	COLOR = texel * tint;
}
