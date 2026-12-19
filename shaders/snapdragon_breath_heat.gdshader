shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;

// 采样的是数值场；各帧独立保存光学厚度、热量、烟和散射光。
uniform sampler2D field_atlas : filter_linear, repeat_disable;
uniform vec2 atlas_texel;
uniform vec2 field_scale;
// 世界像素/源格、采样边缘所需源格距；图案的横纵轴共用同一比例。
uniform vec2 field_projection;
uniform float flow_limit_px;
uniform vec2 vertical_drift;
uniform float nozzle_backspan;
uniform vec4 rect_a;
uniform vec4 rect_b;
uniform vec4 offset_flow_a;
uniform vec4 offset_flow_b;
// 子帧权重、战斗模拟秒数、实际已开放的波头。
uniform vec3 clock;
uniform float phase;
uniform vec4 dark_tone : source_color;
uniform vec4 body_tone : source_color;
uniform vec4 inner_tone : source_color;
uniform vec4 core_tone : source_color;

varying vec2 board_point;
varying float item_alpha;

void vertex() {
	// 两帧只在自身有效高度附近绘制，缩小光栅化面积时同步移动世界顶点与采样坐标。
	float first = min(offset_flow_a.y, offset_flow_b.y);
	float last = max(offset_flow_a.y + rect_a.w, offset_flow_b.y + rect_b.w);
	float low = field_scale.y + first / field_scale.x - field_projection.y;
	float high = field_scale.y + last / field_scale.x + field_projection.y;
	float v = clamp(UV.y, low, high);
	VERTEX.y += (v - UV.y) * field_projection.x;
	board_point = vec2(UV.x, v);
	item_alpha = COLOR.a;
}

// 每个采样区都有独立的真实位置与流速。先沿速度找回同一团气体，再做时间插值。
vec4 advected_frame(vec2 point, vec4 rect, vec4 offset_flow, float step_fraction) {
	vec2 local = point - offset_flow.xy;
	if (any(lessThan(local, vec2(-flow_limit_px))) || any(greaterThan(local, rect.zw + flow_limit_px))) {
		return vec4(0.0);
	}
	vec2 flow_size = ceil(rect.zw * 0.25);
	vec2 flow_pixel = clamp((local + 0.5) * flow_size / rect.zw, vec2(0.5), flow_size - 0.5);
	vec2 velocity = (texture(field_atlas, (offset_flow.zw + flow_pixel) * atlas_texel).rg - 0.5) * (2.0 * flow_limit_px);
	local -= velocity * step_fraction;
	if (any(lessThan(local, vec2(-0.5))) || any(greaterThanEqual(local, rect.zw - 0.5))) {
		return vec4(0.0);
	}
	return texture(field_atlas, (rect.xy + clamp(local, vec2(0.0), rect.zw - 1.0) + 0.5) * atlas_texel);
}

vec3 fire_color(float heat) {
	vec3 burning = mix(dark_tone.rgb, body_tone.rgb, smoothstep(0.16, 0.55, heat));
	burning = mix(burning, inner_tone.rgb, smoothstep(0.49, 0.83, heat));
	return mix(burning, core_tone.rgb, smoothstep(0.78, 0.97, heat));
}

void fragment() {
	float edge = smoothstep(0.0, 0.085, clock.z - board_point.x);
	if (edge <= 0.0 || board_point.x < -nozzle_backspan) {
		discard;
	}
	// 嘴部固定，远端随每次呼吸的气流略微偏转；世界坐标始终不随焰体长度伸缩。
	float released = smoothstep(0.02, 0.90, board_point.x);
	vec2 point = board_point;
	point.y += released * (vertical_drift.x * sin(phase + point.x * 2.23 - clock.y * 3.84)
		+ vertical_drift.y * sin(phase * 1.47 + point.y * 3.34 + clock.y * 4.1));
	point.x += released * 0.020 * sin(phase - clock.y * 4.8 + point.y * 3.6);
	vec2 pixel = (point - vec2(0.0, field_scale.y)) * field_scale.x;
	vec4 a = advected_frame(pixel, rect_a, offset_flow_a, clock.x);
	vec4 b = advected_frame(pixel, rect_b, offset_flow_b, clock.x - 1.0);
	vec4 gas = mix(a, b, clock.x);

	// 热量先除以覆盖率，保持薄火舌的亮芯；烟有自己的密度与上浮速度。
	float heat = clamp(gas.g / max(gas.r, 0.0039), 0.0, 1.0);
	// 合口后最后一股热气离嘴向前，已离手的浪头仍按自身的燃料与温度卷燃。
	float since_breath = clock.y - 0.50 * max(board_point.x, 0.0) + 0.045 * (0.5 - gas.r);
	float supply = 1.0 - (1.0 - smoothstep(0.24, 1.12, board_point.x)) * smoothstep(0.18, 0.34, since_breath);
	float flame = gas.r * (1.83 - 0.83 * gas.r) * smoothstep(0.095, 0.33, heat) * supply;
	float soot = 0.74 * (1.0 - exp(-3.2 * max(gas.b - 0.024, 0.0))) * smoothstep(0.023, 0.11, gas.b);
	vec3 smoke = mix(vec3(0.235, 0.222, 0.22), mix(dark_tone.rgb, vec3(0.35), 0.48), smoothstep(0.10, 0.65, heat));
	float visible_smoke = soot * (1.0 - flame) * mix(0.35, 1.0, supply);
	// 暖光是已燃气体在附近地面与空气中的散射，最后一缕烟不会继续照亮草坪。
	vec3 glow = mix(body_tone.rgb, inner_tone.rgb, 0.42) * gas.a * 0.32 * (1.0 - 0.68 * flame) * supply;
	vec3 radiance = fire_color(heat) * flame + smoke * visible_smoke + glow;
	COLOR = vec4(radiance, flame + visible_smoke) * (edge * item_alpha);
}
