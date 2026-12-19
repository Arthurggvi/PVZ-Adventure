// 热核、拖尾、环境烟与地面波纹共用一张实例面片。只读取自身 UV，不抓取战场画面。
shader_type canvas_item;
render_mode unshaded, blend_mix;

varying float mark;

void vertex() {
	mark = INSTANCE_CUSTOM.r * 8.0;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float edge = 1.0 - smoothstep(0.70, 1.0, r);
	vec3 pigment = COLOR.rgb;
	float opacity;
	float heat;
	if (mark < 0.5) {
		// 前端为灼热圆刃，后端收细。
		float front = smoothstep(-1.0, 0.45, p.x) * (1.0 - smoothstep(0.68, 1.0, p.x));
		float waist = 0.33 + smoothstep(-0.9, 0.62, p.x) * 0.67;
		float shell = abs(p.y) / waist;
		heat = exp(-shell * 8.0) * front;
		opacity = front * (exp(-shell * 3.2) + heat * 0.55) * (1.0 - smoothstep(0.67, 1.0, abs(p.y)));
	} else if (mark < 1.5) {
		// 主爆点的热晕中心较软。
		heat = exp(-dot(p,p) * 13.0);
		opacity = (0.66 * exp(-dot(p,p) * 2.3) + heat * 0.69) * edge;
	} else if (mark < 2.5) {
		// 波纹经过地面时保留一道较暗的外缘和两条细亮弧。
		float ridge = exp(-pow((r - 0.69) * 19.0, 2.0));
		float shoulder = exp(-pow((r - 0.60) * 11.0, 2.0));
		heat = ridge * 0.38;
		opacity = ridge + shoulder * 0.34;
	} else if (mark < 3.5) {
		// 菱形金箔劈出四个短尖。
		float diamond = abs(p.x) + abs(p.y);
		heat = exp(-diamond * 7.0);
		opacity = 1.0 - smoothstep(0.27, 0.93, diamond);
	} else if (mark < 4.5) {
		// 柔边烟卷留一点纸火的暗红，和白色花芯分开。
		float curls = 0.86 + 0.12 * sin((p.x - p.y) * 12.0 + sin(p.y * 7.0));
		heat = 0.0;
		opacity = exp(-r * r * 2.7) * edge * curls;
	} else {
		// 整轮牡丹的薄膜花瓣，中轴与卷起的金边层次分开。
		float a = atan(p.y, p.x + 0.00001);
		float fold = 0.5 + 0.5 * cos(a * 9.0 + r * 2.9);
		float silhouette = 0.33 + 0.55 * pow(fold, 0.65);
		float petal = (1.0 - smoothstep(silhouette - 0.07, silhouette, r))
			* smoothstep(0.17, 0.39, r) * (0.37 + fold * 0.63);
		float rim = exp(-pow((r - silhouette + 0.056) * 26.0, 2.0)) * pow(fold, 0.71);
		float radial_core = exp(-r * r * 32.0);
		heat = rim * 0.61 + radial_core;
		opacity = (petal * 0.51 + rim * 0.88 + radial_core * 0.78) * edge;
	}
	COLOR = vec4(mix(pigment, vec3(1.0, 0.979, 0.83), clamp(heat * 0.86, 0.0, 1.0)),
			clamp(opacity * COLOR.a, 0.0, 1.0));
}
