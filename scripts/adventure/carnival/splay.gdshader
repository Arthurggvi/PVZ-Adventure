// 两扇实体折屏。面的透视和倒影由三维舞台提供，底片的镜头畸变只影响片源。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D reel : filter_linear, repeat_disable; // 上部节目机、下部两台现场摄影机，合用一个视口。
uniform sampler2D tape : filter_linear, repeat_disable; // 场边短带，先在独立视口逐格曝光。
uniform sampler2D valentine : source_color, filter_linear_mipmap, repeat_disable; // 婚纱照周围的玫瑰、百合与两颗骷髅。
uniform sampler2D negative : source_color, filter_linear_mipmap, repeat_disable; // 摄影师掉下的相机与两枚黑框。
uniform vec2 cell; // 当前画面的整格下标。
uniform vec4 evidence; // 标记位置、推近倍率、圈注进度。
uniform bool rerun; // 回放对象是丑小狸时恢复脸部机位的画幅。
uniform sampler2D retina : source_color, filter_linear_mipmap, repeat_disable; // 超近景眼睛，视线按导播选择的实际目标移动。
uniform sampler2D cel : source_color, filter_linear_mipmap, repeat_disable; // 碰镜时选用的全幅原画。
uniform float flank = -1.0; // 左屏负一，右屏正一。
uniform float clock; // 台口时钟，只在放映时推进。
uniform vec2 gaze; // 眼睛向屏幕两侧、下方看，按舞台正面归一化。
uniform float knot; // 舞台系眼罩的抽动进度，零为全开。
uniform float lid; // 眼帘阖上时使用的离散曝光。
uniform float volts; // 信号中断或抽奖拍机时短促过载。
uniform float flood; // 模拟调光台的总闸。
uniform int source; // 0 节目，1 近景，2 全身跟机，3 眼，4 突入，5 断电，6 跨屏特写，7 倒带，8 抛花，9 心跳，10 彩条，11 后台，12 遮挡，13 揭晓，14 躲避，15 掐播，16 活遗照。
uniform sampler2D backstage : filter_linear, repeat_disable; // 右柜后的实拍走道。
uniform vec2 breach; // 撞破面板的半径和走廊进度。左柜被踹时复用为鞋印尺寸和余热秒数。
uniform vec2 monitor; // 半拍相位和拉平成直线的幅度。
uniform float push = 1.0; // 近景的裁幅倍率，不能改变带有真实落点的机关。
uniform float swing; // 镜头滚转的弧度。
uniform vec2 framing; // 摇台向某一侧偏移的画幅比例。

// 画面局部坐标 p 以玻璃中心为原点，保留角色在镜头边缘的短焦畸变。
vec2 glass(vec2 p) {
	vec2 h = p*vec2(1.0,0.44); // 校正长宽比的像面。
	float r = dot(h,h); // 到镜心的平方距离。
	float k = (source==4 || source==6 ? 0.54 : 0.16); // 短焦近景的边缘压缩更强。
	float focus = 1.0/(1.0+k); // 保持最远一角仍落在画面里。
	float c = cos(swing), s = sin(swing); // 镜头滚转的两个投影分量。
	return (mat2(vec2(c,s),vec2(-s,c))*h)*(focus*(1.0+k*r)/push)/vec2(1.0,0.44);
}

