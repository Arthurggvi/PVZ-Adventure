// 只覆盖战斗台板。雾来自右侧门框，亮度被压在预警层之下；奖杯光柱与召唤阵都以真落点为底。
shader_type canvas_item;
render_mode unshaded;
uniform float clock; // 演出时钟，单位秒。
uniform vec2 guest; // 只在雾里有眼睛，瞳仁朝实际指针偏移。
uniform vec2 foot; // 实际预警中心的舞台像素坐标。
uniform float amount; // 整个效果的可见比例，退场归零。
uniform int mode; // 1 局部雾，2 颁奖，3 彩排，4 晴天。
uniform vec4 tint : source_color = vec4(1.0,0.67,0.2,1.0); // 当期灯片的颜色。

// 对噪声格点 p 取固定散列，镜头移动时不会重排。
float hash(vec2 p) {
	vec3 h = fract(vec3(p.xyx) * vec3(0.1031,0.11369,0.13787)); // 用打散的三个分量消除直线条纹。
	h += dot(h,h.yzx+19.19);
	return fract((h.x+h.y)*h.z);
}
// 在连续坐标 p 对相邻四个格点做双向插值。
float cloud(vec2 p) {
	vec2 g=floor(p); // 当前噪声格子的左上角。
	vec2 a=fract(p); // 格内比例，缓和跨格速度。
	a=a*a*(3.0-2.0*a);
	float top=mix(hash(g),hash(g+vec2(1.0,0.0)),a.x); // 上边两点横向混合。
	float bot=mix(hash(g+vec2(0.0,1.0)),hash(g+vec2(1.0,1.0)),a.x); // 下边两点横向混合。
	return mix(top,bot,a.y);
}
// [p] 是台下的雾带。窗口里的眼睛看得见嘉宾，影子随云走，不常亮，也不用危险预警的描边。
vec3 watch(vec2 p, vec3 fog, float bank) {
	vec2 q = (p+vec2(clock*39.0,16.0*sin(p.x*0.014+clock)))/vec2(179.0,92.0); // 六七团浓雾同时流过舞台。
	vec2 id = floor(q); // 每团雾至多眨一次眼。
	float h = hash(id); // 瞳仁比例和出现顺序按雾团分布。
	float appear = smoothstep(3.7,4.86,clock)*(1.0-smoothstep(6.92,8.23,clock)); // 念到「前方」才能互相看见。
	float blink = smoothstep(0.37,0.62,h)*appear*smoothstep(-0.64,0.38,sin(clock*3.1+19.0*h)); // 一半雾团里只有雾。
	vec2 offset = vec2(hash(id+5.123),hash(id+17.2))-0.5; // 中心分散开，不沿种植行站队。
	vec2 d = (fract(q)-0.5-offset*vec2(0.486,0.346))*vec2(179.0,92.0); // 雾团自己的中心。
	d *= mat2(vec2(0.959,offset.y*0.78),vec2(-offset.y*0.78,0.959)); // 各从自己的角度偷看。
	d /= 0.59+0.62*hash(id.yx+2.13);
	float slit = abs(d.y)-11.0*blink*(1.0-d.x*d.x/660.0); // 弧形眼裂。
	vec3 pupil = mix(vec3(0.988,0.986,0.893),vec3(0.63,0.394,0.745),1.0-smoothstep(-10.0,-2.0,d.y)); // 眼皮下方有暗紫色投影。
	vec2 focus = d-clamp((guest-p)*0.017,vec2(-11.0,-3.2),vec2(11.0,3.2)); // 跟到眼角为止。
	pupil = mix(mix(vec3(1.0,0.017,0.311),vec3(0.118,0.0,0.18),smoothstep(6.2,9.2,length(focus))),pupil,smoothstep(9.2,10.8,length(focus)));
	pupil = mix(vec3(0.098,0.019,0.17),pupil,smoothstep(5.0,6.172,abs(focus.x)*1.71+abs(focus.y)*0.59));
	pupil += 0.92*(1.0-smoothstep(1.85,2.9,length(focus+vec2(3.36,3.5))));
	vec3 line = mix(pupil,vec3(0.11,0.012,0.142),smoothstep(-1.9,0.0,slit)); // 紫墨描边。
	float dark = max(0.0,1.0-abs(d.x)*0.042); // 闭眼时不能露出横线。
	float opacity = 0.96*(1.0-smoothstep(dark*3.2,dark*3.2+2.0,slit))*min(1.0,blink*4.5)*bank; // 仅在原雾内着色。
	return mix(fog,line,opacity);
}
void fragment(){
	vec2 p=vec2(0.0,268.0)+UV*vec2(1600.0,558.0); // 将灯片映射回同一套舞台像素。
	float gate=smoothstep(335.0,400.0,p.y)*(1.0-smoothstep(763.0,825.0,p.y)); // 舞台上下边沿限制飘雾和暗场范围。
	vec4 ink=vec4(0.0); // 默认全透明，未点名的节目不投光。
	if(mode==1){
		vec2 uv=p/vec2(266.0,121.0)+vec2(clock*0.24,clock*0.05); // 扁长雾带随时间向左流动。
		float n=cloud(uv)*0.47+cloud(uv*2.1+vec2(clock*0.2,1.0))*0.28+cloud(uv*6.0)*0.17+cloud(uv*16.0)*0.08; // 叠加四个尺度，保留空隙。
		float bank=smoothstep(576.0,937.0,p.x+118.0*n)*(1.0-smoothstep(1300.0,1460.0,p.x)); // 右侧入场附近最浓，防守区留清。
		vec3 fog=mix(vec3(0.35,0.38,0.48),vec3(0.95,0.89,0.93),n); // 密处变亮，薄处偏灰蓝。
		ink=vec4(watch(p,fog,bank),bank*gate*smoothstep(0.11,0.74,n)*0.88);
	} else if(mode==2 || mode==3){
		float phase=clamp((p.y-245.0)/(foot.y-245.0),0.0,1.0); // 沿着聚光灯从灯头到落点的进度。
		vec2 offset=p-foot; // 相对受光中心的像素距离。
		float radius=mode==2 ? 136.0 : 103.0; // 奖杯覆盖两格，法阵只需一条通道。
		float axis=mix(835.0,foot.x,phase); // 光锥轴线的横坐标。
		float x=abs(p.x-axis)/(18.0+phase*radius); // 横向偏离量，以此高度的光锥半径为单位。
		float r=length(offset/vec2(radius,mode==2 ? 91.0 : 50.0)); // 落在斜台上的椭圆光斑半径。
		float cone=(1.0-smoothstep(0.7,1.25,x))*smoothstep(268.0,356.0,p.y)*(1.0-smoothstep(foot.y,foot.y+42.0,p.y)); // 光柱在台面附近迅速衰减。
		float hot=1.0-smoothstep(0.69,1.06,r); // 落点中心独立补光。
		float dark=0.23*(1.0-hot)*(1.0-cone)*gate; // 只压暗光束与落点以外的区域。
		float key=(0.11+0.035*sin(clock*3.7+9.0*x))*cone+hot*0.16; // 合并灯柱与光斑，避免套两次透明度。
		ink=vec4(mix(vec3(0.061,0.025,0.089),tint.rgb,key/(dark+key+0.0001)),dark+key);
	} else if(mode==4){
		ink=vec4(tint.rgb,gate*(0.055+max(0.0,cos(p.x*0.009-p.y*0.012+clock))*0.08));
	}
	COLOR=vec4(ink.rgb,ink.a*amount);
}
