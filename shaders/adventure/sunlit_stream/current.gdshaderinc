// 坐标以镜头跟流原点为中心，X 沿溪、Y 竖直，单位米。镜头向下游行进，水比镜头稍快。
uniform float seconds; // 本段溪流共用的真实播放秒数。
uniform float travel; // 岸上静物向左退过的路程。
uniform float luminance = 1.0; // 穿过林隙时的入射光倍率。
uniform vec4 arch = vec4(0.0); // 当前岸树投影中轴、半宽、斜率和透射损失。
uniform vec4 weather = vec4(0.0); // 云量、暮色、乐句起伏和阵风。
uniform sampler2D wood : source_color, filter_linear_mipmap, repeat_disable; // 远冠，仅用于光照。
uniform sampler2D disturbance : filter_linear, repeat_disable; // 局部冲击的可加坡度和高度。
uniform sampler2D breeze : filter_linear, repeat_enable; // 当帧短波的坡度谱。

// 交错翻转避免无限向前时在远处树林和河床看到接缝。
vec2 fold(vec2 p) {
	return 1.0 - abs(fract(p * 0.5) * 2.0 - 1.0);
}

// 对称透视镜头的投影网格。由屏幕投影方向反求 base.y 高度的平面交点。
// 镜头贴近波峰时退回世界平面，保留相机跨水线时的真实裁切和深水远景。
vec3 project_grid(vec3 base, vec2 st, mat4 lens, mat4 camera, vec3 eye, float margin) {
	vec2 cone = st*vec2(1./abs(lens[0][0]),-1./abs(lens[1][1])); // 离屏视口可能翻转投影 Y，局部 +Z 必须始终是靠近镜头的一侧。
	vec3 ray = mat3(camera)*vec3(cone*margin,-1.); // 视线忽略位置分量。
	float t = (eye.y-base.y)/max(.031,-ray.y); // 射线落到平均表面的距离。
	vec2 hit = eye.xz+t*ray.xz; // 对应的世界坐标。
	base.xz = mix(base.xz,hit,smoothstep(.31,1.12,eye.y));
	return base;
}

// 固定在河岸的起伏。河底、近处砾石和岸边水草在同一坐标上落地。
float bed_relief(vec2 p) {
	float h = .17*sin(p.x*1.54+p.y*.85)+.14*cos(p.y*1.79-p.x*.43); // 沙洲与沟槽。
	return h+.063*sin(p.x*3.2+p.y*2.6)*cos(p.x*3.3-p.y*1.45);
}

// 高度、坡度及起伏中的横向压缩共用相位。波数 k 以弧度/米计，速度含水平平流。
void swell(vec2 p, vec2 dir, float k, float amplitude, float omega, inout vec3 dh, inout vec2 push) {
	float phase = dot(p, dir) * k - seconds * omega; // 沿波向的相位。
	float h = amplitude * sin(phase); // 高度，米。
	float dx = amplitude * cos(phase); // 高度对相位的导数。
	dh += vec3(dir * (dx * k), h);
	push += dir * (dx * 0.58);
}

// 大波用五列不同波长的 Gerstner 波，返回 dh/dx、dh/dz 和高度。水平偏移只用于水面。
vec3 river(vec2 p, out vec2 push) {
	vec3 dh = vec3(0.0); // 一阶微分和高度。
	push = vec2(0.0);
	swell(p,vec2(0.46,0.888),4.31,0.0148,1.54,dh,push);
	swell(p,vec2(-0.34,0.94),7.53,0.0092,-1.86,dh,push);
	swell(p,vec2(0.891,0.454),5.40,0.0085,1.21,dh,push);
	swell(p,vec2(0.178,0.984),12.6,0.0043,2.38,dh,push);
	swell(p,vec2(0.73,-0.684),15.9,0.0031,2.82,dh,push);
	return dh;
}