// 在同一张原画的眼皮后移动瞳仁，睫毛不参与视线运动。
vec3 stare(vec2 uv) {
	vec2 q = vec2(flank<0.0 ? uv.x : 1.0-uv.x,uv.y); // 两眼的外眼角都朝向两侧幕。
	vec2 d = q-vec2(0.501,0.494); // 光轴在钻石形瞳孔的中心。
	vec2 delta = vec2(gaze.x*-flank*0.049,gaze.y*0.043); // 水平转眼幅度大于垂直幅度。
	vec2 lens = d*vec2(1.0,0.425); // 恢复到圆形虹膜坐标。
	vec3 ink = texture(retina,q).rgb; // 不透明的睫毛层。
	vec3 look = texture(retina,q-delta).rgb; // 裁取另一位置的整片注视图。
	float top = -0.353+0.56*d.x+4.6*d.x*d.x; // 右侧睫毛下缘。
	if (d.x<0.0) { top = -0.34-0.48*d.x+1.9*d.x*d.x; }
	float bottom = 0.36-0.05*d.x-1.89*d.x*d.x; // 下睑上缘。
	float mask = smoothstep(top,top+0.083,d.y)*(1.0-smoothstep(bottom-0.07,bottom,d.y)); // 眼白和黑色睫毛间的边界。
	float gap = length(lens)-0.183; // 旧虹膜到静止眼白的接缝。
	float present = length((d-delta)*vec2(1.0,0.425))-0.183; // 新位置的瞳面半径。
	vec3 sclera = mix(vec3(1.0,0.925,0.94),vec3(1.0,0.818,0.859),smoothstep(0.15,0.35,abs(d.y))); // 留出的眼白。
	vec3 base = mix(sclera,ink,smoothstep(0.0,0.024,gap)); // 眼角保留细线血丝。
	vec3 c = mix(ink,mix(look,base,smoothstep(-0.005,0.013,present)),mask); // 眼球滚动，无双瞳。
	float curve = 0.08-0.51*d.x*d.x-0.09*d.x; // 闭合时向下弯的眼睑。
	float slit = 1.0-smoothstep(0.0,0.03,abs(d.y-curve)-(1.0-lid)*0.79); // 眼帘剪影。
	c = mix(vec3(0.043,0.007,0.063),c,slit);
	if (knot>0.0) {
		vec2 silk = vec2(q.x,d.y+0.205*d.x+0.035*sin(q.x*5.0)); // 两端在眼角系起。
		silk.y -= 0.26*pow(1.0-knot,2.0)*sin(5.0*q.x); // 甩出去时先弯后紧。
		float width = 0.264+0.095*sin(2.94*q.x); // 丝布中央较宽。
		float near = abs(silk.y)-width; // 外沿和暗色里衬。
		float lead = smoothstep(q.x,q.x+0.076,knot*1.19-0.18*silk.y); // 以向内的斜口划过眼睛。
		float shift = silk.x+1.82*(1.0-knot); // 拉紧时走过眼前的光泽。
		float y = silk.y+0.072*sin(shift*5.4+silk.y*11.0)+0.043*cos(14.6*shift); // 黑缎上方起皱。
		float ridge = 0.5+0.5*sin(34.0*y+4.8*shift); // 高光偏向衣褶的一边。
		float welt = 1.0-smoothstep(0.0,0.025,abs(near+0.035)); // 缎面内沿一根红边。
		vec3 stain = mix(vec3(0.026,0.012,0.046),vec3(0.34,0.17,0.29),0.17*ridge+0.49*pow(ridge,11.0)); // 黑色保留冷暖。
		stain += vec3(0.31,0.22,0.29)*exp2(-570.0*pow(abs(shift-0.34+0.34*silk.y),2.0))*ridge;
		stain = mix(stain,vec3(0.88,0.018,0.198),welt);
		c *= 1.0-0.69*lead*(1.0-smoothstep(0.0,0.08,near-0.023));
		c = mix(c,stain,(1.0-smoothstep(-0.004,0.004,near))*lead);
	}
	return c;
}

// 现场倒带时用油性笔抢先圈出即将出事的家伙。两笔偏心，首尾留出手写的粗细变化。
float circle_mark(vec2 start, float paint) {
	vec2 q = start*vec2(0.73,0.81); // 圈扁一些，让周围的一圈动作也看得见。
	float a = fract(atan(q.y,q.x+0.00001)*0.15915494+0.375); // 从左上方开始落笔。
	float pressure = sin(a*25.133)*0.35+sin(a*6.283)*0.33; // 笔触经过拐点时提笔。
	float r = 0.218+0.011*cos(42.0*a)+0.019*sin(19.0*a); // 第一笔的实际手抖。
	float first = 1.0-smoothstep(0.006+0.009*pressure,0.019+0.009*pressure,abs(length(q)-r)); // 外圈有油墨渗出。
	float second = 1.0-smoothstep(0.004,0.012,abs(length(q-vec2(-0.034,0.012))-0.205-0.006*sin(31.0*a))); // 回头再勾半圈。
	return max(first*smoothstep(a,a+0.04,1.76*paint),second*smoothstep(a+1.0,a+1.04,1.85*paint));
}

