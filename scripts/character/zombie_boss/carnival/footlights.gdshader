// 两盏实景追光、台下条灯和兔子放映机。在演员与战斗预警之前曝光，留出整块读棋区域。
shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;

uniform vec4 sources; // 真实三维灯筒的左右镜片投影。
uniform vec3 carousel; // 遥控器失控后的刀片、冷雾和金杯色片。
uniform vec4 light; // 鼓点、停顿、版画强度、锤击。
uniform vec4 baton; // 拍位、两小节横扫、高频、下肢力度。
uniform vec4 booth; // 放映机的出光口、通电量、左右屏滑开的行程。

uniform vec4 parquet; // 棋盘原点、每格在中排的间距。
uniform vec3 grid; // 列数、行数和远小近大的收分系数。
uniform vec4 ripple; // 台板落点、受击秒数、力度。

// 由 [param p] 反解斜台的行列，与原生估算格心和格边使用相同的透视收分。
vec2 cell_at(vec2 p) {
	vec2 q = (p-parquet.xy)/parquet.zw; // 暂时去掉木格尺寸。
	float b = 1.0-grid.z; // 纵向二次方程的一次项系数。
	float row = 2.0*q.y/(b+sqrt(max(0.0,b*b+4.0*grid.z*q.y/grid.y))); // 有理化以后兼容零收分。
	float col = (q.x-0.5*grid.x)/(1.0+grid.z*(row/grid.y-0.5))+0.5*grid.x; // 在实际纵深处反推横向位置。
	return vec2(col,row);
}

// [param p] 与 [param src] 相对剧院左上角。[param end] 为地面灯位，[param width] 为锥底半宽。
// 返回锥内浓度、灯碗的反射与灯口散射。遮扉边缘和渐消的体积雾同轴。
vec3 cone(vec2 p, vec2 src, vec2 end, float width) {
	vec2 ray = end-src; // 灯筒的视轴。
	vec2 q = p-src; // 采样点到光源的位移。
	float dist = max(1.0,dot(ray,ray)); // 光锥的长度平方。
	float t = dot(q,ray)/dist; // 把取样点投影到光轴。
	float across = (q.x*ray.y-q.y*ray.x)*inversesqrt(dist); // 垂直于光轴的亮度截面。
	float x = across/(8.0+width*max(0.0,t)); // 光束半径从灯罩向外扩张。
	float span = smoothstep(0.0,0.04,t)*(1.0-smoothstep(0.71,1.13,t)); // 尾端雾化。
	float leaf = 1.0-smoothstep(0.89,1.01,abs(x)); // 遮光片留下硬的外缘。
	float dust = 0.87+0.064*sin(x*36.0+baton.x*0.97)+0.082*cos(x*16.0-baton.x*0.36); // 连续的亮纱，禁止逐像素白噪声。
	float air = span*(0.144*leaf+0.46/(1.0+7.0*x*x))*dust/(0.39+t*t*2.8); // 近亮远暗。
	float lamp = 1.0/(1.0+dot(q,q)*0.0043); // 镜片和四周辉光。
	float glint = 1.0/(1.0+0.00028*q.x*q.x+0.32*q.y*q.y); // 横向高光。
	return vec3(air,lamp,glint);
}

