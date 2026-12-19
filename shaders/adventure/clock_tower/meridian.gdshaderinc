// 两次报时切割同一片空间。接收面是投影后的世界像素，角色足点也用这组法线。
// 负秒代表空槽。用行程差决定开缝顺序，整场共用一个交点，不在切线两侧重投影角色。
uniform vec4 division=vec4(-1.,-1.,.0,.0); // 两声钟的年龄、两道分界的交点。
uniform vec4 meridians[2]; // 单位法向、截距和是否已敲响。
uniform vec4 chime_light=vec4(.0); // 两片阴影各自的可见度、日面半径与日冕亮度。
uniform vec4 ratios[2]; // 缓侧与急侧的时间倍率，以及对应的两个二进制对数。
uniform vec4 field_box; // 与判定共用的中心和半径，均为战场像素。
uniform vec4 strikers; // 由三维钟口投影的两次实际碰撞位置。

float edge_lens(float offset,float radius){
	float u=offset/max(.023,radius); // 半功率带宽的倍数。
	return 1./(1.+u*u);
}

// 两侧按真正的脚点坐标求交。既不依赖屏幕比例，也不以受压者身体中心代替脚点。
vec2 field_distance(vec2 p){
	return vec2(dot(p,meridians[0].xy)-meridians[0].z,dot(p,meridians[1].xy)-meridians[1].z);
}

float field_border(vec2 p){
	vec2 delta=abs(p-field_box.xy)-field_box.zw; // 正数已经离开结界。
	return max(delta.x,delta.y);
}

vec2 mouth_at(int slot){
	return slot==0?strikers.xy:strikers.zw;
}

// 横跨分界的有符号距离、沿切线的坐标、相对波前到达的秒数、时间快慢。
vec4 incision(vec2 p,int i){
	vec3 line=meridians[i].xyz; // 与判定共享的法向式。
	vec2 tangent=vec2(-line.y,line.x); // 从交点沿两端量度钟牙的相位。
	float x=dot(p,line.xy)-line.z; // 大于等于零的一侧负载更重。
	float y=dot(p-division.zw,tangent); // 从两线交点起算的钟牙位置。
	float t=division[i]-length(division.zw+tangent*y-mouth_at(i))/4770.; // 钟面先激发较近的一段。
	float rate=mix(ratios[i].x,ratios[i].y,step(.0,x)); // 半平面时速，过界直接改变。
	return vec4(x,y,t,rate);
}

// 启动的前缘短暂显出内部的金属斜面。切缝自己闭合，压下的齿纹保留十二拍。
float cleft(float t){
	return smoothstep(-.023,.061,t)*(1.-smoothstep(.114,.683,t));
}

// 以一秒六十齿计时。每五齿突出一轴。
float tooth(float u,float d){
	float small=abs(fract(u)-.5); // 连续的短牙。
	float boss=abs(fract((u+2.)*.2)-.5); // 同组的长牙。
	return (1.-smoothstep(.043,.132,small))*smoothstep(.0,1.2,d)*(1.-smoothstep(2.7,4.1,d))+
			(1.-smoothstep(.013,.041,boss))*(1.-smoothstep(5.4,7.2,d));
}