// 18 格电影带。反打时，左右屏共用底片却能以相反顺序跑片。
vec3 replay(vec2 uv) {
	float zoom = max(1.0,evidence.z); // 放大倍率，以事发点为中心，边路会抵片门。
	vec2 size = vec2(rerun ? 1.0 : 0.879,1.0)/zoom; // 下场机位比人脸更宽。
	vec2 focus = clamp(evidence.xy,0.5*size,1.0-0.5*size); // 两翼事发时也不能穿帮。
	vec2 p = (uv-0.5)*size+focus; // 片门内部的取样点。
	vec2 incident = (p-evidence.xy)/size*vec2(2.48,1.0); // 真实地标在本次投影中的位置。
	float chalk = evidence.w; // 画过之后，圈住的部分保留现场色。
	vec2 pos = (cell+clamp(p,vec2(0.001,0.0023),vec2(0.999,0.9977)))/vec2(3.0,6.0); // 半像素防止串格。
	vec3 orig = texture(tape,pos).rgb; // 过去的一帧，不含玻璃罩。
	float luma = dot(orig,vec3(0.28,0.63,0.09)); // 电影纸的亮暗层次。
	vec3 mono = mix(vec3(0.039,0.021,0.087),vec3(1.12,1.047,0.84),smoothstep(0.015,0.815,luma)); // 发黄胶片。
	float halo = 1.0-smoothstep(0.185,0.249,length(incident*vec2(0.73,0.81))); // 被圈中的部分。
	vec3 image = mix(mono,orig*(1.25-0.16*float(rerun)),mix(0.64-0.53*chalk,1.0,halo)); // 其他部分慢慢褪色。
	float burn = 0.065*sin(uv.y*576.0+floor(clock*20.0)*3.14); // 扫描纹只施加给旧影像。
	image *= 1.0+burn;
	float stroke = circle_mark(incident,chalk); // 轮廓外有白边。
	float shifted = circle_mark(incident-vec2(0.006,0.013),chalk); // 回勾的反光。
	image = mix(image,vec3(1.0,0.933,0.711),shifted);
	image = mix(image,vec3(1.23,0.018,0.121),stroke);
	vec2 reel_edge = vec2(abs(uv.x-0.5),abs(fract(uv.y*7.0+cell.x/3.0)-0.5)); // 片孔跟随卷动方向。
	float hole = 1.0-smoothstep(0.008,0.012,length(max(abs(vec2(reel_edge.x-0.482,reel_edge.y*0.051))-vec2(0.003,0.006),vec2(0.0)))); // 长圆形齿孔。
	return mix(image,vec3(0.034,0.018,0.051)+vec3(0.91,0.85,0.688)*hole,smoothstep(0.463,0.467,reel_edge.x));
}

// 玫瑰砸过去时，花心里正在动的就是棋盘上的那一位。收台只关片门，不创建截图。
vec3 romance(vec2 uv) {
	float beat = sin(clock*8.8); // 新人的金边随灯光呼吸。
	vec3 gold = texture(valentine,uv).rgb; // 心口剪在黑色衬底上。
	vec2 h = vec2(abs(uv.x-0.5),uv.y); // 关于金框中线对称。
	float bottom = max(0.02,(h.y-0.52)*0.416); // 尖底外留出花瓣。
	float mask = (1.0-step(0.25,h.x+bottom))*step(0.042,h.y)*step(h.y,0.94); // 仅镂空中心，不抠出花蕊。
	mask *= 1.0-smoothstep(0.024,0.206,max(gold.r,max(gold.g,gold.b)));
	vec2 area = (uv-vec2(0.5,0.44))*vec2(2.49,1.0); // 投影口内部的方格像素。
	vec2 shot = evidence.xy+area/evidence.z*vec2(0.36,1.0); // 以原植株为中心的追拍，见到空位也照放。
	vec2 keyframe = (cell+clamp(shot,vec2(0.002,0.003),vec2(0.998,0.997)))/vec2(3.0,6.0); // 原生底片里生效的场地。
	vec3 model = texture(tape,keyframe).rgb; // 不含手机式手势、字幕或 UI。
	vec3 actor = model*vec3(1.16,1.09,1.12)+vec3(0.109,0.004,0.026); // 人物中心留原色，边缘带暖反光。
	actor += vec3(0.37,0.053,0.084)*smoothstep(0.213,0.537,length(area));
	float foil = pow(max(0.0,sin(uv.x*8.1-uv.y*3.1-clock*3.5)),19.0); // 掠过花瓣的跟灯。
	gold += vec3(0.45,0.26,0.16)*gold.r*foil*(0.82+0.18*beat);
	vec3 outtake = mix(gold,actor,mask); // 画框钉在屏幕上，头顶的花仍可经过。
	return mix(outtake,vec3(dot(outtake,vec3(0.27,0.62,0.11)))*vec3(1.04,0.971,0.951),evidence.w);
}

