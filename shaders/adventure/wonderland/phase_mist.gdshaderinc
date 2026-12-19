// A shared surface feature, evaluated after the original native color and clipping.
uniform sampler2D phase_noise : repeat_enable, filter_linear;
uniform float phase_clock = 0.0;
uniform vec3 phase_mist_state = vec3(0.0);
varying vec2 phase_world;
// Face identity is authored in the native texture/atlas coordinate system.
uniform vec4 phase_face_region = vec4(0.0);
// Canonical source UV remains stable when native parts are packed into a shared atlas.
uniform vec4 phase_face_uv_map = vec4(1.0, 1.0, 0.0, 0.0);
uniform bool phase_face_mask_enabled = false;
uniform sampler2D phase_face_mask : repeat_disable, filter_linear;

float identity_hash(vec2 cell) {
	vec3 q = fract(vec3(cell.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float identity_coverage(vec2 uv, float noise_value) {
	uv = uv * phase_face_uv_map.xy + phase_face_uv_map.zw;
	if (phase_face_mask_enabled) {
		return smoothstep(0.18, 0.74, texture(phase_face_mask, uv).r);
	}
	if (phase_face_region.z < 0.0) {
		return 1.0;
	}
	if (phase_face_region.z <= 0.0 || phase_face_region.w <= 0.0) {
		return 0.0;
	}
	float dist = length((uv - phase_face_region.xy) / phase_face_region.zw);
	return 1.0 - smoothstep(0.87, 1.04, dist + (noise_value - 0.5) * 0.13);
}

// Low-frequency, spatially staggered damage to a lost identity; no full-screen strobe.
vec3 identity_void(float detail, float fine, float source_luma) {
	vec2 sector = floor(phase_world / 92.0);
	float seed = identity_hash(sector + vec2(17.0, 3.0));
	float pulse_time = phase_clock * 0.64 + seed * 7.0;
	float event_id = floor(pulse_time);
	float age = fract(pulse_time);
	float gate = step(0.26, identity_hash(sector + event_id * vec2(3.0, 7.0))) * (1.0 - smoothstep(0.095, 0.15, age));
	vec2 cell = floor(phase_world / vec2(3.5, 2.0));
	float line = identity_hash(vec2(cell.y, event_id + seed * 61.0));
	float block = step(0.66, identity_hash(cell + vec2(event_id * 7.0, seed * 41.0)));
	float smear = gate * step(0.66, line) * block;
	float residue = gate * step(0.89, identity_hash(sector + event_id * 11.0)) * smoothstep(0.75, 0.95, source_luma) * 0.14;
	float dark = 0.011 + fine * 0.018 + detail * 0.022;
	return vec3(dark + smear * 0.41 + residue);
}

vec4 phase_surface(vec4 base, vec2 uv) {
	// 两个相位组沿用同一段体表渐变，完全实体化时直接使用原画。
	float amount = mix(phase_mist_state.x, phase_mist_state.y,
		smoothstep(0.0, 0.25, phase_clock - phase_mist_state.z));
	if (amount < 0.001 || base.a < 0.002) {
		return base;
	}
	// 体表底雾连续穿过衣物和护甲，肩臂边缘的雾卷沿原生姿态向外散开。
	vec2 mist_uv = vec2(phase_world.x + phase_world.y * 0.24, phase_world.y) / vec2(198.0, 137.0); // 各身体部件共用的采样坐标。
	vec2 rise = vec2(-0.078, 0.28) * phase_clock; // 向肩部缓慢涌动，竖直分量约每秒 38 个世界像素。
	float billow = texture(phase_noise, mist_uv + rise).r; // 体表大块烟雾的起伏。
	// 细雾跟随底雾错开卷动，持续改变雾团轮廓。
	float eddy = texture(phase_noise, mist_uv * vec2(1.60, 1.30) + rise * vec2(0.68, 1.08)
		+ vec2((billow - 0.5) * 0.37, billow * 0.14)).r;
	float flow = mix(billow, eddy, 0.24); // 两个尺度共同决定的局部雾量。
	float density = smoothstep(0.20, 0.75, flow); // 大范围底雾的明度起伏。
	float curl = smoothstep(0.43, 0.76, flow) * mix(0.38, 1.0, smoothstep(0.32, 0.69, eddy)); // 密处可辨认的流动亮部。
	float lum = dot(clamp(base.rgb, vec3(0.0), vec3(1.0)), vec3(0.2126, 0.7152, 0.0722)); // 原画明度负责形体与装备辨识。
	float ink = 0.079 + lum * 0.76; // 用原画的明暗支撑衣纹、植物轮廓和护甲结构。
	vec3 body_tone = ink * vec3(0.95, 1.0, 1.05); // 迷雾化身体的冷灰基调。
	vec3 vapor = mix(body_tone, vec3(0.82, 0.88, 0.92), density * 0.20 + curl * 0.36); // 让流向可见，保留衣纹和装备明暗。
	float coverage = 0.675 + (1.0 - lum) * 0.16 + density * 0.11; // 保留原画描边和内侧的半透感。
	float face = identity_coverage(uv, billow); // 黑面区沿用原始纹理的遮罩范围。
	if (face > 0.001) {
		vapor = mix(vapor, identity_void(density, eddy, lum), face);
		coverage = mix(coverage, 0.985, face);
	}
	// 以原画透明度裁剪体表雾，透明像素和身体部件之间的空隙仍然透出棋盘。
	return vec4(mix(base.rgb, vapor, amount), base.a * mix(1.0, coverage, amount));
}
