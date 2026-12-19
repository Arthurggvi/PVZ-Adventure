// 霓虹激荡的湿地倒影。UV 为连续的逻辑格坐标，只在本次波及的地块上绘制。
shader_type canvas_item;
render_mode unshaded, blend_add;

// 落锤后的秒数、低音包络、碎拍亮度。
uniform vec3 cue = vec3(0.0);
// 每次下砸改变两座波峰的朝向。
uniform float phase = 0.0;

// 亮边和雾光共用同一条波脊，距离单位为格。
float ridge(float distance_to_edge, float width) {
	float q = distance_to_edge / width;
	return exp2(-q*q);
}

void fragment() {
	vec2 p = UV; // 甲板上的连续落点坐标。
	float t = cue.x; // 战斗时钟。
	float angle = atan(p.y, p.x + 0.0001); // 每条径向水线的方向。
	vec3 cyan = vec3(0.025, 0.73, 1.0); // 招牌的冷光灯管。
	vec3 rose = vec3(1.0, 0.044, 0.46); // 玫红背光。
	vec3 gold = vec3(1.0, 0.59, 0.15); // 落锤的一瞬保留灯泡的暖色。
	float sweep = sin(phase + angle*2.0 - t*6.0); // 双峰绕着砸点扫过。
	float radius = length(p); // 以格为单位的波前半径。
	float r = mix(radius, max(abs(p.x),abs(p.y)), 0.38) + 0.035*sweep; // 贴合九格的圆角外沿。
	float ripple = sin(angle*13.0 + t*24.0) + 0.6*sin(angle*23.0 - t*17.0 + phase); // 水缘细小参差。
	float front = r - 1.68*(1.0-exp(-t*8.7)) + 0.014*ripple; // 外缘先快后慢。
	float echo = r - 1.53*(1.0-exp(-max(t-0.079,0.0)*6.6)) - 0.015*ripple; // 玫色跟波。
	float edge = 1.0 - smoothstep(1.32,1.50,max(abs(p.x),abs(p.y))); // 外缘平滑隐入环境。
	float arc = 0.67 + 0.26*sweep + 0.07*ripple; // 亮弧环绕移动。
	vec3 rim = mix(cyan,vec3(0.45,0.12,1.0),smoothstep(-0.6,1.0,sweep)); // 冰蓝到靛紫。
	vec3 light = (rim*(0.35*ridge(front,0.13)+1.04*ridge(front,0.032))
			+ vec3(0.72,0.93,1.0)*ridge(front,0.011))*arc*(1.0-smoothstep(0.12,0.51,t));
	light += rose*(0.19*ridge(echo,0.12)+0.8*ridge(echo,0.021))*(1.1-arc*0.52)
			*smoothstep(0.075,0.14,t)*(1.0-smoothstep(0.21,0.64,t));
	light *= edge;

	// 喷流根部、纵向碎影与最后一圈落水涟漪，以实际格心为原点。
	vec2 cell = floor(p + 0.5); // 喷口所在格。
	vec2 local = p - cell; // 相对喷口的坐标。
	float crest = sin(phase + 2.0*atan(cell.y,cell.x+0.0001)); // 与空中喷口一致的起伏。
	float age = t - step(0.5,length(cell))*(0.116*length(cell)+0.019*crest); // 喷口启动后的秒数。
	float power = smoothstep(-0.038,0.018,age)*(1.0-smoothstep(0.10,0.49,age)); // 喷口残光。
	float ring = length(local*vec2(1.0,1.27)); // 水体贴地时的扁椭圆。
	float fringe = sin(local.y*119.0 + phase - 13.0*t) + sin(local.y*53.0 + t*18.0); // 湿地横向断纹。
	float wet = ridge(local.x+0.021*fringe,0.112)*ridge(local.y-0.14,0.215)
			*smoothstep(-0.05,0.02,local.y)*(1.0-smoothstep(0.27,0.48,local.y)); // 亮线向镜头拖出倒影。
	vec3 pool = mix(rose,cyan,smoothstep(-0.65,0.65,crest)); // 两组喷口错色相映。
	light += power * (pool*(0.42*ridge(ring,0.256)+wet*(0.5+0.24*fringe))
			+ vec3(0.78,0.99,1.0)*ridge(local.x,0.24)*ridge(local.y,0.029));
	float rebound = age-0.41; // 光滴落水后向外荡开。
	light += pool*ridge(ring - rebound*0.91,0.019)*0.48*smoothstep(0.0,0.09,rebound)
			*(1.0-smoothstep(0.12,0.46,rebound))*(0.78+0.31*fringe);

	// 先出现暖白接触闪光，极细的水平耀斑在喷泉展开前退去。
	light += exp(-t*13.7) * (gold*(1.32*ridge(radius,0.47)+1.24*ridge(p.y,0.04)*ridge(p.x,1.03))
			+ vec3(1.6,1.4,1.12)*ridge(radius,0.21));
	COLOR = vec4(light*(0.9+cue.y*0.19+cue.z*0.17), 1.0);
}
