// 这块透明小画幅只含当帧的三维豆娘。用四个交错采样留住不到一个像素的细足和尾环。
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform float contact; // 腹部接近叶面的程度，飞远后不投下这片短影。

void fragment() {
	vec2 dx = dFdx(UV)*.317; // 屏幕像素在小镜头内的横向宽度。
	vec2 dy = dFdy(UV)*.317; // 纵向采样半径。
	vec4 body = texture(TEXTURE,UV+dx+dy*.48)+texture(TEXTURE,UV-dx-dy*.48); // 两组互相垂直的样本。
	body += texture(TEXTURE,UV+dy-dx*.48)+texture(TEXTURE,UV-dy+dx*.48);
	body *= .25;
	body.rgb = min(body.rgb,vec3(body.a)); // 清空水面以外的颜色残值。
	if (contact>.001) {
		vec2 foot = UV-vec2(-.018,.043); // 沿叶面的虚焦投影。
		float shade = texture(TEXTURE,foot+dx*1.73).a+texture(TEXTURE,foot-dx*1.73).a; // 细足接近叶面时影子收紧。
		shade += texture(TEXTURE,foot+dy*1.74).a+texture(TEXTURE,foot-dy*1.74).a;
		body += vec4(.014,.066,.126,1.)*(1.-body.a)*contact*.105*shade;
	}
	COLOR = body;
}
