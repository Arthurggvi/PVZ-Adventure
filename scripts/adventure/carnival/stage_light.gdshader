// 演播厅的脚灯、追光和调光栅。只处理上层台口，场内预警与整屏 UI 不经过这层。
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform vec4 notes; // 低音、镲片、管乐及实测起音幅度。
uniform vec4 wash; // 侧灯开度、强奏、休止、小节内对位。
uniform vec4 port : source_color; // 面对剧场时左侧的入射灯片。
uniform vec4 starboard : source_color; // 面对剧场时右侧的入射灯片。
uniform vec4 faders; // 两翼收光、排灯、侧光和漆面亮度推子。
uniform float clock; // 按演出秒推进，暂停时停在当前灯位。
uniform float hopper; // 扭蛋柜台内另接一组灯。
uniform float power = 1.0; // 主光强度，合幕前调低。
uniform float late; // 黄金时段为 0，深夜场为 1。
uniform float flash; // 落杯、揭帽等重拍后快速消散的曝光。
uniform float entrance; // 主持人走下台阶时加强两边的暗场。
uniform float chorus; // 掌声与起哄时调亮脚灯。
uniform float blackout; // 主持人退场后单独压暗空台。
// 返场单独恢复显像管，前两项为实际移机后的玻璃中心，后两项为半宽高，半宽负值切到右柜。
uniform vec4 tube;
uniform vec2 focus = vec2(800.0,324.0); // 追光中心跟随台面上的足点，单位为舞台像素。
uniform vec4 accent : source_color = vec4(1.0,0.78,0.46,1.0); // 当前节目的主灯片颜色。

uniform float kick; // 靴跟切光，落地时升到一，随后回落。
uniform float leap; // 离地的程度，只有中央位置的主光跟随。
uniform float lip; // 瓷质台口向前翻的角度比例。
uniform float iris; // 舞台变脸时拉低两侧观众照度。
uniform float cold; // 哀悼、失电等冷色事件。
uniform vec4 sources = vec4(682.0,26.0,918.0,26.0); // 两个实体灯头的空间投影。
uniform vec2 aim; // 横向追光落点，两个灯的方向各自运动。

// 薄烟中的一道实锥。位置 p 源自舞台，lamp 是灯头，spot 是灯池中心，radius 为远端半宽。
float shaft(vec2 p, vec2 lamp, vec2 spot, float radius) {
	float h = max(1.0,spot.y-lamp.y); // 在台阶或前台上的落点高度。
	float b = (p.y-lamp.y)/h; // 从聚光镜到目标的轴向比例。
	float x = p.x-mix(lamp.x,spot.x,b); // 垂直于灯架的截距。
	float width = 4.0+radius*max(b,0.0); // 按传播距离张开的光锥。
	float edge = x/width; // 投射到遮扉上的有符号坐标。
	float q = abs(edge); // 左右边缘的衰减。
	float penumbra = 0.5*(1.0-smoothstep(0.48,1.28,q))+0.36*(1.0-smoothstep(0.86,1.00,q)); // 窄而有力的主边缘。
	float core = 0.44*(1.0-smoothstep(0.15,0.78,q)); // 中心轴亮度。
	float mist = 0.17/(1.0+3.0*q*q); // 光束外侧的空气漫反射。
	float fins = 0.88+0.06*cos(edge*38.0+clock*0.8)+0.038*cos(edge*93.0-clock)+0.045*sin(edge*14.0); // 多面反光碗和遮片。
	float cuts = smoothstep(-0.02,0.05,b)*(1.0-smoothstep(0.972,1.032,b)); // 越过地板后截止。
	return (penumbra+core+mist)*fins*cuts/(0.75+1.32*b);
}

// 椭圆光池的照度和接触点。不能整张场地一起泛白。
float footprint(vec2 p, vec2 center, vec2 size) {
	float r = length((p-center)/size); // 投影的径向距离。
	return 0.37*exp(-r*r*1.9)+0.29*(1.0-smoothstep(0.78,1.02,r))+0.24*exp(-r*r*0.68);
}

// 灯头光晕。p 为采样点，lamp 是实体镜片在舞台上的坐标。
float spark(vec2 p, vec2 lamp) {
	vec2 r = (p-lamp); // 鬼影只附着于灯头。
	float halo = dot(r,r); // 点扩散半径的平方。
	float streak = length(r*vec2(0.014,0.33)); // 水平方向的短星芒。
	return 0.68*exp2(-streak)+0.46*exp2(-0.00048*halo)+1.85*exp2(-0.009*halo);
}

