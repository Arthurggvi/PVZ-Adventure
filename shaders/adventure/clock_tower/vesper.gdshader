// 月食与眼中的三道光。亮度为散射能量，中心的破碎波纹和入射点共用位置。
shader_type canvas_item;
render_mode unshaded, blend_add;
#include "res://shaders/adventure/clock_tower/meridian.gdshaderinc"
uniform vec4 film = vec4(0.,0.,1422.,800.);
uniform vec4 pupil; // 瞳心位置与光阑、失速阶段。
uniform vec4 beams[3];
uniform bool direct; // 精简设置中以一次平面光心标出方向。
uniform float illumination=-1.; // 聚光与持光过程中的局部动作秒。
uniform float beat;
uniform vec4 recall; // 擒纵中心、已回拨的秒数、铜齿接触照度。
uniform vec4 flight;
uniform float coda;

float stroke(float d,float width) {
	float a = abs(d)/max(width,.01);
	return 1./(1.+a*a);
}
float spokes(vec2 p, float cycle) {
	float a = atan(p.y,p.x)*9.54929659+cycle;
	float teeth = fract(a)-.5;
	float select = 1.-step(.5,mod(floor(a),5.));
	return stroke(teeth,.052)*(.382+.618*select);
}
vec3 sunshaft(vec2 p, vec2 start, vec4 target, float index) {
	vec2 e=target.xy-start;
	float span=max(1.,length(e));
	vec2 axis=e/span;
	vec2 shift=p-start;
	float z=clamp(dot(shift,axis)/span,.0,1.);
	vec2 depth=p-start-e*z;
	float distance_to_ray=length(depth);
	float ray=dot(shift,vec2(-axis.y,axis.x));
	float width=mix(1.9,target.z,z);
	float feather=ray/max(1.,width);
	float mote=.686+.205*sin(feather*27.+index+beat*.52)+.138*sin(feather*62.-beat*.495);
	float density=exp(-2.*pow(abs(feather),2.1));
	float window=smoothstep(-.06,.023,dot(shift,axis)/span)*(1.-smoothstep(.947,1.05,dot(shift,axis)/span));
	float sliver=stroke(ray+width*(.22+.081*sin(beat)),.86)+stroke(ray-width*.16,.69);
	float energy=(.238*density*max(.0,mote)+.185*sliver+.107*stroke(distance_to_ray,width*.277))*window;
	energy+=.45*stroke(distance_to_ray,1.2)+.13*stroke(distance_to_ray,4.);
	vec2 cut=(p-target.xy)*vec2(1.,1.237);
	float d=length(cut);
	float rim=stroke(d-target.z,.88)+.62*stroke(d-target.z*.837,.493);
	float tick=spokes(cut,.0)*smoothstep(.624,.73,d/target.z)*(1.-smoothstep(.896,.96,d/target.z));
	float spot=.351*stroke(d,16.)+.358*rim+.406*tick; // 光心及判定边缘的刻度。
	float star=stroke(cut.x,1.)*stroke(cut.y,21.)+.7*stroke(cut.y,.7)*stroke(cut.x,29.);
	vec3 gold=mix(vec3(1.,.674,.336),vec3(1.,.395,.155),pupil.w);
	vec3 hue=index<1.5?gold:vec3(.125,.658,1.); // 两道游移光为暖金，追踪光为蓝。
	float heat=direct?1.:.058; // 实体光束已在承台视口内，这里只收镜头泄出的最窄亮芯。
	return target.w*(heat*energy*hue+mix(hue,vec3(1.,.937,.863),.093)*(spot+.531*star));
}
void fragment(){
	vec2 p=film.xy+UV*film.zw;
	vec2 r=p-pupil.xy;
	float d=length(r);
	vec3 tint=mix(vec3(1.,.659,.289),vec3(1.,.317,.119),pupil.w);
	float veil=stroke(d,67.)+.349*stroke(d,163.);
	float flare=stroke(r.y,1.57)*stroke(r.x,137.)+.59*stroke(r.x,.995)*stroke(r.y,74.);
	vec3 result=tint*pupil.z*(.118*veil+.135*flare);
	for(int i=0;i<2;i++){ // 钟口只在实际触壁以后烧亮，向外推开薄雾。
		if(division[i]<.0 || division[i]>.973) continue;
		vec4 blade=incision(p,i); // 时间断面沿实际刻痕贯穿。
		vec2 v=p-mouth_at(i); // 钟舌到雾团的距离。
		float length_m=length(v); // 按承台上的米制投影标定。
		float arc=edge_lens(length_m-division[i]*4770.,21.); // 正面传来的第一片压缩。
		float hot=edge_lens(division[i]-.037,.073); // 释放分界线前钟口加热。
		float flare_mouth=hot*(edge_lens(length_m,34.)+.37*edge_lens(length_m,131.)); // 限制爆发高度。
		float wake=cleft(blade.z); // 低位流过的空气被照亮。
		float distance_to_cut=abs(blade.x); // 时间刻线两侧的逆光宽度。
		float flint=edge_lens(distance_to_cut,1.1)*.694+.101*edge_lens(distance_to_cut,14.)+.066*edge_lens(distance_to_cut,68.); // 暖白的刃芯和雾晕。
		float impact=wake*(.152+1.418*edge_lens(blade.z-.035,.041)); // 最强处在抵达之后。
		result+=vec3(1.,.715,.342)*(arc*.073*hot+flare_mouth*.89+flint*impact);
	}
	if(illumination>=.0 && !direct){
		float flare_age=illumination-.994; // 压下瞬膜之后才露出焦散。
		float ignition=smoothstep(-.034,.024,flare_age)*(1.-smoothstep(.061,.427,flare_age)); // 光栏释放瞬间。
		float collimator=smoothstep(.0,.11,flare_age)*(1.-smoothstep(3.89,4.18,flare_age)); // 维持光路时只剩狭光。
		float theta=atan(r.y,r.x+.0001); // 围绕偏心瞳孔的方向。
		float rays=pow(abs(cos(6.5*theta)),37.)*(.328+.672*pow(cos(3.*theta),2.)); // 十三道极窄衍射。
		float slit=stroke(r.y,.633)*stroke(r.x,159.); // 沿角膜的横向高光。
		float star=stroke(d,4.18)+.282*stroke(d,33.)+.6*slit; // 最中央的窄缝。
		result+=mix(tint,vec3(1.,.935,.764),.427)*(star*(ignition+.357*collimator)+ignition*rays*.572*stroke(d,104.));
	}
	if(beams[0].w>.0){
		for(int i=0;i<3;i++) {
			result+=sunshaft(p,pupil.xy,beams[i],float(i));
		}
	}
	if(flight.w>.0 && direct) {
		vec2 axis=vec2(cos(flight.z),sin(flight.z));
		vec2 q=p-flight.xy;
		float aft=-dot(q,axis);
		float wing=abs(dot(q,vec2(-axis.y,axis.x)));
		float u=wing/169.;
		float quill=abs(fract(u*6.5)-.5);
		float energy=(.123*exp(-u*u)+.152*stroke(quill,.074)*smoothstep(.211,.741,u))*(1.-smoothstep(1.28,1.87,u));
		float window=smoothstep(7.,181.,aft)*(1.-smoothstep(91.,411.,aft));
		result+=tint*energy*flight.w*window;
	}
	if(recall.w>.0){
		// 逆转只在实体擒纵附近擦亮一次。台面与塔身的反光由各自的三维材质接收。
		vec2 q=p-recall.xy; // 相对逆行焦点的像素坐标。
		float a=recall.z*.483; // 反拨一齿的转角乘以已经回拨的齿数。
		vec2 edge=vec2(cos(a),sin(a)); // 当前反光的长轴。
		float tick=pow(max(.0,cos(6.2831853*recall.z)),4.); // 每次咬合只出现一次高光。
		float skew=stroke(dot(edge,q),.89)*stroke(dot(vec2(-edge.y,edge.x),q),53.); // 限制反光长度，避免穿过整排植物。
		float glow=stroke(length(q),34.)+.631*stroke(length(q),81.); // 瞳面亮芯与外侧柔光。
		result+=vec3(.574,.803,1.)*recall.w*((.078+.126*tick)*glow+.228*tick*skew);
	}
	if(coda>.0){
		float a=atan(r.y,r.x);
		float rays=pow(abs(cos(6.5*a)),28.)*exp(-d*.0043);
		result+=coda*(tint*(.84*veil+rays*.663)+vec3(1.,.963,.811)*flare);
	}
	COLOR=vec4(result,1.);
}
