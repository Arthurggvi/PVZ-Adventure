shader_type canvas_item;
render_mode unshaded;

uniform vec4 cloth : source_color;
uniform vec4 metal : source_color;
uniform vec4 light_ink : source_color;
uniform int trim = 0;
uniform bool back_ink = true;
uniform bool flip_texture = false;
uniform bool effects = true;
uniform vec4 weights = vec4(1.0);
uniform vec2 light_point = vec2(0.5, 0.51);
uniform float focus : hint_range(0.0, 1.0) = 0.0;
uniform float travel : hint_range(0.0, 1.0) = 1.0;
uniform float contact : hint_range(0.0, 1.0) = 0.0;

varying vec3 projected_uv;
varying vec4 ink;

void vertex() {
	// 以四个角的倒深度透视插值，一张纸只有一块印面。
	float top = mix(weights.x, weights.y, UV.x);
	float bottom = mix(weights.w, weights.z, UV.x);
	float depth = mix(top, bottom, UV.y);
	projected_uv = vec3(UV * depth, depth);
	ink = COLOR;
}

float ruled(float distance, float inset, float width) {
	return 1.0 - smoothstep(width * 0.46, width + 0.42, abs(distance - inset));
}

void fragment() {
	vec2 uv = projected_uv.xy / max(projected_uv.z, 0.001);
	vec2 art_uv = vec2(flip_texture ? 1.0 - uv.x : uv.x, uv.y);
	vec4 art = texture(TEXTURE, art_uv);
	vec3 paper = art.rgb;
	// 物理三比二比例的纸面，线宽在四边保持一致。
	vec2 at = uv * vec2(350.0, 525.0);
	vec2 sides = min(at, vec2(350.0, 525.0) - at);
	float edge = min(sides.x, sides.y);
	float outer = ruled(edge, 3.5, 1.25);

	if (back_ink) {
		float grain = dot(art.rgb, vec3(0.25, 0.64, 0.11));
		float pressed = smoothstep(0.27, 0.72, grain);
		vec3 dyed = cloth.rgb * (0.40 + grain * 2.65);
		paper = mix(art.rgb, dyed, 0.81);
		paper = mix(paper, metal.rgb * (0.45 + grain * 0.72), pressed * 0.82);

		// 普通战单线，精英双线，事件断续细线，铁匠直角包边，商店细刻痕。
		float inner = ruled(edge, 9.0, 0.81);
		float mark = 0.0;
		float corner = 1.0 - smoothstep(49.0, 54.0, max(sides.x, sides.y));
		float along = sides.y < sides.x ? at.x : at.y;
		if (trim == 1) {
			mark = inner * 0.65;
		} else if (trim == 2) {
			mark = inner * (1.0 - smoothstep(0.38, 0.53, fract(along / 46.0))) * 0.54;
		} else if (trim == 3) {
			mark = ruled(edge, 8.0, 2.2) * corner * 0.90;
		} else if (trim == 4) {
			mark = inner * 0.38 + ruled(edge, 13.0, 0.70) * corner * 0.90;
		}
		paper = mix(paper, metal.rgb * 0.63, clamp(outer * 0.50 + mark * 0.76, 0.0, 1.0));

		if (effects && focus > 0.001) {
			// 窗光斜着越过压纹，指针只改变它落在纸上的位置。
			float ray = (uv.y - light_point.y) * 0.89 + (uv.x - light_point.x) * 0.49;
			float reflection = exp(-ray * ray * 18.0);
			float glaze = (0.035 + pressed * 0.066) * reflection;
			float lap = 0.0;
			if (sides.y <= sides.x) {
				lap = at.y < 262.5 ? at.x : 875.0 + 350.0 - at.x;
			} else {
				lap = at.x > 175.0 ? 350.0 + at.y : 1750.0 - at.y;
			}
			float run = abs(fract(lap / 1750.0 - travel + 0.5) - 0.5);
			float grade = smoothstep(0.0, 0.09, travel) * (1.0 - smoothstep(0.79, 1.0, travel));
			float spark = exp(-run * run * 288.0) * grade;
			float falloff = exp(-run * run * 94.0) * grade;
			vec3 shine = light_ink.rgb;
			if (trim == 2) {
				shine = mix(shine, vec3(0.62, 0.84, 0.91), 0.28 + 0.25 * sin(travel * 6.283));
			}
			paper += shine * focus * (glaze + outer * (0.15 + spark * 0.51)
				+ ruled(edge, 4.7, 3.8) * falloff * 0.10);
		}
	}
	if (effects && contact > 0.001) {
		// 触桌高光只在真实纸边及最靠近边缘的几像素。
		paper += light_ink.rgb * contact * (outer * 0.27 + (1.0 - smoothstep(1.0, 12.0, edge)) * 0.045);
	}
	COLOR = vec4(paper * ink.rgb, art.a * ink.a);
}
