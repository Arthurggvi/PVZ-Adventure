// 由烟芯向风向积分。信号烟、弹坑水汽和地火共享噪声场与光源。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;
uniform sampler3D vapour : repeat_enable, filter_linear;
uniform float clock;
uniform vec4 flare;
uniform bool thin;
varying flat vec4 data;
varying vec2 coord;

void vertex(){
	data=INSTANCE_CUSTOM;
	vec3 p=MODEL_MATRIX[3].xyz;
	vec3 front=normalize(CAMERA_POSITION_WORLD-p);
	vec3 right=normalize(cross(vec3(.0,1.,.0),front));
	vec3 up=cross(front,right);
	coord=vec2(VERTEX.x,VERTEX.y+.417);
	vec3 shift=coord.x*right*length(MODEL_MATRIX[0].xyz)+coord.y*up*length(MODEL_MATRIX[1].xyz);
	POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(p+shift,1.);
}
void fragment(){
	float seed=data.y;
	float kind=data.z;
	bool steam=kind>1.5 && kind<2.5;
	bool hot=kind>2.5;
	float t=clock*(hot?1.06:.62)+seed*7.791;
	float h=coord.y;
	float w=coord.x-h*((hot?-.24:.195)+.113*sin(seed*281.));
	vec3 f=vec3(w*.92+seed,h*.66-t*.226,seed*4.+t*.126);
	float swish=texture(vapour,f*.84).r;
	w+=(swish-.5)*(.321*h+.048);
	float finger=texture(vapour,f*2.61+swish*.176).r;
	float base=texture(vapour,f*5.32+finger*.317).r;
	float grain=dot(vec3(swish,finger,base)-.5,vec3(.67,.51,.31));
	float strength=clamp(data.w,.0,1.);
	float low=smoothstep(-.047,.031,h+.069*grain-(hot?.223:.51)*w*w);
	float mask=1.-smoothstep(.296,.497,abs(coord.x));
	mask*=low*(1.-smoothstep(.57,.914,h));
	if(mask<.01)discard;
	float r=hot?.32-h*.26:(steam?.256-h*.171:.023+h*.27);
	float lift=max(.0,h+.076*grain);
	float width=r*(.97+.44*grain);
	float depth=.0;
	float core=.0;
	float temperature=.0;
	int samples=thin?3:6;
	for(int i=0;i<6;i++){
		if(i>=samples)break;
		float z=(float(i)+.5)/float(samples)*2.-1.;
		vec3 q=f+vec3(.096*finger,.074*base+.037*z,.22*z);
		float a=texture(vapour,q*1.63).r;
		float b=texture(vapour,q*4.64+a*.262).r;
		float curl=grain+.67*(a-.5)+.37*(b-.5);
		float d=abs(w+.37*r*curl)/max(.01,width);
		float body=max(.0,1.-d*d-.69*z*z+.94*curl);
		float density=body*(1.-smoothstep(.13,.891,lift));
		float ribbon=exp(-abs(sin((w+.066*curl)*23.+.75*seed))*1.13);
		float flame=body*(.61+.431*ribbon+.81*curl)-lift*(1.96-.31*z);
		float share=(1.-depth)*(1.-exp(-density*(hot?5.1:2.92)/float(samples)));
		core+=share*max(.0,flame);
		temperature+=share*(a+.24*b);
		depth+=share;
	}
	if(depth<.006)discard;
	float lum=temperature/max(.003,depth);
	float heat=core/max(.002,depth);
	vec3 color;
	if(hot){
		vec3 soot=mix(vec3(.039,.041,.049),vec3(.14,.158,.167),lum)+flare.w*.071;
		float ignition=heat+.26*max(.0,.97-3.87*lift)+.29*grain+.058*sin(t*14.+seed);
		vec3 fire=mix(vec3(.81,.177,.017),vec3(1.31,.839,.261),smoothstep(.119,.794,ignition));
		fire+=vec3(.31,.293,.371)*smoothstep(.61,.893,ignition);
		color=mix(soot,fire,smoothstep(.027,.31,ignition));
		color+=vec3(.94,.34,.083)*exp(-lift*8.2)*.34;
		depth*=.74+.27*smoothstep(.15,.61,heat);
	}else if(steam){
		color=vec3(.282,.326,.337)*(.65+lum)+vec3(.44,.473,.457)*flare.w;
		color+=vec3(1.,.313,.094)*exp(-lift*6.46)*strength;
	}else{
		vec3 tone=mix(vec3(.972,.009,.007),vec3(1.,.314,.011),kind);
		float thinness=clamp(1.-lum,.0,1.);
		color=mix(tone,vec3(.234,.217,.202),smoothstep(.13,.73,lift)*.68);
		color*=.406+.592*lum+.28*flare.w;
		color+=tone*(.83+.64*thinness)*exp(-lift*4.14);
	}
	ALBEDO=color;
	ALPHA=mask*depth*strength;
}
