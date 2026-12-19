// 茶匙与瓷壶的贴地冲击。蜂蜜色液面、奶沫拉花和冲击亮边沿投影椭圆向外扩散。
shader_type canvas_item;
render_mode unshaded;
// 实际战斗秒数、入射相位与按格距给出的影响范围。
uniform float age = 0.0;
uniform float phase = 0.0;
uniform vec2 extent = vec2(120.0,95.0);
// 瓷壶才有二次回流的深茶面，留到最后一小截壶盖没入。
uniform bool reservoir = false;

void fragment() {
	vec2 p = (UV * 2.0 - 1.0)*1.19; // 保留涟漪余量。
	float t = max(age,0.0); // 触地后的秒数。
	float radius = length(p); // 按落点格距归一化。
	float edge = 1.0-exp(-t*7.7); // 外环扩散至技能边界。
	if (radius > edge+0.13 || age < 0.0) {
		discard;
	}
	float theta = atan(p.y,p.x + 0.0001); // 绕杯心的角度。
	float life = 1.0 - smoothstep(0.16,1.1,t); // 贴地余晖缓慢散去。
	float spokes = cos(theta * 9.0 + phase + t*2.0); // 圆周上九组贝壳花纹。
	float detail = sin(18.0*theta-t*7.1 + radius*23.0); // 内部水丝。
	float distance_to_front = radius-edge+0.018*spokes*life+0.012*detail; // 不规则前沿。
	float width = 1.55/max(1.0,min(extent.x,extent.y)); // 边缘像素粗细。
	float rim = exp(-abs(distance_to_front)/width); // 黄金光环。
	float froth = exp(-abs(distance_to_front+0.087+0.044*spokes)*38.0); // 余环。
	float g = radius / max(edge,0.01); // 随液面张开的归一化拉花坐标。
	float shell = cos(theta*6.0 + phase + 0.91*sin(g*9.0-5.0*t)); // 乳白流线的花瓣。
	float vein = abs(g-(0.465+0.20*shell+0.073*detail)); // 拉花脉络的径向距离。
	float foam = exp(-vein*19.0)*smoothstep(0.09,0.41,edge); // 白色奶纹。
	float flare = (1.0-smoothstep(0.012,0.24,t))*exp(-radius*radius*3.3); // 爆心短促亮起。
	float glaze = max(0.0,1.0-smoothstep(-0.24,0.05,distance_to_front)); // 折射感来自内圈茶色。
	vec3 liquid = mix(vec3(0.42,0.085,0.012),vec3(1.0,0.52,0.074),0.55+0.37*detail); // 琥珀茶面。
	vec3 color = mix(liquid,vec3(1.0,0.95,0.73),clamp(rim+foam+froth,0.0,1.0)); // 珐琅亮边。
	color += vec3(0.84,0.92,1.0)*(flare+rim*0.41);
	float opacity = min(1.0,glaze*0.66 + froth*0.53 + rim + foam*0.39 + flare)*life; // 茶花到达格边缘后消散。
	if (reservoir) {
		vec2 q = p * vec2(1.34,4.72); // 地面透视下的椭圆形茶池。
		float turn = atan(q.y,q.x+0.0001); // 随壶身回摆旋转。
		float r = length(q) + 0.032*sin(7.0*turn-5.3*t) + 0.017*detail; // 液面外轮廓。
		float reach = edge * (1.0-0.38*smoothstep(0.87,1.44,t)); // 触地时随第一波冲击铺开。
		float ring = reach-r; // 池边向心距离。
		float pour = 0.5+0.5*sin(18.0*r+2.0*turn-10.0*t+sin(5.0*turn+t*7.0)); // 回旋茶纹。
		float milk = 0.84*exp(-abs(ring)*39.0)+0.54*pow(pour,5.0); // 镶边上的薄奶沫。
		vec3 deep = mix(vec3(0.33,0.073,0.013),vec3(1.0,0.48,0.049),0.73*pour+0.18*r); // 中心保留深茶色。
		deep = mix(deep,vec3(1.0,0.88,0.60),min(milk,1.0));
		float pool = smoothstep(-0.057,0.017,ring)*smoothstep(0.03,0.24,t)*(1.0-smoothstep(1.08,1.44,t)); // 退潮。
		color = mix(color,deep,pool);
		opacity = max(opacity,0.91*pool);
	}
	COLOR = vec4(color,opacity);
}
