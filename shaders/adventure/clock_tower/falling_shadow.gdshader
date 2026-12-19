// 坠落的钟壳在最近的可见表面投影，铜质分度随下落收紧，断纹直接压在托盘局部坐标中。
shader_type spatial;
render_mode unshaded,blend_mix,depth_draw_never,cull_disabled,fog_disabled,shadows_disabled;
uniform vec4 collision; // 影子强度、相对高度、接触后秒数、从空中接近的进度。
uniform float cut_seed; // 本次断裂的固定编号，跟随托盘也不改变分叉图样。
uniform vec2 anchor; // 交点在托盘局部的水平坐标。
float arc(float d,float w){
	return exp2(-d*d/w);
}
float smith(vec2 p){
	vec3 h=fract(p.xyx*vec3(.1031,.11369,.13787)); // 金属断纹的稳定种子。
	h+=dot(h,h.yzx+19.19);
	return fract((h.x+h.y)*h.z);
}
float fissure(vec2 p,float d,float seed){
	float ring=atan(p.y,p.x+.00001)*1.27323954+seed*3.; // 八个窄扇区。
	float id=floor(ring); // 断口在每个扇区内分岔。
	float k=smith(vec2(id,seed)); // 不同角向下的传播速度略有变化。
	float ledge=abs(fract(d*7.68+k)-.5); // 铁胎在沿晶面折线开裂。
	float branch=fract(ring)-.26-.381*k+.29*ledge+.074*sin(d*22.13+17.*k); // 最深的一道裂口。
	float claw=branch+(.616-.287*k)*max(.0,d-.214-.214*k); // 较浅的支线。
	float field=abs(branch)*max(.157,d); // 让裂口在近端同样保持窄边。
	float score=arc(field,.00066)+.693*arc(claw*d,.000173)*smoothstep(.217,.505,d); // 两道割裂线。
	return score*(1.-smoothstep(.463+.267*k,.91+.097*k,d));
}
void fragment(){
	vec2 q=UV*2.-1.; // 接触位置在平面中的局部距离。
	float d=length(q); // 影子的长短轴已由平面网格标定。
	vec2 p=anchor+vec2(q.x*.95,q.y*1.104); // 盘边随真实托盘切断，斜射时不越界。
	float inside=max(abs(p.x)/.963,abs(p.y)/.965); // 邻盘之间的缝隙。
	if(inside>1. || d>1.)discard;
	float age=collision.z; // 接触前为负数，接触瞬间归零。
	float near=1.-collision.y; // 从高空时的散焦收成锐利的接触影。
	float advance=collision.w; // 与残骸实际的下落倒数同步。
	float width=.804-.129*advance-.217*near; // 铜环向预期撞点收束。
	float phase=atan(q.x,-q.y+.00001)/TAU+.5; // 开口朝向铜环的下方。
	float minute=fract(phase*12.); // 十二分度的接缝。
	float hot=smoothstep(.511,.983,advance); // 距落板最后半秒提醒。
	vec3 dark=vec3(.023,.013,.039); // 近处阴影。
	vec3 gold=vec3(1.,.731,.334); // 最亮的刻度。
	vec3 red=vec3(1.,.279,.079); // 石块即将落地的颜色。
	vec3 c=dark; // 从阴影过渡到撞击点的裂纹。
	float a=.0; // 遮影按高度加深，触地后随热量消退。
	if(age<.0){
		float shade=1.-smoothstep(width*.269,width+.136+.128*collision.y,d); // 高处散影。
		float crown=arc(d-width,.000934)*(.412+.472*step(phase,advance))*(.357+.642*smoothstep(.021,.192,abs(minute-.5))); // 经过的表圈被点亮。
		float teeth=arc(minute-.5,.00517)*arc(d-width+.087,.00294); // 接缝内侧的十二枚刻度。
		float haze=arc(d-width,.0226); // 反射到铜面上的红热。
		float spark=crown+teeth*.834+.376*haze; // 提示只落在被撞到的托盘。
		c=mix(dark,mix(gold,red,hot),smoothstep(.0,.729,spark));
		c+=gold*crown*.407;
		a=shade*(.414+.356*near)+spark*(.859+.188*hot);
	}else{
		float seed=smith(anchor+vec2(cut_seed,.753)); // 盘面上散开的铁纹。
		float fire=exp(-9.829*age); // 余火迅速退色，裂纹多留半拍。
		float scratch=fissure(q,d,seed)*smoothstep(.0,.093,age-.053*d); // 沿断口传播的熔边。
		float front=arc(d-.17-5.17*age,.0171)*fire; // 接触蓬起的压力前沿。
		float pit=(1.-smoothstep(.115,.742,d))*(.834+.166*smith(floor(p*31.))); // 留在镜面的冷却印。
		float heat=fire*(1.332*pit+.581*front)+scratch*exp(-3.862*age); // 板面返照。
		c=mix(dark,red,smoothstep(.0,.437,heat))+gold*clamp(heat-.3,.0,1.);
		a=pit*.737+scratch*.941+front*.649;
	}
	ALBEDO=c;
	ALPHA=min(.941,a)*collision.x*(1.-smoothstep(.864,1.,d))*(1.-smoothstep(.936,1.,inside));
}
