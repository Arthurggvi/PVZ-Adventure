// 寻路信号弹与投下的航弹使用同一份轴向光照。曳火只在尾药燃烧时可见。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform bool heavy;
uniform vec4 flare;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 normal;
varying vec3 local;
varying vec3 world;
varying flat vec4 data;
varying flat float heat;
float hash(float u){
	u=fract(u*.3217);
	u*=u+17.4;
	return fract(u*(u+37.73));
}
void vertex(){
	data=INSTANCE_CUSTOM;
	local=VERTEX;
	vec3 n=NORMAL;
	heat=.0;
	if(!heavy){
		float id=round(UV.x);
		float t=data.x;
		float seed=data.y;
		float drift=hash(seed+41.3);
		float r=sin(t*26.+drift*54.)*exp(-max(.0,t)*13.6);
		float a=1.17+drift*.74+r*.69;
		float v=cos(a);
		float w=sin(a);
		mat3 spin=mat3(vec3(v,w,.0),vec3(-w,v,.0),vec3(.0,.0,1.));
		vec3 bounce=vec3(sin(t*26.)*.117,.12+abs(cos(t*23.))*1.21,.19*sin(t*11.))*exp(-max(.0,t)*13.);
		vec3 nozzle=spin*vec3(.0,.33,.0)+bounce;
		if(id<1.5){
			VERTEX=spin*VERTEX+bounce;
			n=spin*n;
			heat=id;
		}else{
			float j=seed*13.31+id*2.06;
			float pace=.86+2.67*hash(j+1.);
			float life=fract(t*pace+hash(j*2.1));
			float arc=hash(j+7.73)*TAU;
			float power=hash(j+6.69);
			float radius=(.16+1.41*power)*life;
			float up=.27+hash(j+31.)*1.31;
			vec3 p=vec3(radius*cos(arc)+.63*life*life,(up-1.65*life)*life*3.52,radius*sin(arc));
			vec3 y=normalize(vec3(cos(arc)+1.26*life,(up-3.3*life)*2.4,sin(arc)));
			vec3 x=normalize(cross(y,vec3(.0,.0,1.)));
			VERTEX=nozzle+p+mat3(x,y,cross(x,y))*VERTEX*(.83+.68*power)*step(-.104,p.y);
			heat=(1.-life)*.987;
			if(p.y<-.104)VERTEX=vec3(.0);
		}
	}
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	normal=normalize(MODEL_NORMAL_MATRIX*n);
}
void fragment(){
	vec3 n=normalize(normal);
	vec3 view=normalize(CAMERA_POSITION_WORLD-world);
	float rim=pow(1.-abs(dot(view,n)),2.74);
	vec3 light=normalize(vec3(-.32,.39,-.74));
	float key=abs(dot(light,n));
	float scab=texture(grain,local.xy*2.28+local.z*.431).r;
	float streak=pow(max(.0,dot(n,normalize(light+view))),14.);
	vec3 steel=COLOR.rgb*(.25+.73*scab)*(vec3(.423,.521,.64)*(.32+.6*key)+flare.w*.49);
	steel+=vec3(.63,.812,.854)*(.4+flare.w)*(.52*rim+streak)*scab;
	vec3 tint=mix(vec3(1.,.033,.007),vec3(1.,.421,.034),data.z);
	steel+=tint*min(.82,1.32*max(.0,-n.y))*(.13+data.w*.44);
	if(heavy){
		float side=pow(1.-abs(dot(n,view)),2.11);
		float rear=smoothstep(.031,.568,local.y);
		steel*=vec3(.54,.62,.79);
		steel+=vec3(1.,.377,.064)*rear*(.71*side+.23*scab)*data.w;
		steel+=vec3(.57,.76,.913)*side*(.173+.41*flare.w);
		if(local.y<-.354&&local.y>-.387)steel+=tint*.24;
		ALBEDO=steel;
	}else{
		vec3 core=mix(tint,vec3(1.72,1.52,.88),smoothstep(.38,.97,heat));
		ALBEDO=steel+core*smoothstep(.0,.32,heat)*(.73+.44*data.w);
	}
}
