shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

uniform sampler2D footage : source_color, filter_nearest, repeat_disable;
uniform float power : hint_range(0.0, 1.0) = 0.0;
uniform vec4 phosphor : source_color = vec4(0.87, 0.98, 1.0, 1.0);
uniform int mode = 0;

void fragment() {
	if (power < 0.001) {
		discard;
	}
	vec2 coords = UV;
	float coverage = 1.0;
	float gain = power;
	float accent = 0.0;
	if (mode == 0) {
		// 显像管先通电带出窄扫描线，再展开几何画幅。
		float span = mix(0.007, 0.5, pow(power, 1.17));
		float y = abs(UV.y - 0.5);
		coverage = 1.0 - smoothstep(span - 0.008, span + 0.004, y);
		coords.y = clamp((UV.y - 0.5) / (span * 2.0) + 0.5, 0.0, 1.0);
		accent = sin(power * PI) * 0.10;
		gain = mix(0.52, 1.0, smoothstep(0.0, 0.88, power));
	} else if (mode == 1) {
		// 液晶背光均匀起来，画幅固定在原屏幕开口。
		coverage = smoothstep(0.02, 0.91, power);
		gain = pow(power, 0.65);
	} else if (mode == 2) {
		// 街机从上往下逐段锁定同步信号。
		float edge = power * 1.10 - UV.y;
		coverage = smoothstep(-0.025, 0.075, edge);
		accent = max(0.0, 1.0 - abs(edge - 0.025) * 22.0) * (1.0 - power) * 0.12;
		gain = mix(0.68, 1.0, power);
	} else {
		// 镜头的暖斑扩过四角，亮度稍滞后于画幅。
		float edge = power * 0.86 - length(UV - vec2(0.5));
		coverage = smoothstep(-0.05, 0.07, edge) * smoothstep(0.0, 0.22, power);
		gain = gain * gain;
	}
	if (coverage <= 0.005) {
		discard;
	}
	vec3 image = texture(footage, coords).rgb;
	ALBEDO = image * mix(phosphor.rgb, vec3(1.0), power * 0.81) * gain + phosphor.rgb * accent;
	ALPHA = coverage;
}