// 从台阶背后反打进空气的多叶逆光。p 是采样点，t 是演出时钟，force 表示落靴的机械重拍。
vec3 organ(vec2 p, float t, float force) {
	vec2 axis = vec2(p.x-800.0,300.0-p.y); // 反射镜位于圆台背后。
	float reach = length(axis); // 空气中扇形光的传播距离。
	float middle = 1.0-smoothstep(113.0,179.0,abs(axis.x)); // 两侧只保留幕和屏幕之间的一道亮缝。
	float volume = middle*smoothstep(-3.0,48.0,axis.y)*(1.0-smoothstep(208.0,459.0,reach)); // 逆光扇上方的衰减。
	float phase = atan(axis.x,max(axis.y,1.0)); // 离开主光轴的角度。
	float leaf = phase*(2.68+0.51*sin(t*PI*0.5))+0.17*cos(t*PI*0.25)+force*0.066; // 少数宽扇叶，管乐展开后才开满。
	float f = abs(fract(leaf+0.5)-0.5); // 狭长的三道口分别给炽芯、散射和镜边。
	float beam = 0.83*exp2(-f*f*92.0)+0.32*(1.0-smoothstep(0.07,0.17,f))+0.072; // 边界和半影。
	vec3 tint = mix(port.rgb,starboard.rgb,smoothstep(-0.24,0.24,phase)); // 逆光从左到右分两组。
	return (beam*tint+vec3(0.27,0.21,0.16)*exp2(-phase*phase*3.0))*volume;
}

