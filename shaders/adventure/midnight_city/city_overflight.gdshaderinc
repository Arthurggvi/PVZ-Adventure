// 机体始终在画框上方。独立实灯的遮影只乘以接收表面的亮度，保留材质和纹理。
uniform vec2 overflight_center = vec2(-3000.0);
uniform float overflight_power = 0.0;
uniform float overflight_angle = 0.0;

float rotor_penumbra(vec2 point, vec2 receiver_offset, vec2 receiver_scale) {
	// 建筑、甲板和沥青处在三个接收面，各自得到位移和压缩程度不同的半影。
	vec2 p = (point - overflight_center - receiver_offset) / receiver_scale;
	p = mat2(vec2(0.96, -0.28), vec2(0.28, 0.96)) * p;
	float body = exp(-dot(p / vec2(87.0, 27.0), p / vec2(87.0, 27.0)));
	vec2 aft = (p - vec2(101.0, -6.0)) / vec2(75.0, 11.0);
	float boom = exp(-dot(aft, aft));
	vec2 disc = p / vec2(176.0, 72.0);
	float radius = length(disc);
	float disc_falloff = (1.0 - smoothstep(0.63, 1.24, radius)) * smoothstep(0.07, 0.38, radius);
	vec2 blade = vec2(cos(overflight_angle), sin(overflight_angle));
	vec2 direction = disc / max(radius, 0.01);
	float blades = pow(max(abs(dot(direction, blade)), abs(dot(direction, vec2(-blade.y, blade.x)))), 14.0);
	return clamp((0.58 * body + 0.34 * boom + disc_falloff * (0.08 + 0.19 * blades)) * overflight_power, 0.0, 0.72);
}
