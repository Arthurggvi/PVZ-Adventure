// 苹果刻面。局部切面随果实翻滚，主光与环境反射固定在战场空间。
// UV 存三个顶点的重心坐标前两项，顶点色存切面倾角和内部反光相位。
shader_type canvas_item;
#include "res://shaders/adventure/apple_gem_optics.gdshaderinc"

varying vec2 local_pos;
varying vec2 world_pos;
varying vec2 slope;
varying float cut;
varying float turn;

// 用二维刚体的横轴变换光线，暂停期间高光也停留在原来的位置。
void vertex() {
	vec2 basis = (CANVAS_MATRIX * MODEL_MATRIX)[0].xy; // 同步镜头和果体的实际朝向。
	magnification = length(basis);
	vec2 axis = normalize(basis); // 局部水平轴。
	mat2 frame = mat2(axis, vec2(-axis.y, axis.x));
	local_pos = VERTEX / 17.0;
	world_pos = frame * local_pos;
	slope = frame * (COLOR.rg * 2.0 - 1.0);
	cut = COLOR.b;
	turn = dot(axis, vec2(0.68, -0.73));
}

// 彩色火彩由各面的折射角驱动，避免整颗宝石同时变色。
vec3 spectrum(float phase) {
	return 0.55 + 0.45 * cos(6.283185 * (phase + vec3(0.0, 0.66667, 0.33333)));
}

void fragment() {
	vec2 p = local_pos;
	float rim = length(p);
	vec3 weights = vec3(UV, 1.0 - UV.x - UV.y);
	vec3 sizes = weights / max(fwidth(weights), vec3(0.0001));
	float seam = 1.0 - smoothstep(0.0, 0.75, min(sizes.x, min(sizes.y, sizes.z)));
	// 切面投影与内部第二次反射，明暗面之间保留锐利分界。
	vec2 half_vec = slope + world_pos * 0.14;
	float key = dot(half_vec, vec2(-0.64, -0.77));
	float bounce = dot(half_vec, vec2(0.82, -0.57));
	float mirror = sin(14.1 * cut + 5.0 * bounce + 1.65 * turn + 1.9 * p.y);
	float band = dot(world_pos, vec2(0.44, 0.9)) + 0.23 * bounce + 0.14 * cut;
	float beam = 1.0 - smoothstep(0.0, 0.055, abs(band + 0.43));
	float caustic = pow(max(0.0, mirror), 5.0);
	float energy = clamp(0.46 + 0.56 * key + 0.29 * mirror + 0.15 * (cut - 0.5)
		+ 0.24 * smoothstep(0.3, 0.96, world_pos.y) - 0.15 * rim, 0.0, 1.0);
	vec3 color = mix(shadow_tint.rgb, body_tint.rgb, smoothstep(0.0, 0.62, energy));
	color = mix(color, fire_tint.rgb, smoothstep(0.52, 1.0, energy));
	vec3 fire = spectrum(cut + 0.2 * turn + 0.25 * p.x - 0.17 * p.y);
	float brilliance = 0.18;
	if (mineral == 0) {
		// 黄金的明暗交界比透明晶体更硬。
		color = mix(color, fire_tint.rgb, 0.48 * smoothstep(0.38, 0.62, -band));
		color *= 0.81 + 0.19 * smoothstep(0.025, 0.13, abs(band - 0.04));
	} else if (mineral == 1) {
		// 翡翠的绿色透光，底部有一层明亮的内弧。
		float core = 1.0 - smoothstep(0.14, 0.96, length(p - vec2(-0.08, 0.22)));
		color += body_tint.rgb * (0.23 * core + 0.24 * caustic);
	} else if (mineral == 2) {
		// 红玛瑙层纹穿过多个刻面，在切面交界处稍有错位。
		float vein = sin(22.0 * length(p + vec2(0.46, -0.64)) - 1.4 * p.x + 0.8 * cut);
		color = mix(color, vec3(1.0, 0.48, 0.23), 0.34 * smoothstep(0.57, 0.98, vein));
		color.r += 0.18 * (1.0 - rim);
	} else if (mineral == 3) {
		// 黑曜石保持深色玻璃主体，只有少量镜面映出冷光。
		color = mix(shadow_tint.rgb, color, 0.48);
		color += vec3(0.21, 0.24, 0.38) * smoothstep(0.87, 0.99, mirror);
		brilliance = 0.40;
	} else if (mineral == 4) {
		color += vec3(0.04, 0.16, 0.2) * (1.0 - abs(p.y));
		color += vec3(0.04, 0.26, 0.25) * caustic;
	} else if (mineral == 5) {
		color += vec3(0.28, 0.02, 0.21) * (1.0 - rim * 0.72);
		color += vec3(0.2, 0.05, 0.2) * caustic;
	} else if (mineral == 6) {
		// 钻石亮面接近无色，暗面与腰棱发生色散。
		color = mix(color, fire, 0.57 * smoothstep(0.63, 0.98, abs(mirror)));
		color += vec3(0.22) * max(0.0, 1.0 - rim);
		color = mix(color, vec3(1.0), 0.72 * caustic);
		brilliance = 0.42;
	} else {
		// 欧泊显色层在乳白底下随角度游走。
		vec2 uv = p * 2.65 + vec2(0.66 * cut, 0.35 * turn);
		float flash = 0.19 * sin(uv.y * 2.3 + sin(uv.x)) + 0.32 * uv.x - 0.21 * uv.y;
		vec3 opal = spectrum(flash + 0.52 * turn + 0.28 * cut);
		color = mix(color, opal, 0.65 + 0.18 * mirror) + 0.13;
		color += 0.17 * smoothstep(0.48, 0.97, sin(6.0 * uv.y + 4.0 * uv.x + cut));
	}
	float spec = pow(max(0.0, 1.0 - length(half_vec + vec2(0.40, 0.52))), 5.5);
	float edge = smoothstep(0.80, 0.99, rim) * (0.25 + 0.28 * mirror);
	vec3 edge_color = mineral == 6 || mineral == 7 ? mix(vec3(1.0), fire, 0.6) : fire_tint.rgb;
	color += edge_color * (max(0.0, edge) + seam * (0.09 + 0.16 * cut) + brilliance * caustic);
	color += vec3(1.0, 1.0, 0.98) * (1.25 * spec + beam * (0.16 + cut * 0.25));
	NORMAL = normalize(vec3(slope, 0.55)); // 每一块冠面受战场灯照射，随翻滚改变反射角。
	float depth = clamp(0.85 - 0.58 * rim + 0.23 * (cut - 0.5), 0.08, 0.97); // 厚果心和薄肩的光程不同。
	vec3 tint = stone_color(NORMAL, depth, cut + 0.12 * turn); // 透射时沿用同一块冠面。
	vec3 glass = scene_glass(SCREEN_UV, SCREEN_PIXEL_SIZE, NORMAL, tint, depth, 0.94); // 折射的是真实战场，可看到错位的背景纹理。
	float clarity = mineral == 0 ? 0.28 : 0.64 - 0.32 * depth; // 实心黄金只借周围反射改变色温。
	reflectance = tint * 0.36;
	COLOR = vec4(mix(color, glass, clarity), 1.0);
}
