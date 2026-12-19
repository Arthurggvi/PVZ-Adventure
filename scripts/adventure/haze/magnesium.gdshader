// 镁光实景辉光，所有亮部都参与和树干、飞行中的机群、掀起的碎屑间的深度测试。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;
uniform float clock;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying flat vec4 data;
varying vec2 uv;

void vertex(){
	data=INSTANCE_CUSTOM;
	uv=VERTEX.xy*2.;
	vec3 o=MODEL_MATRIX[3].xyz;
	vec3 forward=normalize(CAMERA_POSITION_WORLD-o);
	vec3 right=normalize(cross(vec3(.0,1.,.0),forward));
	vec3 up=cross(forward,right);
	float span=length(MODEL_MATRIX[0].xyz);
	POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(o+span*(uv.x*right+uv.y*up+forward*.022),1.);
}

void fragment(){
	float seed=data.x;
	float power=data.y;
	float opening=data.z;
	float age=data.w;
	float t=clock+seed*13.48;
	float flicker=.916+.048*sin(t*38.04)+.031*sin(t*65.7);
	vec2 p=uv;
	float r=length(p);
	float theta=atan(p.y,p.x);
	float pulse=smoothstep(.03,.24,age)*(1.-smoothstep(.24,1.26,age));
	float flare=1.+.29*pulse;
	float fringe=texture(grain,vec2(sin(theta)*.25+seed,cos(theta)*.25+r*.2-clock*.024)).r;
	float dust=texture(grain,p*1.27+vec2(-t*.052,t*.031)).r;
	float scatter=exp(-r*5.47)*(.073+.324*dust);
	float hot=exp(-r*25.66/flare)*(1.+.386*fringe);
	float star=pow(max(.0,cos(theta*6.1+.24)),31.)*.17+pow(max(.0,cos(theta*11.7+.38)),44.)*.181;
	float split=pow(abs(cos(theta+.047)),187.)*.58*exp(-r*6.32);
	float sparks=(star+.038)*fringe*exp(-r*6.4);
	vec3 light=vec3(.762,.837,1.)*(scatter+sparks+split*.42);
	light+=vec3(1.,.972,.906)*hot+vec3(1.,.697,.267)*exp(-r*63.)*1.41;
	light*=smoothstep(.0,.29,1.-r)*flicker*(.8+.474*opening+1.87*pulse);
	// 少数镁屑从发光体下坠，一到下风处就散开。
	float id=floor((p.x+.5)*68.);
	float life=fract(age*(1.14+fract(id*.615))+id*.781);
	float fall=life*life*.31;
	float stray=abs(fract((p.x+.5)*68.+life*.79)-.5);
	float spark=exp(-stray*16.-abs(p.y+fall)*213.)*(1.-smoothstep(.0,.083,abs(p.x-.063*life)));
	light+=vec3(1.,.72,.284)*spark*(1.-life);
	float density=max(light.x,max(light.y,light.z));
	ALBEDO=mix(vec3(.93,.96,1.),vec3(1.437,1.361,1.06),clamp(density,.0,1.));
	ALPHA=power*smoothstep(.0,.053,density)*clamp(density,.0,1.);
}
