// 让同一盏灯在上下层之间落在真实的焦点和角度上。覆盖在木纹和镶条上，角色画在光池前面。
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform vec4 notes; // 低音、镲片、管乐及实测起音幅度。
uniform vec4 wash; // 侧灯开度、强奏、休止、小节内对位。
uniform vec4 port : source_color; // 面对剧场时左侧的入射灯片。
uniform vec4 starboard : source_color; // 面对剧场时右侧的入射灯片。
uniform vec4 faders; // 两翼收光、排灯、侧光和漆面亮度推子。
uniform float late; // 深夜色彩的分界。
uniform float dim; // 镜头上移时额外收光。
uniform vec2 aim; // 台上两盏灯的实际落点。
uniform vec4 drive; // 总闸、落脚、起跳及掌声的瞬时状态。

// 两片叶子里的扇形投影。按地板投影点 p、入射点 origin、方向 slope 和扇形开度 zoom 计算。
float fan(vec2 p, float origin, float slope, float zoom) {
	float depth = 1.0+0.72*p.y; // 纵向透视。
	float aim_x = (p.x-origin-slope*p.y)/(depth*zoom); // 灯轴附近的相对角度。
	float occlusion = 1.0-smoothstep(73.0,179.0,abs(aim_x)); // 两侧挡片的开口。
	float f = 0.52+0.25*cos(0.036*aim_x)+0.22*cos(0.097*aim_x); // 条形镂空灯片。
	return (0.36+0.64*f)*occlusion;
}

void fragment() {
	vec2 uv = UV; // 透视台面相对位置。
	vec2 p = vec2(uv.x*1600.0-800.0,uv.y); // X 相对台口中心的长度，Y 相对幕布的深度。
	float hand = drive.w; // 观众反应为前沿加一点橘色。
	float bounce = max(drive.y,notes.x); // 舞者和底鼓共同决定倒影。
	float top = 1.0-smoothstep(0.0,0.131,p.y); // 台唇对第一排的遮蔽。
	float front = smoothstep(0.82,0.94,p.y); // 近侧的台口。
	float x = abs(p.x)/(1.0+0.12*p.y); // 投影前的离轴距离。
	float edge = smoothstep(437.0,795.0,x); // 两侧幕布遮到演员脚下。
	float mottling = sin(128.2*p.y+sin(0.064*p.x)+2.97*cos(0.038*p.x))+0.39*sin(56.63*p.x+347.0*p.y); // 漆面木丝。
	float wrinkle = sin(788.0*p.y+0.001*p.x)+0.32*sin(1502.0*p.y); // 横向的磨痕。
	float fall = exp2(-6.0*p.y); // 从台口投下的虚像光程。
	float glaze = (1.0-front)*smoothstep(0.003,0.059,p.y); // 圈定地板上下边缘。
	vec3 pink = starboard.rgb; // 右侧灯罩的颜色。
	vec3 blue = port.rgb; // 左侧灯罩的颜色。
	vec3 amber = mix(pink,blue,smoothstep(-720.0,720.0,p.x)); // 台唇颜色与上层实际灯带一致。
	float led = (p.y-0.063)+0.00172*wrinkle+0.0014*mottling; // 反射随木纹闪烁。
	float chase = 1.0-smoothstep(27.0,276.0,abs(x-(1.0-sin(wash.w*PI*0.25))*306.0)); // 映出上方灯带最亮的那段。
	float wet = 0.82+0.11*wrinkle+0.11*mottling; // 薄漆表面微弱的各向异性。
	vec3 bulbs = amber*wet*(0.45+0.28*wash.y+0.31*chase+0.14*hand)*(0.15*exp2(-98.0*abs(led))+0.12*exp2(-16.0*abs(led))); // 只落在第一排背面。
	// 两道向外发散的彩色侧光，以及从舞台中缝打到观众脚边的图案。
	float pool_a = fan(p,-356.0,aim.x-1116.0,1.11); // 左屏的反光。
	float pool_b = fan(p,356.0,aim.y-484.0,1.11); // 右屏的反光。
	float ray_a = fan(p,aim.x-800.0,(aim.x-682.0)*2.48,0.54); // 顶灯随拧动改变扇叶落点。
	float ray_b = fan(p,aim.y-800.0,(aim.y-918.0)*2.48,0.57); // 另一束，走反拍。
	float pole = 1.0-smoothstep(21.0,296.0,x); // 追光中线。
	float swish = 0.51+0.29*fall+0.13*mottling; // 侧光受木纹调制。
	vec3 lamps = (pool_a*blue+pool_b*pink)*(0.14*fall+0.054)*swish;
	lamps += (ray_a*blue+ray_b*pink)*(0.042+0.021*bounce+0.011*drive.z)*swish;
	lamps += vec3(1.0,0.57,0.24)*pole*fall*0.18*wet;
	// 烧金边直接接收倒影。过门和角色的影子仍由棋盘负责。
	vec3 fill = mix(blue,pink,smoothstep(-550.0,550.0,p.x))*(0.09+0.052*bounce)*edge;
	vec3 reflection = ((bulbs+lamps)*wash.x+fill)*glaze*faders.w*drive.x;
	float near = smoothstep(0.55,0.87,p.y); // 近端从锈红过渡到葡萄紫。
	float cover = max(max(0.56*top,0.52*front),0.73*edge); // 台口边缘较深的阴影。
	float shade = clamp(0.096+0.128*near+0.096*late+dim+cover+0.23*faders.x,0.04,0.97); // 给绿色角色留出明度。
	vec3 tone = mix(vec3(0.046,0.009,0.073),vec3(0.038,0.027,0.17),late); // 背光环境里的暗面。
	tone += vec3(0.048,0.0,0.066)*near*(1.0-front);
	COLOR = vec4(tone*shade+reflection,shade);
}
