// 最近一层枝叶背后保留完整水景，用小画幅积分透光和覆盖率，淡出边缘不会从河水里拖出黑边。
shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform float aperture; // 贴水镜头的开孔程度。
uniform float reduced; // 小画幅采样策略。

// [leaf] 为当前镜片落点的颜色。收集预乘颜色与覆盖率，亮叶透过散焦圆盘后仍有发光感。
vec4 gather_leaf(vec4 leaf) {
	float highlight = smoothstep(.61,.957,dot(leaf.rgb,vec3(.316,.545,.139))); // 自然溢出的叶隙光。
	leaf.rgb *= 1.+highlight*.534;
	return leaf;
}

void fragment() {
	float edge = smoothstep(.052,.447,abs(UV.y-.5)); // 画幅外围的树梢更近。
	vec2 radius = vec2(.5625,1.)*(.0043+.0058*edge+.0089*aperture); // 近物光斑的归一化半径。
	vec4 leaf = gather_leaf(texture(TEXTURE,UV)); // 中心落点。
	vec2 axis = vec2(.9285,.3714); // 旋转内圈，减轻一维梳齿。
	for(int i=0;i<6;i++) {
		leaf += gather_leaf(texture(TEXTURE,UV+axis*radius*.496));
		axis = mat2(vec2(.5,.8660254),vec2(-.8660254,.5))*axis;
	}
	if (reduced<.5 || aperture>.61) {
		axis = vec2(.9945,-.1045);
		for(int i=0;i<12;i++) {
			leaf += gather_leaf(texture(TEXTURE,UV+axis*radius*.863));
			axis = mat2(vec2(.8660254,.5),vec2(-.5,.8660254))*axis;
		}
		leaf *= 1./19.;
	} else {
		leaf *= 1./7.;
	}
	COLOR = vec4(min(leaf.rgb,vec3(leaf.a*1.19)),leaf.a);
}