// 围绕相机的有限交互域，兼容渲染器的三个正值通道共享一个基数，叠加前后零坡度精确抵消。
vec3 ripples(vec2 p) {
	vec2 uv = (p+vec2(7.5,6.5))/vec2(15.0,12.0); // 与水印视口同一投影。
	vec3 s = textureLod(disturbance, uv, 0.0).rgb; // 差分还原符号，B 同时给出波包能量。
	return vec3(s.xy-s.zz,s.z);
}

// 周期性短波面有两个互不锁相的尺度，随缓流产生剪切，避免整片刚性平移。
vec3 wind_field(vec2 p) {
	vec2 uv = p * vec2(0.149,0.203); // 每个方向的谱宽。
	vec3 a = textureLod(breeze,uv,0.0).xyz-vec3(.5,.5,.0); // 中波。
	vec3 b = textureLod(breeze,vec2(uv.x*2.17-uv.y*.41,uv.x*.46+uv.y*2.3)+a.xy*.056+vec2(.008,-.004)*seconds,0.0).xyz-vec3(.5,.5,.0); // 毛细波。
	return a + b*.47;
}

// 水下的光线偏转只读取 [p] 米处的两个空间分量。
vec2 wind_slope(vec2 p) {
	return wind_field(p).xy;
}

// 沿光照方向把米制空间的枝梢投到水面。林隙外提前退出，镜头贴近时影子不会跟着屏幕缩放。
float overhang(vec2 at) {
	if (arch.w<.0001) {return .0;}
	float locus = at.x-arch.x+at.y*arch.z; // 树影中轴与水流的斜交距离。
	float rim = .27*sin(at.y*2.31+arch.z*7.)+.17*cos(at.y*3.76+seconds*.33); // 主枝和叶缘的慢摆。
	float span = abs(locus+rim); // 斜穿河道的一段河岸投影。
	return arch.w*(1.-smoothstep(arch.y-.78,arch.y+1.05,span));
}

// 林下青绿漫射、阴天的高色温补光与傍晚低角度轮廓光。只在实际表面着色时调用。
vec3 skylight(vec3 rgb, float illumination) {
	float cloud = weather.x; // 云层将硬阴影散开。
	float dusk = weather.y; // 日落后逐步交给天空和微弱的暖边光。
	float value = dot(rgb,vec3(.239,.669,.092)); // 用亮度在暗部保留物种细节。
	vec3 matte = mix(rgb,rgb*vec3(.774,.894,.98)+vec3(.014,.019,.026),cloud); // 保留叶绿和花瓣自然色。
	vec3 blue = rgb*vec3(.425,.525,.79)+vec3(.004,.018,.047)+value*vec3(.116,.084,.166); // 月色有更高的蓝紫分量。
	blue += rgb*vec3(.215,.105,.097)*smoothstep(.19,.56,illumination);
	return mix(matte,blue,dusk);
}

// 水、叶面、鱼和河床用同一组透过树梢的光；高度让光影沿斜射方向错开。
float clearing(vec3 world) {
	vec2 q = world.xz + vec2(travel,0.) - world.y*vec2(0.62,-0.78); // 沿日光投影回水平面。
	vec2 st = q*vec2(0.076,0.104) + vec2(.34,.53); // 与远树视线不同的顶光投影。
	st.y += .087*sin(q.x*.82+seconds*.061) + .03*cos(q.y*1.59-seconds*.16);
	st.x += .012*cos(q.y*1.71+seconds*.41);
	vec3 leaves = textureLod(wood,fold(st),4.7).rgb; // 天空缝隙的蓝通道与嫩叶透射共同抬高照度。
	float broad = smoothstep(.15,.85,leaves.b+leaves.r*.65); // 大片受光区域的比例。
	float fine = textureLod(wood,fold(st+vec2(.0025,.0035)),3.45).b; // 叶隙边缘。
	float leaves_above = overhang(q-vec2(travel,0.)); // 同一树影反投影到各水深。
	float shaft = smoothstep(.64,.994,.33*broad+.67*fine); // 深荫只让个别叶缝漏进阳光。
	float sun = (.16+.56*broad+.28*fine)*luminance; // 林隙中的水平直射光。
	sun *= 1.-leaves_above*(.933-.46*shaft);
	sun = mix(sun,.139+.184*sun,weather.x); // 阴天阴影稍抬起，亮区大幅减光。
	return mix(sun,.061+.35*sun,weather.y);
}

