// 延续公共切入的斜率、双边、切口和双层速度线。玻璃海茶室只透在斜幕内。
shader_type canvas_item;
render_mode unshaded;
// 由本皮肤绑定的茶室与店徽图集。
uniform sampler2D salon : source_color, filter_linear, repeat_disable;
uniform sampler2D badges : source_color, filter_linear, repeat_disable;
// 公共时间轴控制的技能釉色、前后缘、暗场、速度线相位以及刀口参数。
uniform vec4 accent : source_color = vec4(1.0);
uniform float leading_edge = 1.36;
uniform float trailing_edge = 1.36;
uniform float dim = 0.0;
uniform float travel = 0.0;
uniform float blade_exit = 0.0;

// 以行号固定速度线的长短。
float variation(float row) {
	return fract(fract(row*0.1031)*(35.32+row));
}

// 使用原幕布的行距和流向，保留由线尾到线尖的透明度变化。
float streaks(vec2 p, float count, float shift, float seed) {
	float lane = p.y*count; // 速度线所在行。
	float row = floor(lane)+seed; // 远近行的种子。
	float key = variation(row); // 线长变化。
	float length_limit = mix(0.12,0.51,key*key); // 可见区间。
	float along = fract(p.x*(1.2+key*0.7)+shift+variation(row+17.0)); // 随时钟向左流动。
	float tail = smoothstep(0.01,length_limit*0.82,along); // 发光拖尾。
	float tip = 1.0-smoothstep(length_limit*0.84,length_limit,along); // 收口。
	float width = mix(0.08,0.19,key)*(0.4+0.6*tail); // 尖端略粗。
	float line = 1.0-smoothstep(width,width+fwidth(lane),abs(fract(lane)-0.5)); // 细线抗锯齿。
	return line*tail*tip*mix(0.3,1.0,key);
}

void fragment() {
	vec2 p = vec2(UV.x, UV.y+(UV.x-0.5)*0.108); // 与原版完全相同的斜幕轴。
	float crossband = abs(p.y-0.5); // 离幕心的距离。
	float sweep = UV.x + (UV.y-0.5)*0.77; // 同方向快速切入和反向收边。
	float edge = min(sweep-leading_edge,trailing_edge-sweep); // 幕内为正。
	float reveal = smoothstep(-0.007,0.007,edge); // 开幕比例。
	float panel = (1.0-smoothstep(0.214,0.222,crossband))*reveal; // 主幕范围。
	float rim = 1.0-smoothstep(0.001,0.004,abs(crossband-0.220)); // 亮边。
	rim += 0.61*(1.0-smoothstep(0.001,0.003,abs(crossband-0.235)));
	float outer = smoothstep(0.03,0.19,crossband); // 两缘速度线较密。
	float slow = streaks(p,91.0,travel*0.61,11.0)*(0.08+outer*0.35); // 远层。
	float fast = streaks(p,54.0,travel,57.0)*(0.13+outer*0.81); // 近层。
	float trails = max(slow,fast)*(1.0-smoothstep(0.216,0.302,crossband)); // 部分线条越过边框。
	float blade = exp(-abs(edge)*78.0)*(1.0-smoothstep(0.20,0.26,crossband)); // 擦入金光。
	vec2 scene_uv = vec2(UV.x*0.93 + 0.020*travel,0.42+(p.y-0.5)*1.08); // 室内景深稍慢于人物。
	vec3 room = texture(salon,scene_uv).rgb; // 窗口只在人物一侧打开。
	float window = smoothstep(0.42,0.78,UV.x); // 左边压低细节，托住原技能字形。
	vec3 velvet = mix(vec3(0.017,0.051,0.08),vec3(0.035,0.21,0.215),p.x); // 深青绒布。
	vec3 gold = vec3(1.0,0.79,0.45); // 黄铜饰边。
	vec3 ink = mix(velvet,room*vec3(0.81,0.91,0.94),0.38+0.42*window); // 保留茶室层次。
	ink += accent.rgb * (0.045+0.052*step(0.69, p.x+p.y*0.67)) + outer*0.022;
	// 技能字上方的小珐琅章随速度线旋出，不占用标题和人物间的空隙。
	float aspect = SCREEN_PIXEL_SIZE.y/SCREEN_PIXEL_SIZE.x; // 按通用画幅居中。
	vec2 q = (UV-0.5)*vec2(max(aspect,1.777),max(1.0,1.777/aspect))+vec2(0.365,0.143); // 标题上方的装饰中心。
	float scale = smoothstep(0.52,1.42,travel); // 徽记展开。
	if (max(abs(q.x),abs(q.y)) < 0.040*scale) {
		vec4 mark = texture(badges,(vec2(2.5,1.5)+q/(0.08*scale))/vec2(3.0,2.0)); // 船锚珐琅徽。
		ink = mix(ink,mark.rgb,mark.a);
	}
	ink += gold*(1.0-smoothstep(0.0006,0.0023,abs(q.y)))*smoothstep(0.037,0.05,abs(q.x))*(1.0-smoothstep(0.095,0.203,abs(q.x)/max(0.01,scale)));
	float shine = pow(max(0.0,cos(15.0*UV.x+travel*6.3)),16.0); // 镀金反射。
	float lines = (rim*(0.83+0.17*shine)+trails)*reveal + blade; // 加亮区间。
	float veil = dim*0.67; // 上下露出的棋盘比普通切入更亮。
	float coverage = clamp(max(panel*0.92,lines),0.0,1.0); // 保留战场动态。
	float alpha = coverage + veil*(1.0-coverage); // 幕外只压暗，不盖住棋盘。
	vec3 lit = ink + mix(gold,accent.rgb,0.36)*lines + gold*(rim*shine*0.3+blade*0.73); // 切边亮于幕身。
	COLOR = vec4(mix(vec3(0.018,0.041,0.052),lit,coverage/max(alpha,0.001)),alpha);
}
