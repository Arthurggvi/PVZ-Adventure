// 奶盖茶浪。使用真实浪冠高度、卷曲量和停止时间，茶汤与金鱼从不同图集独立采样。
shader_type canvas_item;
render_mode unshaded;
// 茶具图集右下角为玻璃海金鱼。
uniform sampler2D service : source_color, filter_linear_mipmap, repeat_disable;
// 浪的战斗时间、分路相位、成形比例、峰位、高度、卷口与塌落比例。
uniform float travel_time = 0.0;
uniform float phase = 0.0;
uniform float formation = 0.0;
uniform float peak = 0.38;
uniform float crest_height = 0.0;
uniform float curl = 0.0;
uniform float collapse = 0.0;
varying vec4 tint; // 原有入场和收尾透明度。

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec2 p = vec2(1.0-UV.x,UV.y); // 浪已按阵营镜像，茶浪原画朝右。
	float t = travel_time * 5.7 + phase; // 随各行翻卷运动的液面相位。
	float x = p.x; // 由尾部至浪尖。
	float base = 0.884 + 0.015*sin(x*13.0-t); // 贴地的茶脚。
	float h = max(0.06,crest_height*0.87 + 0.135 * formation * (1.0-collapse)); // 保持低潮的体积。
	float y = 1.0 + (p.y-base)/h; // 茶冠内部纵向位置。
	vec2 barrel = vec2(0.769+(0.29-peak)*0.21,0.61); // 卷口中心随波形前后移动。
	vec2 d = (vec2(x,y)-barrel)*vec2(2.32,1.0); // 修正浪面宽高比。
	float twist = (0.23*sin(t)+0.26*curl-0.09)*exp(-dot(d,d)*3.8); // 沿卷口的局部涡流。
	vec2 roll = vec2(d.x*cos(twist)-d.y*sin(twist), d.x*sin(twist)+d.y*cos(twist)); // 卷动后的采样向量。
	vec2 st = barrel + roll/vec2(2.32,1.0); // 回到原画局部坐标。
	st.x += (0.033*sin(t*1.5 + y*8.0) + 0.048*curl) * (1.0-smoothstep(0.50,1.0,x));
	st.y += (0.021*sin(x*17.0-t*1.8)+0.016*sin(x*36.0-t*0.9))*(1.0-smoothstep(0.74,1.0,y));
	vec4 wave = texture(TEXTURE,vec2(clamp(st.x,0.001,0.999),clamp(st.y*0.353,0.001,0.368))); // 只采样上半张。
	float fold = 0.5+0.5*sin(st.x*25.0+st.y*13.0-t*2.3+1.7*sin(x*11.0+t)); // 明亮的液体内反射。
	wave.rgb += vec3(0.17,0.13,0.057)*pow(fold,6.0);
	wave.a *= smoothstep(0.0,0.17,st.x)*(1.0-smoothstep(0.958,1.0,st.x));
	wave.a *= smoothstep(-0.01,0.12,st.y)*(1.0-smoothstep(0.84,1.01,st.y))*(1.0-0.35*collapse);

	// 金鱼逆着奶沫跃出，按抛物线的切线转身。各路错相起跳，低潮时藏在浪背后。
	float jump = fract(travel_time*0.72 + phase*0.217); // 每次跃出只占一个周期的前约三分之二。
	float u = clamp(jump*1.58,0.0,1.0); // 空中行程。
	float rise = 4.0*u*(1.0-u); // 高度由重力曲线决定。
	vec2 center = vec2(0.36+0.49*u,0.72-0.417*rise); // 归一化的鱼身中心。
	vec2 local = (p-center)*vec2(1.82,1.0); // 以浪身高度为单位。
	float a = (u-0.5)*1.96; // 顺着跃出和入水的切线。
	vec2 fish_uv = vec2(local.x*cos(a)+local.y*sin(a), -local.x*sin(a)+local.y*cos(a))/vec2(0.37,0.34)+0.5; // 金鱼图元内坐标。
	vec4 fish = vec4(0.0); // 仅在鱼身内采样。
	if (all(greaterThan(fish_uv,vec2(0.0))) && all(lessThan(fish_uv,vec2(1.0))) && jump < 0.633) {
		fish = texture(service,(vec2(426.0,448.0)+fish_uv*vec2(394.0,359.0))/836.0);
		fish.a *= smoothstep(0.17,0.73,rise)*formation*(1.0-collapse);
	}
	float under = wave.a*(1.0-fish.a); // 用直通透明度混合两层。
	float alpha = fish.a + under; // 避免透过尾鳍出现黑边。
	COLOR = vec4((fish.rgb*fish.a+wave.rgb*under)/max(0.001,alpha),alpha)*tint;
}
