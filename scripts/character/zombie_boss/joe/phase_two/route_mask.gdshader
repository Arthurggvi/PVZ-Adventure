shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

// 只有后景按熔炉地平线和真实栈桥遮挡。
uniform bool rear = false;
uniform sampler2D platform_tex : filter_linear, repeat_disable;
// 继承场景时钟，在几何更新的两帧之间继续推进电离纹理。
uniform float clock = 0.0;
// 真实世界坐标及几何传入的色温、图元类型和亮度。
varying vec2 world;
varying vec4 tint;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	tint = COLOR;
}

float noise_at(vec2 point) {
	vec2 cell = floor(point);
	vec2 blend = smoothstep(vec2(0.0), vec2(1.0), fract(point));
	float seed = dot(cell, vec2(127.1, 311.7));
	vec4 corners = fract(sin(seed + vec4(0.0, 127.1, 311.7, 438.8)) * 43758.5453);
	return mix(mix(corners.x, corners.y, blend.x), mix(corners.z, corners.w, blend.x), blend.y);
}

// 发光气体沿热流上卷，边缘透明，透出原有红色警戒照明。
vec4 ion_mist(vec2 uv, vec3 cold) {
	vec2 p = uv * 2.0 - 1.0;
	float roll = noise_at(vec2(p.x * 2.8, p.y * 3.6 + clock * 0.66));
	float detail = noise_at(vec2(p.x * 10.0 + roll * 1.8, p.y * 7.0 + clock * 1.32));
	float density = smoothstep(0.19, 0.81, roll * 0.64 + detail * 0.36);
	float falloff = 1.0 - smoothstep(0.08, 0.995, length(p));
	float volume = falloff * falloff * (0.19 + density * 0.81);
	return vec4(cold * volume * 0.95, volume * 0.35);
}

// 几何只定位电流。细芯、电离层和空气散射在像素内连续衰减。
vec3 moving_current(vec2 uv, vec3 cold) {
	float u = uv.x;
	float transverse = uv.y * 2.0 - 1.0;
	float drift = sin(u * 57.0 - clock * 22.0 + tint.g * 13.0);
	float bend = drift * 0.077 + sin(u * 121.0 + clock * 14.0) * 0.028;
	float d = abs(transverse - bend);
	float core_width = max(0.026 + 0.019 * (drift * 0.5 + 0.5), fwidth(transverse) * 0.64);
	float core = exp(-pow(d / core_width, 2.0));
	float ion = exp(-pow(d / mix(0.17, 0.24, drift * 0.5 + 0.5), 2.0));
	float scatter = pow(max(0.0, 1.0 - abs(transverse)), 2.35);
	float striation = sin(u * 93.0 - clock * 18.0 + tint.g * 7.0) * 0.5 + 0.5;
	float filament_offset = (transverse - bend * 2.4 - 0.16) / 0.047;
	float filament = exp(-filament_offset * filament_offset);
	float cap = smoothstep(0.0, 0.40, u) * (1.0 - smoothstep(0.87, 1.0, u));
	vec3 blue = cold * (ion * (0.44 + 0.33 * striation) + scatter * 0.25 + filament * striation * 0.35);
	vec3 silver = vec3(1.08, 1.31, 1.53) * core * (0.72 + striation * 0.44);
	return (blue + silver) * cap;
}

float rear_visibility(vec2 position) {
	vec2 uv = (position + vec2(200.0, 0.0)) / vec2(1500.0, 750.0);
	float valid = float(all(greaterThanEqual(uv, vec2(0.0))) && all(lessThanEqual(uv, vec2(1.0))));
	vec2 ray = (uv - vec2(0.58, 0.43)) * vec2(960.0, 480.0);
	float ray_length = length(ray);
	float impact = 39.0 / sqrt(1.0 - 2.0 / 39.0) * ray_length / length(vec2(637.5, ray_length));
	float horizon = smoothstep(5.23, 5.35, impact);
	float bridge = texture(platform_tex, clamp(uv, 0.0, 1.0)).a;
	return valid * horizon * (1.0 - bridge * 0.92);
}

void fragment() {
	vec3 cold = mix(vec3(0.27, 0.35, 1.0), vec3(0.34, 0.66, 1.0), tint.g);
	// 光雾略微衰减后方暖光；电芯直接叠加亮度。
	vec4 radiance = tint.b > 0.5 ? ion_mist(UV, cold) : vec4(moving_current(UV, cold), 0.0);
	float coverage = tint.a * (rear ? rear_visibility(world) : 1.0);
	COLOR = radiance * coverage;
}

