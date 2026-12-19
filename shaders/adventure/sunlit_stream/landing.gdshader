// 拿起卡片才会出现的两弯水线，手持期间整块移动棋盘只绘制一组实例。
shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform float second; // 当前水面时钟，暂停时停下。
varying vec4 cell; // 可落、选中、已有承托、暗部星点相位。

void vertex() {
	cell = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 p = UV*2.-1.; // 相对格心的坐标。
	float pulse = .5+.5*sin(second*4.13+cell.w); // 呼吸亮度。
	float radius = .714+.133*cell.z; // 已经有叶子的地方，水线移到叶缘以外。
	float r = length(p); // 归一化椭圆半径。
	float d = abs(r-radius); // 水线中心距离。
	float ends = smoothstep(.644-.61*max(cell.y,cell.z*cell.x),.976-.31*max(cell.y,cell.z*cell.x),abs(p.y)/max(.001,r)); // 平时仅显露上下的月牙。
	float shade = 1.-smoothstep(.018,.113,d); // 亮水面上的深色衬线。
	float arc = 1.-smoothstep(.005,.048+.013*cell.y,d); // 内圈。
	float edge = 1.-smoothstep(.0,.051,abs(d-.084-.031*pulse)); // 选中时的第二圈。
	float glow = .12+.477*cell.x+.25*cell.y+.136*cell.z*cell.x; // 弱水线提示几何，强水线才表示可以种下。
	vec3 ink = mix(vec3(.74,.978,.934),vec3(1.,.944,.569),max(cell.z,cell.y)); // 睡莲的受光边偏金。
	if (cell.y>.5 && cell.x<.5) {ink=vec3(1.,.667,.512);}
	vec3 rgb = mix(vec3(.035,.163,.175),ink,max(arc,edge*cell.y)); // 抵消水光与浮叶背景的明暗差。
	float alpha = (shade*.52+arc*.59+edge*cell.y*.58)*ends*glow; // 点击区域仍由原格子持有。
	COLOR = vec4(rgb,min(.974,alpha));
}