void fragment() {
	vec2 p = UV*vec2(1600.0,610.0)-vec2(0.0,208.0); // 还原台口坐标。
	float t = clock; // 导播时间。
	float x = abs(p.x-800.0); // 从上方中轴向两侧的偏距。
	float scale = clamp((focus.y-81.0)/243.0,0.46,1.0); // 台阶上、台口的不同焦距。
	float height = smoothstep(369.0,400.0,p.y); // 前唇下缘不能挡住战斗人物。
	float aperture = clamp(power,0.0,1.22)*(1.0-0.84*blackout); // 总闸。
	float hoof = max(notes.x,kick); // 鞋跟与鼓底同一拍时不叠加过曝。
	float glint = notes.y*0.61+notes.w*0.47; // 打击乐的上沿只打到铜壳。
	float gobo = (0.54+0.14*leap+0.09*chorus+0.52*hoof+0.34*wash.y)*aperture; // 追光机器的入射强度。
	float pivot = sin(wash.w*PI*0.25); // 一次完整的八拍扫灯。
	float swing = cos(wash.w*PI*0.50); // 对面在交叉中穿过。
	vec2 a = sources.xy; // 右前斜切用的左高位灯。
	vec2 b = sources.zw; // 左前斜切用的右高位灯。
	vec2 l = vec2(139.0,137.0); // 左包厢下的一号灯。
	vec2 r = vec2(1461.0,137.0); // 右包厢下的一号灯。
	vec2 f1 = vec2(aim.x,338.0); // 彩色侧灯的第一处实际落点。
	vec2 f2 = vec2(aim.y,338.0); // 彩色侧灯的第二处实际落点。
	vec3 white = mix(vec3(1.0,0.89,0.68),vec3(0.9,0.87,1.0),late); // 跟光保住丑小狸的白色服装。
	vec3 pink = starboard.rgb; // 右侧滤色片。
	vec3 blue = port.rgb; // 左侧滤色片。
	white = mix(white,vec3(0.72,0.91,1.0),cold);
	pink = mix(pink,vec3(0.54,0.76,0.94),cold);
	blue = mix(blue,vec3(0.32,0.52,0.91),cold);
	float follow = shaft(p,vec2(781.0+41.0*pivot,-68.0),focus,(93.0+18.0*notes.z+34.0*wash.y)*scale); // 机械追光打到鞋跟。
	float one = shaft(p,a,f1,54.0+23.0*hoof+27.0*wash.y); // 左镜口的一束扁光。
	float two = shaft(p,b,f2,54.0+23.0*hoof+27.0*wash.y); // 右镜口的一束扁光。
	float swipe = shaft(p,l,vec2(593.0+172.0*pivot,346.0),51.0); // 包厢到近台的扫光。
	float counter = shaft(p,r,vec2(1007.0+170.0*swing,346.0),54.0); // 对侧摆动。
	vec2 smoke = p*vec2(0.034,0.039)+vec2(t*0.4,-0.57*t); // 薄雾不在冻结后流动。
	float air = 0.96+0.04*sin(1.7*smoke.y+sin(smoke.x*0.67))+0.046*cos(smoke.x*2.61+sin(smoke.y*1.5)); // 空间浓度差。
	float shield = 1.0-0.36*smoothstep(127.0,208.0,x); // 人脸前方的挡光叶片。
	vec3 spill = white*follow*shield*air*(0.39+0.18*faders.x+0.19*wash.z+0.22*hoof)*aperture; // 黑场里留一盏追光。
	vec3 twin = blue*one+pink*two; // 只在强奏中扫过两边的脸。
	spill += twin*shield*gobo*air*wash.x*faders.z*0.79;
	spill += (mix(pink,accent.rgb,0.21)*swipe+blue*counter)*(0.071+0.19*wash.y)*wash.x*gobo;
	if (x<180.0) {
		spill += organ(p,wash.w,hoof)*faders.y*(0.22+0.29*notes.z+0.31*wash.y)*air*aperture*wash.x;
	}
	vec3 flare = blue*spark(p,a)+pink*spark(p,b); // 中轴两个光源。
	flare += 0.42*(pink*spark(p,l)+blue*spark(p,r));
	spill += flare*aperture*(0.79+0.64*glint+0.51*hoof+0.22*wash.y)*wash.x*faders.z;
	float feet = footprint(p,focus,vec2(135.0+19.0*leap,13.6)*scale); // 承接主光的地面反射。
	spill += mix(white,accent.rgb,0.46)*feet*(0.33+0.44*hoof)*aperture;
	spill += (blue*footprint(p,f1,vec2(101.0,12.0))+pink*footprint(p,f2,vec2(104.0,12.0)))*gobo*0.64*wash.x;
	vec3 lightbox = mix(pink,blue,smoothstep(0.0,1600.0,p.x)); // 前缘灯带两端是同一部机械的反光。
	float led = abs(p.y-377.5); // 只沿台唇一条亮线跑光。
	float bar = 0.42*exp2(-0.0028*led*led)+(1.0-smoothstep(0.73,2.48,led)); // 一道亮芯和柔软的散射。
	float team = 1.0-smoothstep(40.0,229.0,abs(x-(1.0-pivot)*306.0)); // 在两条长弧上接力。
	spill += (lightbox+0.16*white)*bar*(0.12+0.15*chorus+0.34*wash.y+team*(0.38+0.15*hoof))*aperture*wash.x;
	float wall = smoothstep(2.0,66.0,x)*(1.0-smoothstep(116.0,194.0,x)); // 投影幕之间的拱廊压成剪影。
	float wings = smoothstep(112.0,394.0,x); // 广播设备周围的暗部。
	float baseline = 0.22+0.19*wall+0.09*smoothstep(320.0,367.0,p.y)+0.12*late; // 布景常态曝光。
	float glass = smoothstep(126.0,202.0,x)*(1.0-smoothstep(302.0,334.0,p.y)); // 两面自发光玻璃保留对比。
	float shade = mix(baseline,0.074+0.065*late,glass); // 收光不把屏幕变成暗灰。
	shade += entrance*wings*0.6+0.15*iris*(1.0-glass)+cold*0.097;
	shade += faders.x*(0.64+0.42*wings-0.58*glass)+0.11*wings*(1.0-glass);
	float dimmer = clamp(shade+(1.0-aperture)*0.84+0.24*blackout-0.047*hoof-0.076*wash.y+0.24*wash.z*(1.0-glass),0.0,0.978); // 整棚熄灯。
	if (hopper>0.5) {
		// 舞台留一道追光，读秒灯、柜里的糖果和外侧抢拍的人像另走电源。
		float live = smoothstep(0.13,0.53,aperture)*glass; // 整棚断电时不留辉光。
		dimmer = mix(dimmer,min(dimmer,0.105+0.045*late),live);
	}
	if (cold>0.5 && blackout<0.5) {
		// 葬礼关掉彩灯，玻璃上印的白百合和泪光仍有自己的亮度。熄电和退场时随总闸切断。
		float silver = smoothstep(0.35,0.63,aperture)*glass; // 暗场里避开两侧拱廊。
		dimmer = mix(dimmer,min(dimmer,0.145+0.053*late),silver);
	}
	if (lip>0.0) {
		float span = min(1.0,x/615.0); // 跟随台口的笑弧单独给白瓷留一组前灯。
		float curve = 369.0-111.0*pow(span,3.7); // 在幕下收窄。
		float ivory = (1.0-smoothstep(6.0+21.0*span,31.0+19.0*span,abs(p.y-curve)))*lip; // 亮眼和牙齿之间留黑。
		dimmer = mix(dimmer,min(dimmer,0.102+0.12*late),ivory);
		dimmer *= 1.0-0.39*glass*lip;
	}
	if (abs(tube.z)>0.0) {
		float u = (p.x-tube.x)/tube.z; // 两块玻璃的内角相反，暗角与倾角同步。
		float m = max(abs(u),abs((p.y-tube.y-4.0*u)/(tube.w*max(0.48,1.0-0.151*u)))); // 到透视玻璃边缘的距离。
		float outmask = smoothstep(0.99,1.099,m); // 屏外渐变到舞台的黑。
		dimmer *= outmask;
		spill *= outmask;
	}
	vec3 dust = vec3(0.032,0.012,0.066); // 照度较低时仍能看清拱门和灯翼。
	spill += white*flash*(1.0-smoothstep(232.0,396.0,p.y));
	COLOR = vec4((spill+dust*dimmer)*(1.0-height),dimmer*(1.0-height));
}
