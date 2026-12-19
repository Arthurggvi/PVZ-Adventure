// 单片沿弹道拉长的晶体。截面内的斜切面折射实景，轮廓外没有绘制。
shader_type canvas_item;
#include "res://shaders/adventure/apple_gem_optics.gdshaderinc"

varying float spin; // 果体翻滚弧度。
varying float span; // 前 72 像素的展开距离。
varying float retract; // 从命中到收束的进度。

void vertex() {
	spin = COLOR.r * TAU;
	span = COLOR.g * 72.0;
	retract = COLOR.b;
	magnification = length((CANVAS_MATRIX * MODEL_MATRIX)[0].xy);
}

void fragment() {
	float length_left = 1.0 - smoothstep(0.0, 1.0, retract); // 碰撞后沿已飞过的路径收回。
	float u = UV.x / max(length_left, 0.001); // 果心为零，当前尾尖为一。
	float v = 2.0 * UV.y - 1.0; // 到抛物线中轴的有符号距离，以果体半径为单位。
	float fan = smoothstep(8.0, 72.0, span); // 刚出膛时截面逐渐展开。
	float radius = pow(max(0.0, 1.0 - u), 0.82) * (0.58 + 0.42 * fan); // 从腰棱连续收窄到一个尖端。
	float width_aa = max(0.001, 0.64 * fwidth(v)); // 保留一个屏幕像素的边界过渡。
	vec2 grad = vec2(dFdx(v), dFdy(v) * sign(dFdy(SCREEN_UV.y))); // 此处弧线在画布上的横截面朝向。
	if (u >= 1.0 || abs(v) >= radius + width_aa) {
		discard;
	}
	vec2 across = grad / max(0.0001, length(grad)); // 沿弧线转向的截面轴。
	vec2 along = vec2(across.y, -across.x); // 从果心指向尾尖的切向。
	float y = clamp(v / max(radius, width_aa), -1.0, 1.0); // 锥形截面内部的归一化位置。
	float edge = smoothstep(0.66, 1.0, abs(y)); // 两侧切角随截面变薄而变窄。

	// 两组斜切面共用一条外轮廓。晶面随果体转动改变法线，尾部沿切口分段隐去。
	float phase = spin * 2.0 + 0.71 * float(mineral); // 各种矿物的离手朝向。
	float slice = UV.x * (2.3 + 1.1 * UV.x) - spin / PI + 0.35 * y; // 近处切面较宽，远端逐渐变短。
	float side = fract(slice) - 0.5; // 当前切面的局部纵向坐标。
	float split = smoothstep(-0.045, 0.045, abs(side) * 2.0 - 0.47 + 0.45 * y); // 斜切后露出的次面。
	float tilt = 0.46 * sin(phase - PI * floor(slice)) + 0.58 * (split - 0.5); // 每个断面的纵向倾角。
	float bank = 0.49 * y + 0.35 * (split - 0.5) + 0.33 * y * edge; // 圆弧侧壁在最外缘掠过视线。
	vec3 n = normalize(vec3(across * bank + along * tilt, 0.76 - 0.33 * edge)); // 用真实空间法线同时计算场景反射和点光。
	float depth = (0.14 + 0.74 * split) * (1.0 - 0.83 * edge) * (1.0 - 0.54 * u); // 远端和侧面更通透。
	vec3 tint = stone_color(n, depth, 0.22 * u + 0.065 * y); // 果体同源矿物色。
	vec3 glass = scene_glass(SCREEN_UV, SCREEN_PIXEL_SIZE, n, tint, depth, 0.43); // 沿当前切面折射身后的战场。
	float silhouette = 1.0 - smoothstep(radius - width_aa, radius + width_aa, abs(v)); // 唯一的收尖轮廓。
	float fade = 1.0 - smoothstep(0.13, 1.0, u + 0.11 * split * u); // 尾端按切面消散。
	float opacity = silhouette * fade * smoothstep(8.0, 34.0, span) * (1.0 - retract * retract); // 离手与命中均无截断。
	NORMAL = n;
	reflectance = tint * 0.87;
	COLOR = vec4(glass, opacity * (0.79 + 0.13 * split));
}
