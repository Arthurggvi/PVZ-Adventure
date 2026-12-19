// 坠落的铜火、贴着盘面迸开的砂和石粉。模型的局部 Y 随真实接触法线倾斜。
// 透视投影之前只在垂直视线的截面上展开尘粒；每股尘的速度、遮挡和旋转都在三维空间求取。
shader_type spatial;
render_mode unshaded,blend_mix,cull_disabled,depth_draw_never,fog_disabled,shadows_disabled;
uniform float clock; // 本次起飞经过的秒数。
uniform bool stopped; // 收回落块之后仅剩石粉。
varying vec4 streak; // 局部年龄、相位、能量、材料。
varying vec2 point; // 粒子截面上的位置。

float grit(vec2 p){
	vec3 h=fract(p.xyx*vec3(.1031,.11369,.13787)); // 分配独立速度和旋转相位。
	h+=dot(h,h.yzx+19.19);
	return fract((h.x+h.y)*h.z);
}
float grain(vec2 p){
	vec2 id=floor(p); // 相邻四团烟。
	vec2 d=smoothstep(vec2(.0),vec2(1.),fract(p)); // 随风切变的烟缘。
	return mix(mix(grit(id),grit(id+vec2(1.,.0)),d.x),mix(grit(id+vec2(.0,1.)),grit(id+1.),d.x),d.y);
}
vec2 orient(vec2 p,vec2 axis){
	return mat2(vec2(axis.y,-axis.x),axis)*p;
}
void vertex(){
	float t=clock-INSTANCE_CUSTOM.x; // 相对接触时刻。
	float index=INSTANCE_CUSTOM.y; // 局部发射序号。
	float seed=grit(vec2(INSTANCE_CUSTOM.z,index)); // 确定性材料差异。
	float load=INSTANCE_CUSTOM.w; // 剩余亮度。
	float tint=.0; // 依次是拖尾、尘、击中后第一束明光和火星。
	vec2 uv=VERTEX.xy*2.; // 中心向四周展开。
	vec3 p=MODELVIEW_MATRIX[3].xyz; // 发射处对应的观察坐标。
	vec2 quad=vec2(.0); // 本帧投影截面。
	if(INSTANCE_CUSTOM.x<.0){
		if(stopped)load=.0;
		vec3 up=MODELVIEW_MATRIX[1].xyz; // 速度的反方向。
		vec2 dir=normalize(up.xy+vec2(.0001,.0)); // 在镜头上方渐冷的曳光。
		float side=index-1.; // 侧面夹带两缕细火花。
		float tail=(4.536+1.742*seed)*(.532+.468*load); // 高速通过空气的长度。
		float width=index<.5 || index>1.5?.166:1.011; // 主流比两侧的铜火宽。
		p+=up*(.411+tail*(.5+.5*uv.y))+MODELVIEW_MATRIX[0].xyz*(side*(.542+.197*seed));
		quad=orient(vec2(uv.x*width,.0),dir);
		t=clock;
	}else if(t>=.0 && t<.871){
		vec3 n=MODELVIEW_MATRIX[1].xyz; // 命中时最上层托盘的法线。
		float yaw=2.39996323*index+4.217*INSTANCE_CUSTOM.x+.537*seed; // 非重复的砂砾抛射方向。
		vec3 tangent=MODELVIEW_MATRIX[0].xyz*cos(yaw)+MODELVIEW_MATRIX[2].xyz*sin(yaw); // 在承受冲击的平面上展开。
		vec3 gravity=mat3(VIEW_MATRIX)*vec3(.0,-35.43,.0); // 重力不随托盘的转动跑偏。
		float gust=grit(vec2(33.176+seed,index)); // 流速变化。
		if(index<6.5){
			tint=1.;
			float air=1.-exp(-6.072*t); // 冲击前缘扩散的阻尼。
			float width=(.34+.913*air)*(.67+.556*seed); // 每股石粉的等效半径。
			p+=tangent*(.129+air*(.684+1.034*gust))+n*(.174+t*(.814+2.134*seed));
			quad=orient(uv*width,vec2(sin(yaw),cos(yaw)));
			load*=smoothstep(.0,.057,t)*(1.-smoothstep(.118,.639+.221*seed,t));
		}else if(index<8.5){
			tint=2.;
			p+=n*(index<7.5?.31:1.18);
			quad=uv*(index<7.5?2.937:1.77);
			load*=exp(-14.613*t);
		}else{
			tint=3.;
			float speed=5.82+18.24*gust; // 低贴板面的铜火先到达板边。
			vec3 kick=tangent*speed+n*(3.483+11.21*seed); // 石块蹭到倾斜表面，将碎屑推向高低两侧。
			float delay=exp(-3.17*t); // 近似运动阻尼。
			vec3 velocity=kick*delay+gravity*t; // 快门开放期间的瞬时速度。
			p+=kick*(1.-delay)/3.17+n*.094+.5*gravity*t*t;
			vec2 dir=normalize(velocity.xy+vec2(.0001,.0)); // 曝光沿运动方向延展。
			float span=.048+.0163*length(velocity.xy); // 远处自动缩短。
			quad=orient(vec2(.071+.044*seed,span)*uv,dir);
			load*=1.-smoothstep(.063,.187+.386*seed,t);
		}
	}else{
		load=.0;
	}
	streak=vec4(t,seed,load,tint);
	point=uv;
	p.xy+=quad;
	POSITION=load>.003?PROJECTION_MATRIX*vec4(p,1.):vec4(2.,2.,2.,1.);
}
void fragment(){
	float t=streak.x; // 三种脱落时钟和一个持续的曳光时钟。
	float seed=streak.y; // 浮灰纹路的偏移。
	float d=length(point); // 粒子截面半径。
	vec3 fire=vec3(1.,.563,.142); // 暗金。
	vec3 light=vec3(1.,.956,.748); // 白热铁屑。
	vec3 c=fire; // 由白热火星向尘灰过渡的颜色。
	float a=.0; // 气流、粉尘和飞屑各自的截面覆盖率。
	if(streak.w<.5){
		float wake=point.y*.5+.5; // 向着来时的方向降温。
		float x=abs(point.x+.161*sin(seed*42.+4.*wake-7.281*t)*wake); // 空气切过不规则断口。
		float density=grain(vec2(point.x*7.41+seed,3.472*wake+6.971*t)); // 细小涡纹。
		float filament=pow(max(.0,1.-x),1.873); // 窄束光。
		a=(1.-smoothstep(.0,.977,wake))*(.492+.783*density)*filament;
		c=mix(vec3(.976,.307,.015),light,filament*(1.-wake)*.644);
	}else if(streak.w<1.5){
		vec2 q=point+seed*11.726; // 烟团中扰动的尺度比火星大。
		float v=grain(q*2.49+vec2(t,-t)*1.381); // 主涡。
		float h=grain(q*6.867-2.441*t+v); // 较细的回卷边沿。
		float ash=.57*v+.311*h+.119*grain(18.484*q+h); // 干灰的形体密度。
		float rim=d+.553*(ash-.51); // 风撕开的边缘。
		float halo=exp(-41.*(rim-.697)*(rim-.697)); // 逆光穿过较薄的边缘。
		c=mix(vec3(.221,.173,.179),vec3(.924,.792,.593),clamp(.378+.716*(h-.5)+.324*halo+.194*point.y,.0,1.));
		c+=vec3(.613,.277,.054)*exp(-7.1*t);
		a=(1.-smoothstep(.137,.984,rim))*(.226+.431*ash+.212*halo);
	}else if(streak.w<2.5){
		a=exp(-4.68*d*d)*1.342; // 接触瞬间的高温尘核。
		c=mix(vec3(1.,.362,.049),light,exp(-5.282*d*d));
	}else{
		float u=abs(point.y); // 飞屑截面的亮核与余辉。
		a=(1.-smoothstep(.053,.96,u))*(1.32*exp(-8.31*point.x*point.x)+.23*exp(-2.97*d*d));
		c=mix(fire,light,clamp(.89-.52*u-t+.341*seed,.0,1.));
	}
	ALBEDO=c;
	ALPHA=min(.978,a*streak.z);
}
