// 一次提交所有水幕与离散水滴。每个实例沿自身抛物线推进，落地后只留地面涟漪。
shader_type canvas_item;
render_mode unshaded, blend_add;

// 分别为战斗秒数、底鼓强度和高频亮度。
uniform vec3 cue = vec3(0.0);
// 横截面位置、弧线位置、喷流内的波相和几何类型。
varying vec4 flow;
// 霓虹色相、独立相位、粗细和亮度包络。
varying vec4 ink;

void vertex() {
	vec2 landing = INSTANCE_CUSTOM.xy; // 弹道落点相对于喷口的位置。
	float h = INSTANCE_CUSTOM.z; // 喷流的基准弧高。
	float kind = floor(INSTANCE_CUSTOM.w); // 连续水束、普通光滴和折射星芒。
	float age = cue.x - fract(INSTANCE_CUSTOM.w); // 各束的时间错落。
	float seed = COLOR.g; // 每束水柱上相位独立的光斑。
	float life = clamp(0.054*sqrt(h),0.236,0.678); // 同一重力下飞行时间随高度平方根增长。
	float train = 0.158 + seed*0.079; // 连续出水时长。
	float end = clamp(age/life,0.0,1.0); // 第一颗水珠。
	float begin = clamp((age-train)/life,0.0,1.0); // 最后一颗水珠。
	float s = kind < 0.5 ? mix(begin,end,UV.y) : end; // 归一化飞行进度。
	float wave = age - life*s; // 此处的水珠离开发光喷口的时刻。
	float pulse = sin(27.0*wave+seed*6.283); // 流体中沿弧线向前传播的细波。
	h *= 0.95 + 0.16*cue.y + 0.027*pulse; // 鼓点抬高波峰，保持喷口与落点固定。
	vec2 pos = landing*s - vec2(0.0,4.0*h*s*(1.0-s)); // 屏幕空间的投影抛物线。
	vec2 speed = landing + vec2(0.01,4.0*h*(2.0*s-1.0)); // 投影切向量。
	vec2 dir = speed / max(length(speed),0.001); // 亮滴长轴沿运动方向。
	vec2 across = vec2(-dir.y,dir.x); // 水幕截面的法向量。
	vec2 q = UV*2.0-1.0; // 从中心线向两侧展开。
	float size = 0.63 + 0.53*COLOR.b; // 每束不同的初始口径。
	float alpha = smoothstep(0.0,0.032,age); // 起喷不产生静止亮片。
	if (kind < 0.5) {
		float taper = smoothstep(0.0,0.21,UV.y)*(1.0-smoothstep(0.76,1.0,UV.y)); // 首尾收尖，避免水柱平切。
		float width = mix(8.5,4.5,s)*size*(1.0+0.12*pulse)*(0.31+0.69*taper); // 越靠近弧顶的水越细。
		pos += across*(0.7+1.4*s)*sin(45.0*wave+seed*37.0)*sin(3.14159*s);
		pos += across*q.x*width;
		alpha *= 1.0-smoothstep(life+0.009,life+train,age);
	} else {
		float stretch = clamp(length(speed)*0.021,1.4,7.2); // 弧顶缩成圆滴，落下时拖出短尾。
		if (kind > 1.5) {
			pos += q*(7.0+6.5*size); // 星芒保持屏幕上的竖直朝向。
		} else {
			pos += (across*q.x*3.2 + dir*q.y*(3.2+stretch))*size;
		}
		alpha *= 1.0-smoothstep(life-0.064,life,age);
	}
	VERTEX = pos;
	flow = vec4(q.x,s,wave,kind);
	ink = vec4(COLOR.rgb,alpha*(1.0-smoothstep(0.88,1.03,cue.x)));
}

void fragment() {
	float s = flow.y; // 抛物线进度。
	float seed = ink.g; // 随机初相位。
	float hue = ink.r; // 同一喷口的亮滴稍有色散。
	vec3 cyan = vec3(0.015,0.78,1.0); // 招牌的蓝绿灯管。
	vec3 pink = vec3(1.0,0.026,0.39); // 品红侧灯。
	vec3 violet = vec3(0.39,0.094,1.0); // 弧顶向紫过渡。
	vec3 gold = vec3(1.0,0.54,0.082); // 少量灯泡色光滴。
	vec3 tint = mix(cyan,pink,smoothstep(0.17,0.59,hue)); // 流光主色。
	tint = mix(tint,violet,0.58*smoothstep(0.18,0.93,s));
	tint = mix(tint,gold,smoothstep(0.79,0.97,hue));
	vec3 white = mix(tint,vec3(1.0),0.68); // 炽亮的折射芯。
	vec3 light; // 本片发出的加色光。
	if (flow.w < 0.5) {
		float w = abs(flow.x); // 到喷流中心线的距离。
		float head = smoothstep(0.0,0.23,UV.y)*(1.0-smoothstep(0.86,1.0,UV.y)); // 弧线两端逐渐收细。
		float beads = 0.5+0.5*sin(161.0*flow.z+seed*17.0+8.0*s); // 水束破碎后随水飞行的亮节。
		float broken = smoothstep(0.29,0.88,s); // 过了弧顶后分裂成串珠。
		float jet = mix(1.0,0.055+1.34*smoothstep(0.48,1.0,beads),broken); // 水束连续性。
		float film = exp2(-w*w*5.4); // 彩色折光外缘。
		float core = exp2(-w*w*92.0); // 冷白细芯。
		float thread = exp2(-pow(abs(w-0.36)*11.0,2.0)); // 边沿折射的两条细丝。
		light = tint*(0.24*film+jet*(0.53*exp2(-w*w*22.0)+0.21*thread))
				+ white*core*jet*(0.62+0.22*cue.z);
		light *= head*(1.0-0.48*s)*(0.82+0.24*ink.b)*mix(0.6,1.0,smoothstep(0.03,0.28,s));
	} else {
		vec2 p = abs(UV*2.0-1.0); // 水滴局部空间。
		float r2 = dot(p,p); // 径向平方距离。
		float blink = 0.5+0.5*sin(s*16.4+seed*54.0); // 水珠翻转时掠过的高光。
		if (flow.w > 1.5) {
			float glint = exp2(-64.0*p.x*p.y - 4.1*(p.x+p.y)); // 四尖星形的折射。
			light = (white*glint*2.35+tint*0.48*exp2(-11.0*r2))*(0.08+blink*blink);
		} else {
			light = (tint*0.89*exp2(-6.5*r2)+white*1.05*exp2(-23.0*r2))*(0.42+blink*0.67);
		}
		light *= 0.83 + 0.56*cue.z;
	}
	COLOR = vec4(light*ink.a,1.0);
}
