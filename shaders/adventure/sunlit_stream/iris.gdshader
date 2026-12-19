// 在低分辨率上对高对比亮边预滤波。后续圆形光圈跨过多个像素时不会跳过微小高光。
shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform vec2 pitch; // 该画布的像素步长。

void fragment() {
	vec2 a = pitch*vec2(.218,.393); // 旋转方格的两个轴。
	vec2 b = pitch*vec2(.393,-.218); // 维持等面积覆盖。
	vec3 v = texture(TEXTURE,UV).rgb*.28; // 中心样本。
	v += (texture(TEXTURE,UV+a).rgb+texture(TEXTURE,UV-a).rgb)*.18;
	v += (texture(TEXTURE,UV+b).rgb+texture(TEXTURE,UV-b).rgb)*.18;
	COLOR = vec4(v,1.);
}
