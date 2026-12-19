// 在预滤后的溪面上聚合亮斑。显示画幅只读取一次积分结果，离焦与碎光使用同一预滤层。
shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform float aperture; // 微距时外圈扩散半径稍大。
uniform float reduced; // 小型设备合并内圈。

// [light] 取自预滤画面，连续压低林荫的贡献。
vec3 highlight(vec3 light) {
	return light*smoothstep(.579,.928,dot(light,vec3(.34,.5,.16)));
}

void fragment() {
	vec2 radius = vec2(.00513,.00912)*(1.+aperture*.417-.134*reduced); // 尺度按像面比例计算。
	vec2 d = vec2(.942,.3356); // 旋转外圈，避免与预滤网格对齐。
	vec3 sum = highlight(texture(TEXTURE,UV).rgb)*(reduced>.5?.219:.135); // 斑点中心的亮度。
	for (int i=0;i<8;i++) { // 等角采样外圈。
		sum += highlight(texture(TEXTURE,UV+radius*d).rgb)*.0415;
		d = vec2(d.x-d.y,d.x+d.y)*.70710678;
	}
	if (reduced<.5) {
		vec2 a = radius*vec2(.199,.394); // 内圈补色，不让高亮轮廓中空。
		vec2 b = radius*vec2(-.394,.199); // 正交的另一组落点。
		sum += (highlight(texture(TEXTURE,UV+a).rgb)+highlight(texture(TEXTURE,UV-a).rgb)+highlight(texture(TEXTURE,UV+b).rgb)+highlight(texture(TEXTURE,UV-b).rgb))*.021;
	}
	COLOR=vec4(sum,1.);
}
