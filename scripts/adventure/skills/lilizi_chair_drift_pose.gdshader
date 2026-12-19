shader_type canvas_item;
render_mode unshaded;

uniform vec2 extent = vec2(140.0,190.0);
uniform float lean = 0.0;
uniform float compression = 0.0;
uniform float recoil = 0.0;
uniform float wheel_phase = 0.0;
uniform float steering = 0.0;

// 原图特征区域使用连续权重，保留原画眼睛、手部和衣物轮廓。
float region(vec2 uv, vec2 center, vec2 radii) {
	vec2 q = (uv-center)/radii;
	return 1.0-smoothstep(0.28,1.0,length(q));
}

void vertex() {
	float seat = 1.0-smoothstep(0.65,0.87,UV.y);
	float upper = 1.0-smoothstep(0.16,0.68,UV.y);
	float head = region(UV,vec2(0.50,0.16),vec2(0.32,0.23));
	float hair = region(UV,vec2(0.61,0.35),vec2(0.14,0.19));
	float leg = region(UV,vec2(0.81,0.73),vec2(0.18,0.18));
	float stem = smoothstep(0.67,0.86,UV.y)*(1.0-smoothstep(0.88,0.98,UV.y));
	float wheels = smoothstep(0.87,0.98,UV.y);
	// 柱体为支点，座面、头部及耳机/发梢具有不同惯性响应。
	VERTEX.x += extent.x*(lean*(seat*0.57+upper*0.43)+recoil*upper*0.055);
	VERTEX.x += extent.x*(head*steering*0.035+hair*(sin(wheel_phase*0.29)*abs(steering)*0.022-recoil*0.012));
	VERTEX.y += extent.y*(compression*seat+recoil*head*0.023);
	VERTEX.x += extent.x*leg*(-lean*0.22+recoil*0.027);
	VERTEX.y += extent.y*leg*(lean*0.12-recoil*0.018);
	// 座椅旋转与脚轮侧滑；接地层不继承上半身的弹性压缩。
	VERTEX.x += extent.x*steering*(UV.x-0.37)*(seat*0.13-stem*0.055);
	VERTEX.x += extent.x*wheels*sin(wheel_phase+UV.x*22.0)*0.0025;
	VERTEX.y += extent.y*wheels*sin(wheel_phase+UV.x*14.0)*0.0015;
}
