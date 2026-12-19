// 阳光落水投下的暖光与毁灭菇坑洞中的旋流。只处理活动物体下方的小块纹素。
shader_type canvas_item;
render_mode unshaded, blend_add;

varying vec4 shape; // X 为旋流相位，Y 为半径缩放，Z 为能量，W 为水涡标记。

void vertex() {
	shape = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 p = (UV*2.-1.)*shape.y; // 以中心半径计的位移。
	float r = max(length(p),.0001); // 轴心用小的正数约束方位。
	if (shape.w<.5) {
		float light = (1.-smoothstep(.08,1.,r))/(1.+7.*r*r); // 水体散射形成小而柔软的光池。
		COLOR=vec4(light*shape.z,.0,.0,1.);
	} else {
		float az = atan(p.y,p.x+.00001); // 旋涡的角坐标。
		float spin = shape.x-12.*r; // 内圈水线比外圈先转过。
		float tide = sin(az*3.+spin)+.57*sin(az*4.+spin*1.36)+.39*cos(az*7.+spin*2.4); // 不同相位的水股。
		float edge = r+.045*tide; // 分离的外轮廓。
		float well = 1.-smoothstep(.29,1.12,edge); // 深处变暗，周边透光。
		float foam = exp(-33.*abs(edge-.85))+.47*exp(-24.*abs(edge-.56)); // 双重气泡带。
		foam += smoothstep(.92,1.69,tide)*smoothstep(.16,.53,r)*(1.-smoothstep(.68,1.5,r));
		COLOR=vec4(.0,well,foam*(.69+.26*cos(az*2.-spin*.5)),1.)*vec4(shape.zzz,1.);
	}
}
