// 种子袋。水线下的价签和缩略图共用卡面，原生冷却遮罩始终在最前面。
shader_type canvas_item;
render_mode unshaded;
uniform int variety; // 普通、紫卡、模仿，负数为空槽。
uniform float selection; // 手持这一袋时，袋口的金光和可落水线同步呼吸。
uniform float light; // 仅在有输入时滑过的亮边。
varying vec4 dye; // 记录不可用等外部状态的着色。
void vertex() {
	dye = COLOR;
}

// p 为相对太阳中心的逻辑像素。花瓣形光芒不使用字体占位。
float sun(vec2 p) {
	float r = length(p); // 太阳半径。
	float ray = .5+.5*cos(atan(p.y,p.x)*8.); // 八道线。
	return 1.-smoothstep(3.6,4.44,r-pow(ray,2.)*2.);
}

void fragment() {
	vec2 p = UV*vec2(50.,70.); // 原生卡槽尺寸。
	vec2 c = p-vec2(25.,35.); // 卡面中心。
	float r = c.y<0.?8.7:6.; // 上方圆弧更大。
	vec2 u = abs(c)-vec2(24.3,34.45)+r; // 到外沿的距离。
	float d = length(max(u,vec2(0.))) + min(max(u.x,u.y),0.)-r; // 圆角矩形。
	float aa = max(.4,.54*fwidth(d)); // 亚像素包边。
	vec3 leaf = vec3(.244,.576,.397); // 内圈色与植物大体同调，保留紫卡语义。
	if (variety==1) {leaf=vec3(.492,.283,.616);}
	if (variety==2) {leaf=vec3(.372,.43,.48);}
	vec3 ink = leaf*.55+vec3(.0,.01,.067); // 内圈的深色掐丝。
	vec3 pearl = vec3(.968,.951,.73); // 珠光包边。
	float a = length((p-vec2(19.,19.))*vec2(.023,.019)); // 高处透下的斜光。
	vec3 paper = mix(.87*leaf, vec3(.98,1.,.868),clamp(1.-a*.95,.0,1.)); // 冰玉底。
	paper += (1.-smoothstep(.0,.54,abs(UV.x+UV.y*.55-.46)))*vec3(.098,.127,.16);
	float line = p.y-52.4+1.25*cos(c.x*.125); // 价签上沿弯成轻微水波。
	paper = mix(paper,ink*.76,smoothstep(-1.1,.4,line));
	paper = mix(paper,pearl,.81*(1.-smoothstep(.04,.93,abs(line))));
	vec2 stamp = p-vec2(38.6,60.45); // 价格左侧留给原生排版。
	paper = mix(paper,mix(vec3(1.,.685,.162),vec3(1.,.993,.725),1.-smoothstep(1.,4.,length(stamp))),sun(stamp));
	paper = mix(paper,ink,.82*(1.-smoothstep(.18,1.15,abs(d+2.19))));
	paper = mix(paper,pearl,.96*(1.-smoothstep(.46,aa+.56,abs(d+.92))));
	float tip = abs(c.x)+abs(p.y-4.)*1.84; // 卡袋封口处的金色小叶。
	paper = mix(paper,ink,.84*(1.-smoothstep(3.3,4.37,tip)));
	paper = mix(paper,pearl,1.-smoothstep(1.35,2.66,tip));
	if (variety<0) {
		paper = mix(vec3(.057,.187,.193),vec3(.315,.543,.417),smoothstep(-2.9,-.61,d));
	}
	paper += vec3(.149,.144,.067)*light;
	float held = (1.-smoothstep(.2,3.7,abs(d+1.45)))*selection; // 持牌时亮起上沿和短边。
	paper = mix(paper,vec3(1.,.808,.278),held*.938);
	paper += vec3(.31,.36,.17)*held*(1.-smoothstep(.0,1.,abs(c.x)*.052));
	COLOR = vec4(paper,1.-smoothstep(-aa,aa,d))*dye;
}