void fragment() {
	vec2 p = UV*vec2(1600.0,946.0)-vec2(0.0,64.0); // 战斗画布坐标。
	float beat = baton.x; // 绝对拍线。
	float bar = mod(beat,8.0); // 舞步的前脚和后脚。
	float y = p.y-360.0; // 棋盘相对台口的位置。
	float edge = abs(p.x-800.0); // 两厢与中线的距离。
	float fever = light.x+0.33*light.w; // 一次重音。
	float bloom = (0.48+0.48*baton.w+fever*0.61)*(1.0-light.y*0.79); // 台词留白时收暗全架。
	vec3 scarlet = vec3(1.0,0.024,0.067); // 灯柱里渗出的红。
	vec3 flame = vec3(1.0,0.57,0.265); // 钨丝灯焰。
	scarlet = mix(scarlet,vec3(0.044,0.62,1.0),carousel.y);
	flame = mix(flame,vec3(0.24,0.95,1.0),carousel.y);
	scarlet = mix(scarlet,vec3(1.0,0.49,0.011),carousel.z*0.82);
	bloom *= 1.0+0.39*carousel.x+0.15*carousel.y;
	vec3 pearl = vec3(1.0,0.884,0.73); // 出光口最亮的奶油色。
	vec3 spill = vec3(0.0); // 落在舞台空气上的光。
	float alpha = 0.0; // 不覆盖真实台下演员。
	if (p.y<410.0) {
		float fan = 180.0+324.0*baton.y; // 可交叉的摇头灯。
		fan = mix(fan,-389.0,carousel.x);
		fan = mix(fan,518.0,carousel.z);
		float roll = 114.0*sin(beat*0.785398); // 两灯一同扫过的偏心量。
		float open = 32.0+23.0*fever+17.0*baton.z-18.0*carousel.x+63.0*carousel.y; // 收口随镲片和重音打开。
		vec3 a = cone(p,sources.xy,vec2(800.0-fan+roll,354.0),open); // 左灯打向对侧。
		vec3 b = cone(p,sources.zw,vec2(800.0+fan+roll,354.0),open); // 右灯反扫。
		vec3 top = a+b; // 灯碗的散光。
		vec3 warm = mix(scarlet,flame,0.17+0.61*light.z+0.15*fever); // 纸白间奏的射灯转暖。
		spill += (a.x*mix(warm,pearl,0.23)+b.x*warm)*(0.43+fever*0.13);
		spill += (top.y*1.82+top.z*0.42)*pearl+top.y*scarlet*1.54;
		vec2 side = vec2(edge,p.y); // 两侧台唇向上打的背光。
		float spread = 328.0+124.0*cos(bar*0.785398)+169.0*booth.w; // 乐句内的开合。
		vec3 back = cone(side,vec2(611.0,319.0),vec2(spread,-62.0),56.0); // 第二束沿布景侧边切出轮廓。
		spill += (back.x*0.51+back.y*1.19+back.z*0.47)*mix(scarlet,pearl,light.z*0.57);
		float rim = 1.0/(1.0+0.005*(p.y-323.0)*(p.y-323.0)); // 台沿灯。
		spill += scarlet*rim*(0.042+0.28*fever);
		spill *= bloom*(1.0-smoothstep(325.0,409.0,p.y));
		if (booth.z>0.0) {
			vec3 beam = cone(p,booth.xy,vec2(851.0,172.0),127.0); // 从导播的左盘打出一束倒三角胶片光。
			spill += pearl*booth.z*(beam.x*0.218+beam.y*2.44+beam.z*0.29)*(1.0-0.86*light.y);
		}
		alpha = clamp(0.089*length(spill)+0.12*light.y,0.0,0.47)*(1.0-smoothstep(335.0,399.0,p.y));
	}
	if (y>0.0) {
		vec2 cell = cell_at(p); // 每格同时作为一块实木琴键。
		if (cell.x>=0.0 && cell.x<grid.x && cell.y>=0.0 && cell.y<grid.y) {
			vec2 key = floor(cell); // 交流点亮黑键、红键。
			float pitch = abs(key.x-4.0)+0.59*key.y; // 按半音阶从中间向两翼推开。
			float chased = 1.0-smoothstep(0.12,1.22,abs(mod(beat*2.0-pitch+4.0,8.0)-4.0)); // 一次只有一道条纹经过。
			float checker = mod(key.x+key.y+floor(beat*0.5),2.0); // 两拍翻面一次。
			float drive = (0.23+0.77*baton.w)*(1.0-light.y); // 灯光的换气。
			float hit = length((cell-cell_at(ripple.xy))*vec2(1.0,0.84)); // 以格为单位的传播距离。
			float after = ripple.z*14.0-hit; // 重击后沿琴键向外滚动。
			float wave = (1.0-smoothstep(0.0,2.63,abs(after)))*ripple.w*(1.0-smoothstep(0.16,0.69,ripple.z)); // 打中之后才能亮起，避免混入预警。
			vec2 joint = abs(fract(cell)-0.5); // 两块板间的深缝。
			float tile = 1.0-smoothstep(0.476,0.499,max(joint.x,joint.y)); // 保留原格线。
			float plank = 0.042+0.065*fever+0.105*light.z; // 间奏的双色漆。
			vec3 reflected = mix(scarlet,flame,0.24*checker+0.55*light.z); // 重锤时翻到铜色的一面。
			spill += tile*(drive*reflected*(checker*plank+chased*(0.117+0.174*fever))+wave*mix(scarlet,pearl,0.53)*0.48);
			alpha += tile*(0.052*drive+0.34*light.z*(1.0-checker)+0.13*wave);
		}
		float sidelight = smoothstep(382.0,711.0,edge); // 可读区域只让一点点掠光进来。
		float pan = edge-603.0+0.31*y*baton.y; // 低角度边灯扫过地板的倒影。
		float shine = 1.0/(1.0+0.000082*pan*pan); // 地板的柔光反射。
		float floor_lamp = exp2(-abs(y-27.0)*0.028)*(0.069+0.134*fever); // 台阶亮沿。
		spill += mix(scarlet,flame,0.27*light.z)*bloom*(floor_lamp+0.29*sidelight*shine)*smoothstep(0.0,36.0,y)*(1.0-smoothstep(397.0,474.0,y));
	}
	COLOR = vec4(spill,alpha);
}
