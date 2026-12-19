// 一套嘴型供实景原画和转播特写共用。锚点取自每张赛璐珞的唇线，独立于角色缩放。
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D mouth_sheet : source_color, filter_linear_mipmap, repeat_disable; // 四行四列的独立口型原画。
uniform vec4 seal; // 源贴图的口心、待遮原画的口部半径。
uniform float angle; // 唇线的顺时针角，弧度。
uniform vec2 size_px; // 每格 192×192 在当前原画上的覆盖范围。
uniform float frame; // 当前口型编号，范围 0 到 15。
uniform float footlight; // 只有台上这一具原画接两道偏色轮廓光。
uniform bool drawing; // 关闭时保留原画整张夸张表情。
uniform vec4 complexion : source_color; // 全身机位用的遮盖肤色。
uniform bool closeup; // 大屏近景从唇线上下取肤色。
varying vec4 tint; // 保留角色从后门走到台前时的受光色。

void vertex() {
	tint = COLOR;
}

// 在嘴角外取小片皮肤，排掉头发、牙、纸页、手套和下巴之外的空气。
vec4 swatch(vec4 sample_color) {
	float weight = sample_color.a*smoothstep(0.12,0.35,sample_color.g)*smoothstep(0.007,0.082,sample_color.r-sample_color.g); // 浅肤色时救回明度。
	weight *= (1.0-smoothstep(0.19,0.38,sample_color.r-sample_color.g))*smoothstep(0.801,0.942,sample_color.r);
	return vec4(sample_color.rgb*weight,weight);
}

void fragment() {
	vec2 p = UV / TEXTURE_PIXEL_SIZE - seal.xy; // 当前像素到原唇线中心的偏移。
	float c = cos(angle); // 反向旋转回未倾斜的口型。
	float s = sin(angle); // 同一旋转的纵向分量也用于取肤色。
	vec2 local = vec2(c*p.x + s*p.y, -s*p.x + c*p.y); // 沿唇线和垂直于唇线的两轴。
	float align_to_mouth = (frame==7.0 || frame==1.0) ? 0.068 : ((frame==10.0 || frame==3.0) ? 0.031 : 0.0); // 大开口从上唇向两边展开。
	vec2 lip = local / size_px + vec2(0.0,align_to_mouth); // 相对嘴片中心的归一位置。
	vec2 cell = vec2(mod(frame, 4.0), floor(frame / 4.0)); // 当前嘴片所在的行列。
	vec2 atlas = (cell + clamp(lip + 0.5, vec2(0.015), vec2(0.985))) / vec2(4.0,4.0); // 向内缩取样边界，防止相邻口型漏色。
	vec4 ink = texture(mouth_sheet, atlas); // 带透明度的新嘴片。
	vec4 base = texture(TEXTURE, UV); // 未经遮盖的原画。
	// 先抹去整张原画的旧唇线，再叠口型。遮盖和现时开口必须各自裁切，圆唇也能收住大笑的嘴角。
	if (drawing && all(lessThan(abs(local),max(size_px*0.497,seal.zw*1.21)))) {
		vec2 m = abs(local/seal.zw); // 顺着原画的唇线取圆角矩形，犬齿在口角而非椭圆中心。
		float edge = max(m.x,m.y)+0.219*min(m.x,m.y)*min(m.x,m.y); // 外接正方形的对角线略收。
		float cover = 1.0-smoothstep(0.936,1.19,edge); // 留一条很窄的羽化圈。
		vec2 a = vec2(c,s)*TEXTURE_PIXEL_SIZE; // 嘴角方向。
		vec2 b = vec2(-s,c)*TEXTURE_PIXEL_SIZE; // 去往鼻尖与下巴的方向。
		vec2 ray = a*local.x; // 大头照逐列取样。
		vec2 span = (closeup ? ray : a*(seal.z*0.91+1.74)); // 全身片在原嘴两侧取样。
		vec2 lift = b*(closeup ? seal.w*1.31+2.2 : seal.w*0.814+1.71); // 不抄到唇上牙齿高光。
		vec2 middle = seal.xy*TEXTURE_PIXEL_SIZE; // 口心。
		vec2 first = closeup ? middle+span : middle-span; // 靠近左嘴角。
		vec2 last = middle+span; // 靠近右嘴角。
		vec4 top = swatch(texture(TEXTURE,first-lift))+swatch(texture(TEXTURE,last-lift)); // 额侧。
		vec4 low = swatch(texture(TEXTURE,first+lift))+swatch(texture(TEXTURE,last+lift)); // 颏侧。
		vec4 film = mix(top,low,clamp(0.5+0.48*local.y/seal.w,0.0,1.0)); // 暖光与腮红保持原画渐变。
		vec3 skin = (film.rgb+0.141*complexion.rgb)/(film.a+0.141); // 旁边刚好有遮挡时向妆色过渡。
		if (!closeup) {
			skin = clamp(skin,vec3(0.891,0.727,0.746),vec3(1.0,0.896,0.911));
		}
		float print_ink = (abs(lip.x)<0.49 && abs(lip.y)<0.49) ? ink.a : 0.0; // 裁去相邻口型。
		// 上唇阴影为暗樱红，舌尖朝主灯。同一口型靠台上暖光和脸颊的明暗接入原画。
		float inner = smoothstep(0.045,0.296,ink.r-ink.g); // 排除白色齿尖与浅墨线。
		float side = smoothstep(-0.173,0.22,lip.y-0.12*lip.x); // 口腔深处压暗。
		ink.rgb *= mix(vec3(1.0),mix(vec3(0.77,0.71,0.86),vec3(1.053,1.047,1.094),side),inner);
		ink.rgb += inner*vec3(0.104,0.149,0.149)*smoothstep(0.571,0.839,ink.r)*side;
		base.rgb = mix(mix(base.rgb,skin,cover),ink.rgb,print_ink);
	}
	if (footlight>0.001 && base.a>0.08) {
		vec2 d = vec2(4.6,5.8)*TEXTURE_PIXEL_SIZE; // 从两侧上方滑过外轮廓。
		float a = 1.0-texture(TEXTURE,UV-d).a; // 靠近左灯的肩、发梢和鞋尖。
		float b = 1.0-texture(TEXTURE,UV-d*vec2(-1.0,1.0)).a; // 右灯沿白发和掌外缘勾画。
		vec3 edge = a*vec3(0.11,0.74,0.95)+b*vec3(1.0,0.084,0.26); // 粉蓝逆光与对白的面光独立。
		base.rgb += edge*footlight*(1.13-0.6*base.r);
	}
	COLOR = base * tint;
}
