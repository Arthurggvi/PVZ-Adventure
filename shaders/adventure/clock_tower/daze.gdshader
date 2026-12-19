// 织布机停摆时，金星拖着双股游丝绕额甲飞转。先在背板的米制坐标里走弧线，再投到机台镜头。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform vec4 timing; // 连续停摆秒、最近冲击秒、展开量和收光量。
varying flat int part; // 两股游丝、铜火、光晕、星框、金面、闪光。
varying vec2 local; // 丝带纵横坐标或碎屑截面。
varying vec3 lens; // 观察空间内的真实切面位置。
varying float gleam; // 每枚星的反光峰值或铜火的剩余热度。

mat2 spin(float a){
	vec2 d = vec2(cos(a),sin(a)); // 平面内有向旋转。
	return mat2(d,vec2(-d.y,d.x));
}

// 两轨在每枚星的首尾相交，内侧游丝绕着外丝反捻。
vec3 path(float a,float braid,float lift){
	float wave = sin(3.*a-4.1*timing.x); // 还未消散的弹性波。
	float radius = 1.62+.081*wave-.24*braid; // 展开的金丝半径。
	return lift*vec3(-1.23+radius*cos(a),2.38+.293*sin(a)+.124*wave+.17*braid,.75+.83*radius*sin(a));
}

void vertex(){
	part = int(UV.x+.5);
	float id = UV.y; // 轨道上的第几颗星，或火星发射序号。
	float t = timing.x; // 续期不倒退。
	float lift = timing.z*(1.+.144*sin(21.*t)*exp(-3.78*t)); // 弹出后回到稳定轨道。
	float angle = id*TAU/3.+5.67*t+1.13*(1.-exp(-7.*t))+.168*sin(5.17*t); // 起步快，随后平顺走时。
	vec3 hub = MODELVIEW_MATRIX[3].xyz; // 机芯表面随压身一起下沉的金轴。
	mat3 frame = mat3(MODELVIEW_MATRIX); // 以机台竖轴为上方。
	vec3 p = hub; // 观察空间内的顶点。
	local = VERTEX.xy;
	gleam = pow(.5+.5*cos(2.*angle-.28),7.);
	if(part<2){
		float u = VERTEX.x; // 沿弧长回溯至上一颗星。
		float a = angle-u*TAU/3.; // 首尾相接，投影时保留前后高差。
		float weave = float(part)*sin(u*TAU); // 两股交织的相位。
		p += frame*path(a,weave,lift);
		vec2 v = (frame*(path(a+.013,weave,lift)-path(a-.013,weave,lift))).xy; // 朝向屏幕、垂直于轨道切线的截面。
		vec2 edge = vec2(-v.y,v.x)/max(length(v),.0001); // 展开前不归一化零向量。
		p.xy += edge*VERTEX.y*lift*(part==0?.145:.107);
	}else if(part==2){
		float seed = fract(.61803399*id+.117); // 等角分布中打散长短和初速。
		float age = timing.y-.076*fract(.317*id); // 飞轮连续擦碰数个轮齿。
		float life = .227+.387*seed; // 小铜片冷却更快。
		float h = max(.0,age); // 飞行秒数。
		float azimuth = 2.39996*id; // 切向抛射方位。
		vec3 velocity = vec3(cos(azimuth)*5.5,3.57+3.33*fract(id*.743),sin(azimuth)*4.9); // 离轴速度。
		vec3 gravity = vec3(.0,-24.6,.0); // 井内重力。
		vec3 tangent = frame*(velocity+gravity*h); // 曳光长轴顺着当前速度。
		gleam = step(.0,age)*(1.-smoothstep(.017,life,h));
		p += frame*(velocity*h+.5*gravity*h*h);
		p += (VERTEX.x-1.)*tangent*.053*gleam;
		p.xy += normalize(vec2(-tangent.y,tangent.x)+vec2(.0001))*VERTEX.y*.039*gleam;
	}else{
		p += frame*path(angle,.0,lift);
		float radius = lift*(.394+.043*sin(angle)); // 经过近侧时反光面略微张开。
		vec3 jewel = VERTEX; // 星尖绕自身金轴进动，尖顶高出斜面。
		if(part==3 || part==6){
			local.x = 2.*local.x-1.;
			jewel.xy = local*(part==3?1.88:1.49);
			jewel.z = part==3?-.12:.39;
		}
		jewel.xy = spin(.43*sin(2.*angle)+.51*t+id)*jewel.xy;
		jewel.xz = spin(.44*cos(angle))*jewel.xz;
		jewel.yz = spin(.27*sin(angle+.36))*jewel.yz;
		p += radius*jewel;
	}
	lens = p;
	POSITION = PROJECTION_MATRIX*vec4(p,1.);
}

void fragment(){
	vec3 color = vec3(.0); // 按金丝温度和切面朝向给色。
	float alpha = 1.; // 只有光晕和丝尾使用软边。
	if(part<2){
		float d = abs(local.y); // 到丝心的横向距离。
		float strength = 1.-smoothstep(.025,1.,local.x); // 星尖后缘明亮，向上一颗星收细。
		float tick = 1.-smoothstep(.024,.109,abs(fract(8.*local.x+.5)-.5)); // 内缘二十四道短刻痕。
		float wire = 1.-smoothstep(.038,.267+strength*.141,d); // 金丝中央的实线高光。
		color = part==0 ? mix(vec3(.93,.279,.034),vec3(1.24,1.05,.58),wire)
			: mix(vec3(.069,.61,.91),vec3(.721,1.13,1.31),wire);
		alpha = (wire+.445*exp2(-6.*d*d))*(.26+.663*strength);
		if(part==1) alpha = max(.66*alpha,tick*(1.-smoothstep(.484,.938,d)));
	}else if(part==2){
		color = mix(vec3(1.,.216,.028),vec3(1.34,1.14,.731),gleam*local.x);
		alpha = gleam*smoothstep(.0,.72,local.x)*(1.-smoothstep(.21,1.,abs(local.y)));
	}else if(part==3){
		color = vec3(1.,.433,.036);
		alpha = (.593+.347*gleam)*exp2(-4.17*dot(local,local));
	}else if(part==4){
		color = vec3(.239,.085,.029);
	}else if(part==5){
		vec3 n = normalize(cross(dFdx(lens),dFdy(lens))); // 每个三角切面独立反射窗光。
		float light = dot(n,normalize(vec3(-.58,.67,.47))); // 上半部从柠檬金过渡到亮釉。
		float flash = pow(abs(dot(n,normalize(vec3(.4,.33,.83)))),17.); // 翻动时单独掠过每条斜棱。
		color = mix(vec3(.976,.41,.036),vec3(1.25,1.037,.471),smoothstep(-.41,.82,light));
		color += vec3(.468,.688,.834)*(flash+.31*gleam);
	}else{
		vec2 q = abs(local); // 星芯处的十字衍射与细小蓝白宝石。
		float gem = 1.-smoothstep(.078,.199,q.x+q.y); // 镶座边沿。
		float ray = exp2(-33.*min(q.x,q.y)-3.*max(q.x,q.y)); // 反光强时拉长，边缘完全消隐。
		color = mix(vec3(.36,.889,1.27),vec3(1.42,1.36,1.21),gleam);
		alpha = gem+ray*(.277+2.12*gleam);
	}
	ALBEDO = color;
	ALPHA = clamp(alpha*timing.w,0.,1.);
}