// [uv] 四周的光晕按心电图实际斜率衰减，防止尖峰在投影后断成几个点。
vec3 heartbeat(vec2 uv) {
	float head = fract(monitor.x); // 扫描束沿着身体，抵达舞台中央时击响听诊器。
	float x = (flank<0.0 ? uv.x : 1.0-uv.x); // 两端向内收缩。
	float sweep = fract(0.9-head-x); // 经过的磷光在一拍里逐渐暗淡。
	float phase = x*1.5+head; // 两柜中的同一搏动。
	float d = fract(phase)-0.5; // 局部膜片位置。
	float pulse = max(0.0,1.0-abs(d)*19.0)*0.402; // 立尖。
	pulse -= max(0.0,1.0-abs(d+0.068)*19.0)*0.18; // 反向回落。
	pulse -= max(0.0,1.0-abs(d-0.064)*30.0)*0.076;
	pulse += 0.092*exp2(-pow(abs(d+0.264)*17.0,2.0));
	float y = 0.50-pulse*(1.0-monitor.y)-uv.y; // 停机后只有一条红线。
	float dist = abs(y)/clamp(1.0+0.36*abs(dFdx(y))/max(0.00003,length(dFdx(uv))),1.0,3.6); // 尖峰处等粗。
	float residue = 1.0-sweep*0.63*(1.0-monitor.y); // 直线变成常亮。
	vec3 light = mix(vec3(0.074,1.0,0.847),vec3(1.0,0.024,0.171),monitor.y); // 由医院绿过渡至警报。
	vec3 field = mix(vec3(0.003,0.034,0.066),vec3(0.091,0.004,0.034),monitor.y); // 暗玻璃。
	return field+residue*(light*(exp2(-dist*74.0)+0.221*exp2(-dist*12.0))+vec3(0.696)*(1.0-smoothstep(0.007,0.011,dist)));
}

// [uv] 检修彩条。保持一整片高纯度信号色，明确告诉观众电视台已经停播。
vec3 bars(vec2 uv) {
	float strip = floor(uv.x*7.0); // 上面七格，下面反接校色。
	if (uv.y>0.835) {
		if (uv.x<0.171) { return vec3(0.012,0.048,0.133); }
		if (uv.x<0.342) { return vec3(0.87,0.852,0.788); }
		if (uv.x<0.513) { return vec3(0.131,0.015,0.283); }
		return vec3(0.011,0.011,0.023);
	}
	if (uv.y>0.773) {
		if (mod(strip,2.0)>0.5) { return vec3(0.011,0.012,0.024); }
		strip = 6.0-strip;
	}
	vec3 color = vec3(0.88,0.844,0.786); // 白场。
	if (strip>0.5) { color = vec3(0.973,0.786,0.086); }
	if (strip>1.5) { color = vec3(0.066,0.828,0.918); }
	if (strip>2.5) { color = vec3(0.107,0.677,0.307); }
	if (strip>3.5) { color = vec3(0.87,0.138,0.527); }
	if (strip>4.5) { color = vec3(0.927,0.093,0.115); }
	if (strip>5.5) { color = vec3(0.117,0.11,0.717); }
	return color;
}

// [uv] 是柜面坐标。破口沿放射方向撕开，始终可以看见里面的人在走远。
vec3 bust(vec2 uv) {
	vec2 d = (uv-vec2(0.5,0.54))*vec2(2.45,1.0); // 垂直方向保持真实长宽比。
	float turn = atan(d.y,d.x+0.000016); // 每条羽裂的位置固定在玻璃上。
	float edge = 0.091*sin(turn*17.0)+0.059*cos(turn*37.0)+0.079*cos(turn*11.0); // 三种大小的碎边。
	float dist = length(d)-breach.x*(1.0+edge); // 正值处尚未破开。
	float glare = (1.0-smoothstep(0.0,0.07,breach.y))*0.42; // 击穿时一格眩光。
	vec3 tunnel = texture(backstage,clamp(uv,vec2(0.0),vec2(1.0))).rgb; // 柜里摄像机已经跟上了。
	vec3 card = mix(bars(uv),vec3(0.014,0.019,0.043),1.0-smoothstep(0.011,0.047,dist)); // 幕布厚度。
	card = mix(vec3(1.0,0.929,0.877),card,smoothstep(0.011,0.018,dist));
	return mix(tunnel,card,smoothstep(-0.001,0.001,dist))+glare*vec3(1.0,0.698,0.691);
}

