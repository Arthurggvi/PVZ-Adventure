// 撞上玩家这一侧的玻璃。采样当前帧的实况，击打附近的裂片错位，缺口后面仍然有人看。
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D exposed : hint_screen_texture, repeat_disable, filter_linear; // 含真实棋盘、字幕、预警和卡槽。
uniform sampler2D eyes : source_color, repeat_disable, filter_linear; // 拆了节目单的那只眼。
uniform sampler2D shock : source_color, repeat_disable, filter_linear; // 话筒开花时瞬间尴尬。
uniform vec4 tear; // 破口中心像素、棱镜冲击、撕破的洞。
uniform vec4 pressure; // 油墨强度、撞击后的秒数、换片、反冲方向。
uniform sampler2D trick : source_color, repeat_disable, filter_linear; // 第七把刀后面憋不住的笑脸。
uniform float blade; // 刀尖擦过镜头时张开一道斜切口。
uniform vec2 sight; // 指针引起的目光偏移。

// [param facet] 为玻璃自内向外的扇区序号。每次重画都留在原位。
float pick(float facet) {
	return fract(sin(facet*9.717+16.24)*437.734);
}

// [param x] 是碎裂棱线中的位置，[param salt] 区分两处断层。线性拼接保留断面锐角。
float splinter(float x, float salt) {
	float index = floor(x); // 当前碎玻璃端点。
	return mix(pick(index+salt),pick(index+salt+1.0),fract(x));
}

