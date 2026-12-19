// 萤火虫本体。羽翼分别按生长权重拍动，腹末保留一小段真实发光表面。
shader_type spatial;
render_mode unshaded,cull_disabled,shadows_disabled,fog_disabled;
varying float part; // 0 胸甲、1 发光器、2 翅。
varying float light; // 当只萤虫的闪光起伏。
void vertex() {
	part = UV2.x;
	light = INSTANCE_CUSTOM.x;
	if (part>1.5) {
		VERTEX.y += (.0078+.009*INSTANCE_CUSTOM.z)*UV2.y;
	}
}
void fragment() {
	float rim = 1.-abs(dot(normalize(NORMAL),VIEW)); // 壳面上的擦光。
	vec3 tint = COLOR.rgb+vec3(.032,.048,.076)*rim; // 近水侧的天空颜色。
	if (part>.5 && part<1.5) {
		tint += light*vec3(1.74,1.59,.591);
	} else if (part>1.5) {
		tint += vec3(.071,.139,.17)*rim+light*.127;
	}
	ALBEDO = tint;
}