// 禁播的礼物。uv 为右屏取景，电子遮罩只在电视上挡住托盘，现场仍能偷看到一点黄色。
vec3 gift(vec2 uv) {
	vec2 origin = source==14 ? vec2(800.0,287.0) : (source==12 ? vec2(235.0,287.0) : vec2(141.0,313.0)); // 切换场务的脸、托盘和橡皮鸭。
	float zoom = source==14 ? 400.0 : (source==12 ? 558.0 : 303.0); // 对应原画的取景宽度。
	vec2 pixel = origin+glass(uv*2.0-1.0)*vec2(0.5,0.206)*zoom; // 和其他表演共用折射率。
	bool blur = source==12 && abs(pixel.x-141.0)<83.0 && abs(pixel.y-311.0)<63.0; // 留一点托盘边缘。
	if (blur) {
		pixel = (floor(pixel/28.0)+0.5)*28.0;
	}
	vec4 guest = texture(cel,pixel/vec2(textureSize(cel,0))); // 工作人员和台上的使用同一张透明原画。
	float inside = source==14 ? step(582.0,pixel.x)*step(pixel.x,982.0) : step(4.0,pixel.x)*step(pixel.x,532.0); // 相邻格的保护边。
	vec3 gel = source==14 ? vec3(0.941,0.092,0.327) : vec3(0.009,0.361,0.502); // 和端盘的金边形成有色剪影。
	vec3 wash = mix(gel,gel*0.36,0.86*uv.y); // 单色天幕。
	return mix(wash,guest.rgb,guest.a*inside);
}

// 摄影师的第二个顾客。黑框里仍是现场的嘴型和表情，惊慌时也摘不下来。
vec3 obituary(vec2 uv) {
	vec2 head = clamp((uv-vec2(0.515,0.585))*vec2(1.38,1.32)+0.5,vec2(0.002),vec2(0.998)); // 留出帽沿和黑纱的位置。
	vec2 plate = vec2(head.x,(220.0+220.0*head.y)/660.0); // 中间一台主持人面部机位。
	vec3 face = texture(reel,plate).rgb; // 正在张嘴的底片。
	float gray = dot(face,vec3(0.27,0.64,0.09)); // 显影时只压暗影调，留眼白。
	vec3 silver = mix(vec3(.021,.014,.035),vec3(1.02,.973,.898),smoothstep(.028,.951,gray)); // 银盐纸带一点旧象牙色。
	vec2 film = (uv-vec2(.5,.58))*vec2(.93,.65)+vec2(.5,.652); // 横幅的透明窗口。
	vec4 black = texture(negative,vec2(.75,.0)+vec2(film.x*.25,film.y)); // 图集最右一格，内沿的小白花留原色。
	float window = step(.206,film.x)*step(film.x,.85)*step(.43,film.y)*step(film.y,.896); // 框外保留烤黑的剪影。
	return mix(silver*window,black.rgb,black.a);
}

