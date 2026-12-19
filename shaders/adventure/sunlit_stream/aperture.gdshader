// 针对长条焦平面的小画幅景深。按离焦圈半径成环取样，亮边保留镜头光斑。
shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform float aperture; // 贴水权重。
uniform float curtain; // 出入亮雾或落入水下时的失焦量。
uniform float reduced; // 小画幅设备合并内环。

// [sample_color] 来自当前采样点，预滤后继续保留水面、透光树叶与露珠的高光。
vec4 ray(vec3 sample_color) {
	float weight = 1.+3.42*smoothstep(.751,.98,dot(sample_color,vec3(.31,.54,.15))); // 近似相机响应前的相对光强。
	return vec4(sample_color,1.)*weight;
}

void fragment() {
	float zone = abs(UV.y-.5-.032*aperture); // 焦外范围。
	float coc = smoothstep(.128-.08*aperture,.545,zone)*(.006+.013*aperture); // 最外圈半径。
	coc += .005*smoothstep(.33,.51,abs(UV.x-.5))*smoothstep(.21,.55,zone)+curtain*.017;
	vec4 light = ray(texture(TEXTURE,clamp(UV,vec2(0.),vec2(1.))).rgb); // 中心光线。
	if (coc>.0017) {
		vec2 disk = vec2(.5625,1.)*coc; // 长宽归一后是正圆。
		vec2 axis = vec2(.9537,.3007); // 内环错开外环齿位。
		for(int i=0;i<6;i++) { // 第一圈的六个落点。
			light += ray(texture(TEXTURE,clamp(UV+axis*disk*.438,vec2(0.),vec2(1.))).rgb);
			axis = mat2(vec2(.5,.8660254),vec2(-.8660254,.5))*axis;
		}
		if (reduced<.5 || coc>.009) {
			axis = vec2(1.,0.);
			for(int i=0;i<12;i++) { // 圆形外缘均匀覆盖。
				light += ray(texture(TEXTURE,clamp(UV+axis*disk*.864,vec2(0.),vec2(1.))).rgb);
				axis = mat2(vec2(.8660254,.5),vec2(-.5,.8660254))*axis;
			}
		}
	}
	COLOR=vec4(light.rgb/light.a,1.);
}
