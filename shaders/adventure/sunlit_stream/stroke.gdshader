// 竹竿、描边和扎线使用同一支圆头笔。按屏幕导数覆盖边缘，缩小到水中倒影时仍保留细高光。
shader_type canvas_item;

varying vec2 local; // 笔画中心为原点，单位为原画像素。
varying vec2 half_size; // 原直线半长及笔画半径，不含抗锯齿外沿。

void vertex() {
	half_size = INSTANCE_CUSTOM.xy;
	local = (UV-.5) * (2.*vec2(half_size.x+half_size.y,half_size.y)+4.);
}

void fragment() {
	vec2 radial = vec2(max(abs(local.x)-half_size.x,.0),local.y); // 沿线投影，越过端点时自然过渡到圆弧。
	float edge = length(radial)-half_size.y; // 到边缘的有符号距离。
	float pixel = max(.0001,length(vec2(dFdx(local.y),dFdy(local.y)))); // 将边缘控制在一个屏幕像素内。
	COLOR.a *= clamp(.5-edge/pixel,.0,min(1.,2.*half_size.y/pixel));
}
