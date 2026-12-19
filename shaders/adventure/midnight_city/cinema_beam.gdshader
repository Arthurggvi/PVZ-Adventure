// 新闻机的局部冷白体积光。光源和落点收束，横向没有硬边。
shader_type canvas_item;
render_mode unshaded, blend_add;
uniform vec2 head;
uniform vec2 target;
uniform float light_strength = 1.0;
uniform float bridge_origin;
uniform float wind_time;
varying vec2 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}
void fragment() {
	vec2 beam = target - head;
	float length_squared = max(dot(beam, beam), 1.0);
	float depth = clamp(dot(world - head, beam) / length_squared, 0.0, 1.0);
	vec2 across = world - (head + depth * beam);
	float sigma = mix(1.8, 38.0, depth);
	float cone = exp(-dot(across, across) / (2.0 * sigma * sigma));
	float fade = (1.0 - smoothstep(0.73, 1.0, depth));
	float mist = 0.83 + 0.13 * sin(depth * 25.0 + world.y * 0.024 - wind_time * 2.8)
		+ 0.07 * sin(world.x * 0.035 + world.y * 0.017 + wind_time * 3.1);
	float bridge_x = mod(world.x - bridge_origin + 45.0, 3680.0) - 45.0;
	float under_bridge = smoothstep(-30.0, 40.0, bridge_x) * (1.0 - smoothstep(870.0, 943.0, bridge_x)) * smoothstep(110.0, 190.0, world.y);
	COLOR = vec4(vec3(0.69, 0.84, 1.0), cone * fade * mist * mix(0.42, 0.30, depth) * light_strength * (1.0 - 0.68 * under_bridge));
}