// 下潜镜头的短程水体散射。在相机到表面的路径上采样四段树隙光，按颜色的消光长度分开计算。
vec3 in_water(vec3 color, vec3 here, vec3 eye) {
	float wet = 1.-smoothstep(-.126,.41,eye.y); // 入水进度。
	if (wet<.001) {return color;}
	float path = min(5.4,length(here-eye)); // 视线在水中的长度。
	vec3 filter_light = exp(-vec3(1.27,.424,.309)*path); // 长波在溪水中衰减更快。
	float shafts = .0; // 光柱沿观察射线的积分。
	for (int i=0;i<4;i++) { // 等步长中点，限制穿行时间。
		vec3 ray = mix(eye,here,(float(i)+.5)*.25); // 体内采样点。
		vec2 uv = ray.xz+vec2(travel,0.)-ray.y*vec2(.62,-.78); // 向上投影回林隙。
		vec2 wind = wind_slope(uv*.61); // 水表起伏造成微小变向。
		float sky = textureLod(wood,fold(uv*vec2(.357,.284)+wind*.031),3.4).b; // 遮光树叶的缝隙。
		shafts += .25*smoothstep(.12,.916,sky);
	}
	vec3 haze = vec3(.028,.304,.332)+shafts*vec3(.27,.423,.324); // 穿过林隙的阳光。
	haze = skylight(haze,shafts*.45);
	return mix(color,mix(haze,color,filter_light),wet);
}

// 通过折射光束在底部的面积雅可比近似聚散。斜率变化越快，光带越细。
float focus_sun(vec2 p, float depth) {
	vec2 slope = wind_slope(p); // 局部折射坡度。
	vec2 ray = p - (.19+depth*.53) * slope; // 近轴光线在受光面的落点。
	vec2 a = dFdx(p); // 光线入水时的两条切向。
	vec2 b = dFdy(p); // 像素纵方向的未变形边长。
	vec2 x = dFdx(ray); // 变形后的两条切向。
	vec2 y = dFdy(ray); // 折射后像素纵方向的边长。
	float base = abs(a.x*b.y-a.y*b.x)+1e-9; // 未偏折面元面积。
	float area = abs(x.x*y.y-x.y*y.x); // 受光面元面积。
	float scale = smoothstep(.000003,.000019,base); // 近处像素足迹小于短波贴图的插值精度。
	if (scale<.999) {
		// 近水拍摄改为有限光束的面积。跨过一至两个波谱纹素，避免 8 位斜率被无限放大。
		vec2 du = vec2(.014,.0); // X 方向的半步长。
		vec2 dv = du.yx; // Z 方向的半步长。
		float gain = (.19+depth*.53)/.028; // 折射到受光点的物距。
		vec2 ix = vec2(1.,0.)-gain*(wind_slope(p+du)-wind_slope(p-du)); // X 方向的折射光束宽度。
		vec2 iy = vec2(.0,1.)-gain*(wind_slope(p+dv)-wind_slope(p-dv)); // Z 方向的折射光束宽度。
		float beam = abs(ix.x*iy.y-ix.y*iy.x); // 有限覆盖面元面积。
		area = mix(base*beam,area,scale);
	}
	float concentration = min(3.75,base/(.16*base+area)); // 遮云期间保留能量，但减少高频明暗跳动。
	return mix(concentration,.92,.78*weather.x*(1.-.64*weather.y));
}