void fragment() {
	vec2 point = UV*vec2(1600.0,900.0); // 画框已被倾斜，取玻璃自己的坐标。
	vec2 d = point-tear.xy; // 破洞从何处扩散。
	float radius = length(d); // 到爆点的距离。
	float angle = atan(d.y,d.x)+0.06; // 起裂角度。
	float ray = angle*3.8197186; // 二十四道主破口，扇区宽度不均。
	float bend = 0.32*splinter(radius*0.018,7.41)+0.19*splinter(radius*0.044,13.62); // 沿断点折线偏转。
	float rays = ray+0.39*splinter(ray,19.23)+bend; // 在相邻扇区共享同一条边。
	float id = floor(rays); // 本片固定纹理。
	float seed = pick(id); // 片长和反射方向按片独立。
	float f = fract(rays); // 片内由左至右的距离。
	float edge = min(f,1.0-f)*max(1.0,radius)*0.262; // 扇形距离转为玻璃上的线宽。
	float scale = min(1.0,8.7*pressure.y+0.16); // 两三格后裂到外沿。
	float extent = (276.0+seed*749.0)*scale; // 每条主裂纹都在不同的位置收尾。
	float branch = abs(radius-(117.0+163.0*seed+65.0*(1.0-f)+13.0*splinter(f*4.0,id))); // 片间横向裂口。
	float branch2 = abs(radius-(367.0+119.0*seed+61.0*f+19.0*splinter(f*3.0,id))); // 破洞外面的横向折线。
	float web = min(edge,min(branch,branch2)+7.0*step(0.47,seed)); // 限制二次破裂。
	float length_mask = 1.0-smoothstep(0.35*extent,extent,radius); // 不能在棋盘上留长久白纹。
	float seam = 1.0-smoothstep(0.13,1.22,web); // 玻璃的受光折边。
	float chip = 1.0-smoothstep(0.17,4.11,web); // 片底的深色背光。
	float crown = length(d*vec2(0.63,1.49)); // 镜头上的横向破孔。
	float ridge = splinter(ray*1.5,8.01); // 直线与孤立的锐角过渡。
	float outline = (111.0+54.0*ridge+16.0*splinter(ray*3.0,1.8))*tear.w; // 一张破碎的银幕。
	float eye = smoothstep(0.0,0.09,tear.w)*(1.0-smoothstep(outline-2.0,outline,crown)); // 通过缺口窥视的实际范围。
	float rim = 1.0-smoothstep(0.76,2.91,abs(crown-outline)); // 切口上的银边。
	float fine = clamp((tear.z+tear.w*0.81)*length_mask,0.0,1.0); // 玻璃痕迹。
	vec2 drift = vec2(pressure.w*pick(id+7.0)-0.43,seed-0.5); // 每块小棱镜折射不同的像素。
	vec2 uv = SCREEN_UV+drift*SCREEN_PIXEL_SIZE*(fine*tear.z*14.0); // 只有受伤小片的坐标发生变化。
	vec3 col = texture(exposed,uv).rgb; // 全游戏的即时画面。
	float light = dot(col,vec3(0.32,0.568,0.112)); // 保留深色外描边与浅色原画的层次。
	vec3 poster = mix(vec3(0.023,0.009,0.066),vec3(0.96,0.035,0.124),smoothstep(0.18,0.247,light)); // 两套金属版。
	poster = mix(poster,vec3(1.0,0.921,0.756),smoothstep(0.433,0.514,light)); // 镜头瞬间过曝。
	col = mix(col,poster,min(1.0,pressure.x));
	col *= 1.0-0.74*chip*fine;
	col += fine*(vec3(0.98,0.91,0.848)*seam+vec3(0.083,0.039,0.061)*seed*tear.z);
	if (tear.w>0.0) {
		vec2 pos = d-vec2(24.0,11.0)*sight; // 她从洞后侧过脸追视。
		vec2 first = pos/vec2(1826.0,1217.33)+vec2(0.332,0.395); // 怒眼的瞳孔。
		vec2 next = pos/vec2(1164.0,654.75)+vec2(0.354,0.429); // 愣住时更细的瞳仁。
		vec3 glance = mix(texture(eyes,first).rgb,texture(shock,next).rgb,step(0.5,pressure.z)); // 不溶解两张表情。
		float lid = 1.0-smoothstep(0.15,0.47,abs(pressure.z-0.5)); // 换片的一瞬眨眼。
		col = mix(col,glance*(1.0-lid)*(0.65+0.35*smoothstep(0.0,49.0,outline-crown)),eye);
		float fracture = smoothstep(-0.5,0.0,crown-outline)*(1.0-smoothstep(0.0,9.0+28.0*seed,crown-outline)); // 碎片厚度。
		vec3 glint = mix(vec3(0.071,0.008,0.06),vec3(0.83,0.747,0.91),step(0.48,ridge)); // 亮边和逆光面分开。
		col = mix(col,glint,fracture*tear.w);
		col = mix(col,vec3(1.0,0.92,0.79),rim*tear.w*0.87);
	}
	if (blade>0.0) {
		vec2 cut = point-vec2(800.0,213.0); // 刀背向下压在前排格子正上方。
		float tip = cut.y+0.094*cut.x; // 反斜线越过眼心。
		float spread = blade*(100.0-0.074*abs(cut.x)); // 决不盖住操作中的第一行。
		float dist = abs(tip)-spread; // 两片之间的撕裂宽度。
		float silk = smoothstep(-2.0,1.0,spread-abs(tip)); // 张开后人物仍沿原画比例。
		vec2 gap = vec2(cut.x,tip)/vec2(1947.0,1094.0)/(1.0+0.092*(1.0-blade)); // 画幅稍宽于整个游戏。
		vec3 look = texture(trick,gap+vec2(0.502,0.466)).rgb; // 一闪而过的挑衅。
		float fade = (1.0-smoothstep(253.0,413.0,point.y))*blade; // 只在上层衬出亮边。
		col *= 1.0-0.41*fade;
		col = mix(col,look,silk);
		col = mix(col,vec3(0.078,0.011,0.083),fade*(1.0-smoothstep(1.0,16.0,abs(dist-7.0))));
		col += vec3(1.0,0.81,0.54)*(1.0-smoothstep(0.71,4.21,abs(dist)))*sqrt(blade);
	}
	COLOR = vec4(col,1.0);
}
