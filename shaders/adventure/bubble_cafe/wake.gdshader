// 茶汤流过后在原格面留下两股奶线，随实际经过时间逐渐摊开、退亮。
shader_type canvas_item;
render_mode unshaded;
// 时间、浪前位置、实格左右边缘，横坐标从起点朝运动反方向为正。
uniform float clock_seconds;
uniform float front_offset;
uniform vec2 board_edges;
// 与原生推进曲线相同的初速、加速度及尾迹寿命。
uniform float start_speed;
uniform float acceleration;
uniform float lifetime;
// 分路相位与到达终点后的时间。
uniform float phase;
uniform float stopped_for;

void fragment() {
	float x = max(0.0,-UV.x); // 沿行程的像素距离。
	float age = clock_seconds - 2.0*x/(start_speed+sqrt(start_speed*start_speed + 2.0*acceleration*x)); // 茶脚经过本点以来的秒数。
	if (age <= 0.0 || age > lifetime) {
		discard;
	}
	float spread = smoothstep(0.0,lifetime,age); // 茶汤由窄变宽。
	float edge = min(UV.x-board_edges.x,board_edges.y-UV.x); // 缺格不绘制，棋盘外沿淡出。
	float mask = smoothstep(0.0,18.0,edge)*smoothstep(0.0,26.0+14.0*stopped_for,UV.x-front_offset)*(1.0-spread); // 防止终点出现方形断面。
	float flow = x*0.033 + phase + age*3.3; // 纵向条纹随波动回流。
	float y = (UV.y-0.73-0.047*sin(flow))/(0.17+spread*0.12); // 偏向格底的浅水。
	float rim = abs(y+0.13*sin(flow*2.7+y)); // 曲折的外沿。
	float feather = abs(sin(flow*1.56-3.6*y*y+sin(flow*0.6))); // 拉花羽脉。
	float cream = (1.0-smoothstep(0.04,0.29,feather)) * (1.0-smoothstep(0.52,0.87,rim)); // 交错的叶形。
	cream += exp(-28.0*abs(rim-0.84)) + 0.68*exp(-18.0*abs(y)); // 两道镶边和花心。
	vec3 syrup = mix(vec3(0.40,0.096,0.036),vec3(1.0,0.52,0.041),0.58+0.33*sin(flow*1.5+3.0*y)); // 琥珀反射。
	vec3 color = mix(syrup,vec3(1.0,0.92,0.71),min(cream,1.0)); // 液面上的乳白反光。
	float opacity = mask * (1.0-smoothstep(0.69,1.19,rim)) * (1.0-smoothstep(0.91,1.0,UV.y)); // 底部压淡，避免与下行粘连。
	COLOR = vec4(color, opacity * min(0.91,0.71+cream*0.25));
}
