// 每帧合成短重力波和毛细波的两个偏导。整数波矢保证四边无缝，色通道不存动画帧。
shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform float seconds; // 随场景暂停的环境秒钟。

// 一次计算四个波分量。根号下分别为重力和表面张力项，末项是水流的多普勒频移。
vec4 train(vec2 st, vec4 kx, vec4 kz, vec4 phase, float amp) {
	vec4 k = sqrt(kx*kx+kz*kz); // 归一空间频率。
	vec4 omega = sqrt(k*(.296+.000068*k*k)) + .053*kx; // 角频率和沿流方向的平移，弧度每秒。
	vec4 p = kx*st.x+kz*st.y+phase-omega*seconds; // 矢量相位。
	vec4 c = cos(p)*amp/k; // 高波数采用更小的高度。
	vec4 v = sin(p)*omega*amp/k; // 同一次合成取偏导随时间的变化，不保留上一帧。
	return vec4(dot(c,kx),dot(c,kz),dot(v,kx),dot(v,kz));
}

void fragment() {
	vec2 x = UV*TAU; // 一周的相角。
	vec4 g = train(x,vec4(6.,-9.,7.,2.),vec4(11.,13.,-10.,-9.),vec4(1.,2.8,4.1,2.1),.085); // 主浪列。
	g += train(x,vec4(15.,-11.,3.,9.),vec4(6.,-16.,16.,21.),vec4(.7,1.2,2.,3.1),.061);
	g += train(x,vec4(-7.,15.,21.,-19.),vec4(23.,-24.,16.,8.),vec4(3.9,.9,4.3,2.4),.046);
	g += train(x,vec4(3.,-14.,7.,23.),vec4(-28.,-32.,31.,27.),vec4(1.,.1,5.9,4.6),.026);
	g += train(x,vec4(-11.,16.,43.,-32.),vec4(45.,-39.,19.,-31.),vec4(2.,4.,1.,3.),.012);
	float speed = length(g.zw); // 当前毛细波面的转动速率，无法分辨的快波用于展宽镜面峰。
	COLOR=vec4(.5+g.xy,min(1.,speed*.45),1.);
}