// 逃场时她踩进镜头，靴底的四角星烫在左管上。[uv] 跟玻璃同动，[breach] 记录脚印尺寸和余热。
vec3 heelprint(vec2 uv) {
	vec2 d = (uv-vec2(0.5,0.53))*vec2(2.45,1.0); // 以一格玻璃的高度为单位。
	vec2 q = vec2(0.942*d.x-0.335*d.y,0.335*d.x+0.942*d.y)/max(breach.x,0.1); // 顺着鞋跟偏过来的角度。
	float sole = length(q*vec2(1.46,1.0)); // 投影过的靴底外圈。
	float edge = 1.0-smoothstep(0.59,0.604,sole); // 靴子压住的地方不漏电。
	float groove = smoothstep(0.62,0.71,fract(q.y*6.35+0.45*abs(q.x))); // 随弧面弯折的鞋底齿。
	vec2 arm = min(vec2(1.0),abs(q)/vec2(0.122,0.216)); // 钻石的两根长短轴。
	float diamond = length(1.0-arm); // 向内凹的四条边。
	float flare = 1.0-smoothstep(0.0,0.19,breach.y); // 盖章的一瞬只让管芯发热。
	float swell = abs(sole-0.62-0.92*breach.y); // 随冲量往外扩的一道亮边。
	vec3 dark = mix(vec3(0.062,0.008,0.048),vec3(0.59,0.013,0.184),max(0.0,1.0-sole)); // 暗红底片。
	dark += (1.0-smoothstep(0.0,0.027,swell))*vec3(0.82,0.346,0.165)*(1.0-breach.y);
	vec3 ink = mix(vec3(0.018,0.003,0.036),vec3(0.198,0.068,0.137),groove); // 烙进玻璃里的橡胶。
	ink = mix(ink,vec3(1.0,0.064,0.246),smoothstep(1.001,1.031,diamond));
	return mix(dark,ink,edge)+vec3(1.0,0.595,0.453)*(0.684*flare*edge+0.314*pow(0.5,13.0*length(q)));
}

// 按不同摄影机的底片范围取样，节目格禁止意外采到隔壁摄影机。
vec3 video(vec2 uv) {
	if (source==7) { return replay(uv); }
	if (source==16) { return obituary(uv); }
	if (source==17) { return heelprint(uv); }
	if (source==8) { return romance(uv); }
	if (source==9) { return heartbeat(uv); }
	if (source==10) { return bars(uv); }
	if (source==11) { return bust(uv); }
	if (source>=12 && source<=14) { return gift(uv); }
	if (source==5) { return vec3(0.021,0.012,0.029); }
	if (source==3) { return stare(uv); }
	vec2 p = uv*2.0-1.0; // 正投玻璃上的片源坐标。
	if (source!=0) {
		p = glass(p);
		uv = p*0.5+0.5+framing;
	}
	if (source==4 || source==6) {
		if (source==6) {
			// 一只眼睛占一幅。口部留在演员身上，两侧按原画的宽高比各截取一条眼线。
			uv = (uv-0.5)*vec2(0.464,0.364)+vec2(0.5+flank*0.238,0.429);
		} else {
			uv.y = (uv.y-0.5)*0.786+0.5;
		}
		return texture(cel,clamp(uv,vec2(0.001),vec2(0.999))).rgb;
	}
	float base = source==0 ? 0.0 : (source==1 || source==15 ? 220.0 : 440.0); // 三台相机的片门相隔 220 像素。
	float extent = source==0 ? 201.0 : 220.0; // 节目机沿用三轮机构的印刷比例。
	vec2 sensor = clamp(uv,vec2(0.002),vec2(0.998)); // 插值采样保留一排像素余量。
	sensor.y = (base+sensor.y*extent)/660.0;
	vec3 film = texture(reel,sensor).rgb; // 节目、特写、全身三层之一。
	if (source==15) {
		float across = abs(uv.y-0.50-flank*0.18*(uv.x-0.5)); // 两屏的遮条构成同一个倒八字。
		vec3 frame = mix(vec3(0.024,0.003,0.027),vec3(1.0,0.042,0.102),smoothstep(0.114,0.119,across)); // 禁播黑条的红线。
		film = mix(frame,film,step(0.128,across));
	}
	return film;
}

void fragment() {
	vec2 tab = min(UV,1.0-UV)*vec2(248.0,100.0); // 到玻璃胶圈的距离。
	float rim = min(tab.x,tab.y); // 在镜柜最内部压一条暗线。
	float line = floor(clock*17.0); // 过载只在模拟扫描时跳动。
	float track = sin(floor(27.0*UV.y)+line*3.0); // 一整行同时错位。
	vec2 feed = UV; // 信号错位不能越过玻璃物理边界。
	feed.x += step(0.38,track)*volts*cos(line)*0.12;
	vec3 c = video(clamp(feed,vec2(0.0),vec2(1.0))); // 镜面和机位共享这次真实拍摄。
	c *= (1.0-0.31*exp(-rim*0.3));
	c += vec3(0.72,0.93,1.0)*smoothstep(0.81,1.0,track)*volts*0.36;
	c = (c-0.33)*1.072+0.33;
	ALBEDO = max(vec3(0.0),c*flood);
}
