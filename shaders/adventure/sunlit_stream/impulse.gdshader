// 局部水波按实际影响面积光栅化。每枚实例的 CUSTOM 为前缘、波长、衰减后力度和扰动相位。
shader_type canvas_item;
render_mode unshaded, blend_add;
varying vec4 packet; // 统一换算到单位方形。
void vertex() {
	packet=INSTANCE_CUSTOM;
}
void fragment() {
	vec2 p = UV*2.-1.; // 归一化位置。
	float r = length(p); // 距入水点的半径。
	float t = (packet.x-r)/packet.y; // 落后于最前一道波的波长数。
	float mask = smoothstep(-.42,.05,t)*(1.-smoothstep(.84,1.,r))*smoothstep(.0,.084,r); // 内外边缘过渡。
	float phase = t*(5.1+.42*t)+packet.w; // 前端长波传播更快，短波跟在后面。
	float slope = cos(phase)*mask*exp(-.77*max(t,0.))*packet.z; // 波峰两侧相反的法线偏转，落后波峰的部分逐渐衰减。
	vec2 d = p/max(r,.0001)*slope; // 有符号的径向坡度。
	float offset = abs(slope); // 将坡度编码到可加的三个非负颜色分量中。
	COLOR = vec4(d+offset,offset,1.);
}
