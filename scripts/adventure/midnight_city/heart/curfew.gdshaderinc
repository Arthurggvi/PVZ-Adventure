// 由表演时钟、红色警戒、谱面能量和指挥余光控制，零时钟为非首领路线。
uniform vec4 press_current=vec4(0.);
// 演出灯的颜色与城市已走过的米数。
uniform vec4 press_city=vec4(0.);

vec3 district_response(vec3 incident,vec3 point){
	if(press_current.x<=.0 || point.z>=-63.) return incident;
	float depth=-point.z-63.;
	// 夜间横穿的光带固定在楼体，不会在镜头边缘或切换倒影机位时重置。
	float local=point.x-press_city.w;
	float t=press_current.x;
	float impact=clamp(press_current.z,0.,1.);
	float high=max(incident.r,max(incident.g,incident.b));
	float hot=smoothstep(.056,.39,high);
	float l=dot(incident,vec3(.25,.62,.13));
	float block=sin(local*.05236+point.z*.088+point.y*.02618);
	float signal=cos(local*.069813+point.z*.16755+.01745*point.y+1.4*t);
	float flame=.37+.63*smoothstep(-.97,.76,block);
	float step_up=smoothstep(.08+block*.071,.93+.069*signal,press_current.y);
	float ripple=exp(-abs(point.y-11.-24.*signal)*.09);
	float glare=exp(-abs(local+point.y*.55-52.*t-180.*round((local+point.y*.55-52.*t)/180.))*.093);
	float inhale=hot*press_current.w*(.33+.29*signal+.48*ripple);
	// 第一段保留宝石色和香槟金，从湿冷建筑表面扣出没有亮灯的楼层。
	vec3 neutral=mix(vec3(l),incident,.86);
	vec3 before=neutral*mix(vec3(.49,.62,.76),vec3(1.08,.97,.84),hot);
	before*=.83+impact*.276*hot;
	before+=press_city.rgb*inhale*high*.42;
	before+=vec3(.62,.83,1.)*(.051+.14*impact)*glare*(hot+.21);
	// 第二段只有发光的窗、车轨与幕墙信号亮起红线，楼板和水汽仍是冷暗蓝。
	vec3 iron=mix(vec3(l),incident,.46)*vec3(.29,.46,.68);
	vec3 alarm=vec3(1.59,.009,.022)*(.84*high+.18*l)*(.63+impact*.73);
	alarm+=vec3(1.,.23,.096)*smoothstep(.92,4.1,high)*(.18+.22*flame);
	float live=hot*(.77+.23*flame);
	vec3 after=iron*(.51+.25*ripple)*(1.-.86*live)+alarm*live;
	after+=vec3(.08,.36,.81)*high*glare*(.18+.48*hot);
	after+=vec3(.14,.002,.009)*ripple*(hot+.054);
	vec3 tone=mix(before,after,step_up);
	return mix(incident,tone,smoothstep(.0,18.,depth));
}
