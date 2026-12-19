shader_type canvas_item;
#include "res://shaders/adventure/wonderland/phase_mist.gdshaderinc"

// 青白配色保留原画透明度、五官和原生明暗。
uniform bool tint_jade = false;
// 左、右两眼各自外移的纹理像素数。
uniform vec2 eye_outsets = vec2(0.0);
// 原生眨眼帧，仅使用右侧眼睑的墨线浓度。
uniform sampler2D wink_ink : source_color, filter_linear, repeat_disable;
// 延续实战的环境、受击和转职状态色。
varying vec4 surface_modulate;

void vertex() {
	phase_world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	surface_modulate = COLOR;
}

// 在原生右眼范围内从上下果皮补色，然后从闭眼帧提取墨线。
vec3 closed_eye(vec2 point, vec3 color, vec3 brow, vec3 cheek) {
	vec2 pixel = point - vec2(0.5); // 原画整数坐标对应的像素中心。
	float left = mix(53.65, 54.68, smoothstep(30.45, 32.15, pixel.y)); // 上方去除右眼旧轮廓，下方避开左眼内侧墨线。
	left += 0.85 * max(26.5 - pixel.y, 0.0) + 0.58 * max(pixel.y - 32.0, 0.0);
	float right = 69.5 - 0.95 * max(29.0 - pixel.y, 0.0) - 1.05 * max(pixel.y - 34.0, 0.0);
	float eye = smoothstep(left - 0.52, left + 0.52, pixel.x) * (1.0 - smoothstep(right - 0.22, right + 1.7, pixel.x));
	eye *= smoothstep(21.6, 23.7, pixel.y) * (1.0 - smoothstep(37.4, 40.1, pixel.y));
	float dark = 1.0 - smoothstep(0.86, 0.975, color.g); // 收掉旧眼眶及墨线的过渡像素。
	float pale = smoothstep(0.16, 0.55, color.b); // 擦除旧眼白时让边缘的金色果皮透出。
	vec2 center = (pixel - vec2(62.1, 31.0)) / vec2(8.1, 7.0); // 旧眼珠所在的区域完整铺回果皮。
	eye *= max(max(dark, pale), 1.0 - smoothstep(0.55, 0.93, length(center)));
	vec3 skin = mix(brow, cheek, clamp((point.y - 23.5) / 18.0, 0.0, 1.0));

	vec2 lid_point = point - vec2(37.0, 22.8); // 右眼闭合笔触在原生 35×20 眼睑帧中的位置。
	vec4 lid = texture(wink_ink, lid_point / vec2(35.0, 20.0));
	float ink = lid.a * (1.0 - smoothstep(0.28, 0.82, lid.g));
	ink *= smoothstep(17.5, 19.1, lid_point.x) * (1.0 - smoothstep(31.0, 33.0, lid_point.x));
	ink *= smoothstep(4.6, 5.7, lid_point.y) * (1.0 - smoothstep(9.6, 11.2, lid_point.y));
	return mix(mix(color, skin, eye), vec3(0.21, 0.135, 0.055), ink);
}

void fragment() {
	vec4 art = texture(TEXTURE, UV); // 原生果皮或闭眼裁片。
	if (eye_outsets.x > 0.0) {
		vec2 point = UV / TEXTURE_PIXEL_SIZE; // 只重采样原画的眼区。
		float rows = smoothstep(20.0, 24.0, point.y) * (1.0 - smoothstep(41.0, 46.0, point.y));
		float columns = smoothstep(29.0, 37.0, point.x) * (1.0 - smoothstep(74.0, 82.0, point.x));
		float bridge = clamp((point.x - 53.5) / 6.0, 0.0, 1.0); // 连续拉开两眼之间的果皮，采样坐标不回折。
		float shift = mix(eye_outsets.x, -eye_outsets.y, bridge) * rows * columns;
		vec2 eye_point = point + vec2(shift, 0.0); // 右眼和闭眼笔触共用原画坐标。
		vec4 shifted = texture(TEXTURE, eye_point * TEXTURE_PIXEL_SIZE);
		// 内置 TEXTURE 必须在 fragment 内直接取样；传入 sampler 参数会触发兼容渲染器编译错误。
		vec3 fruit = shifted.rgb;
		vec2 pixel = eye_point - vec2(0.5); // 保持原眼区判定与纹理采样次数。
		if (pixel.x >= 52.5 && pixel.x <= 73.0 && pixel.y >= 22.0 && pixel.y <= 41.0) {
			vec3 brow = texture(TEXTURE, vec2(eye_point.x, 23.5) * TEXTURE_PIXEL_SIZE).rgb; // 上方连续果皮。
			vec3 cheek = texture(TEXTURE, vec2(max(eye_point.x, 56.3), 41.5) * TEXTURE_PIXEL_SIZE).rgb; // 下方干净果皮。
			fruit = closed_eye(eye_point, shifted.rgb, brow, cheek);
		}
		art.rgb = mix(art.rgb, fruit, shifted.a); // 果身透明轮廓继续使用原画。
	}
	if (tint_jade) {
		float pigment = smoothstep(0.09, 0.32, min(art.r, art.g) - art.b) * smoothstep(0.08, 0.24, art.g); // 分开果皮及偏中性的墨线、眼白。
		float shade = art.g; // 果皮从星角内侧的深青过渡到亮面和白色高光。
		vec3 jade = mix(vec3(0.055, 0.22, 0.25), vec3(0.12, 0.53, 0.58), smoothstep(0.27, 0.73, shade));
		jade = mix(jade, vec3(0.43, 0.82, 0.82), clamp((shade - 0.73) / 0.145, 0.0, 1.0));
		jade = mix(jade, vec3(0.97, 1.0, 0.98), smoothstep(0.83, 0.97, shade));
		art.rgb = mix(art.rgb, jade, pigment);
	}
	COLOR = phase_surface(art * surface_modulate, UV);
}
