// 由视线穿越的烟体。体内沿上升流的反向追踪噪声，热焰照亮内侧，横风逐渐卷走冷烟。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;

uniform sampler3D vapour : repeat_enable, filter_linear;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec4 flare;
uniform vec4 flash_a;
uniform vec4 flash_b;
uniform float raid;
uniform float clock;
uniform bool thin;
uniform bool live;
varying flat vec4 data;
varying flat vec3 core;
varying flat float radius;
varying vec2 coord;

void vertex(){
	data=INSTANCE_CUSTOM;
	core=MODEL_MATRIX[3].xyz;
	radius=length(MODEL_MATRIX[0].xyz);
	// 光线沿相机到烟团的方向取样，投影面只界定体积包围范围。
	vec3 f=normalize(CAMERA_POSITION_WORLD-core);
	vec3 x=normalize(cross(vec3(.0,1.,.0),f));
	vec3 y=cross(f,x);
	coord=VERTEX.xy*2.;
	if(data.z>7.5 && data.z<8.5)y*=.463;
	POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(core+(x*coord.x+y*coord.y)*radius,1.);
}

float spark(vec4 a){
	vec3 d=core-a.xyz;
	return a.w/(1.+.093*dot(d,d));
}

void fragment(){
	float age=data.x;
	float seed=data.y;
	float type=data.z;
	float opacity=data.w;
	float far=length(core-CAMERA_POSITION_WORLD);
	float r2=dot(coord,coord);
	if(r2>=1. || far<radius*.81)discard;
	bool coal=type<.5;
	bool fuel=type>.5 && type<1.5;
	bool cloud=type>1.5 && type<2.5;
	bool flak=type>2.5 && type<3.5;
	bool dust=(type>3.5 && type<4.5) || (type>7.5 && type<8.5);
	bool jet=type>4.5 && type<5.5;
	bool blast=(type>5.5 && type<7.5) || type>8.5;
	bool petrol=type>6.5;
	bool dense=blast||cloud;
	float haze=flare.w;
	vec3 hot=vec3(1.,.211,.039);
	float ignite=exp(-age*(fuel?1.72:(flak?11.8:3.32)));
	float lit=clamp((spark(flash_a)+spark(flash_b))*.34,.0,1.);
	// 最初几帧对流破碎，卷到外沿后受阻，冷却落下。
	float rush=1.-exp(-age*12.37);
	float turn=1.-exp(-age*2.41);
	float current=dense?.24*rush+.41*turn+age*.187:age*(flak?.163:.29);
	vec3 origin=vec3(fract(seed),fract(seed*.71),fract(seed*.172));
	float v=sqrt(1.-r2);
	vec2 u=coord;
	// 烟头自下而上翻滚。避免以投影半径推进噪声造成同心弧纹。
	vec3 base=vec3(u,.0);
	base.y-=current*.72;
	base.x+=.18*u.y*current;
	if(dense){
		base.xy+=.059*vec2(sin(.86*seed+u.y*5.1-current*3.67),cos(seed+u.x*4.9-current*3.52))*turn;
		base.x+=.18*turn;
	}
	vec3 field=base*(dense?.59:.463)+origin;
	float curl=texture(vapour,field*.69+vec3(.0,.0,current*.52)).r;
	vec3 shear=vec3((curl-.5)*.21,-.23*(curl-.5),current*.15);
	float smudge=texture(grain,field.xy*2.57+shear.xy).r;
	float jitter=fract(52.982*fract(dot(FRAGCOORD.xy,vec2(.06711056,.00583715))));
	int count=thin?4:((jet||flak||far>36.)?6:10);
	float step_size=2.*v/float(count);
	float light=0.;
	float occlusion=0.;
	float mask=0.;
	float roughness=.0;
	float d=0.;
	for(int j=0;j<10;j++){
		if(j>=count || mask>.98)break;
		float z=v-(float(j)+.34+jitter*.31)*step_size;
		vec3 p=field+vec3(.0,.0,.442*z);
		float a=texture(vapour,p+shear*.57).r;
		float b=texture(vapour,p*2.52+shear+vec3(.174,.2*a,.0)).r;
		float c=texture(vapour,p*5.87+vec3(a*.11,.0,b*.13)).r;
		float sample_noise=dot(vec4(a,b,c,smudge)-.5,vec4(.94,.49,.32,.17));
		float inside=1.-(r2+z*z);
		float turbulence=sample_noise+.45*(curl-.51);
		float density=max(.0,.84*inside-.221+turbulence*.94);
		if(dense){
			// 饱和烟芯保留硬边和撕裂的小孔，最外轮廓在半径内自然断开。
			density=max(.0,.766*inside-.339+turbulence*1.39+.28*(smudge-.5));
		}
		density*=smoothstep(.0,dense?.493:.26,inside);
		float qual=1.-exp(-density*step_size*(dense?9.76:(jet?3.7:6.9)));
		float portion=qual*(1.-mask);
		// 热源在烟团下侧。迎光的小凸部和背光的裸露焦块同时存在。
		float temp=(inside*.91-.63*turbulence-.26*u.y+.07)*1.1;
		if(blast){
			temp=inside*.79-1.16*turbulence-.23*u.y+.263;
			temp+=.47*(c-.5)+.28*(b-.5);
		}
		light+=portion*max(.0,temp);
		occlusion+=portion*smoothstep(.0,.76,density);
		roughness+=portion*(b*.78+c*.22);
		d+=portion*inside;
		mask+=portion;
	}
	if(mask<.008)discard;
	float inv=1./max(.08,mask);
	float density=occlusion*inv;
	float noise=roughness*inv;
	float rim=clamp(1.-density*1.28,.0,1.);
	float shade=rim*(.73+.36*u.y)+.17*noise;
	vec3 soot=mix(vec3(.024,.025,.028),vec3(.209,.224,.232),shade);
	if(dust)soot=mix(soot,vec3(.237,.171,.116),.36);
	soot+=vec3(.338,.372,.377)*haze*(.26+shade*.79);
	soot+=vec3(1.,.177,.01)*(lit*.49+raid*.14)*(.093+.57*rim)*(.79+.46*noise);
	soot+=hot*max(.0,-u.y-.12)*(.27+.47*raid)*rim;
	float heat=light*inv;
	vec3 rgb=soot;
	if(dense){
		float folds=clamp(rim*.69+.24*(noise-.31)+.17*(curl-.4),.0,1.);
		float sunlit=smoothstep(.28,1.04,folds+.18*u.y-.13*u.x);
		vec3 grey=mix(vec3(.013,.018,.026),vec3(.128,.161,.181),folds);
		grey+=vec3(.193,.223,.241)*sunlit*(.38+.62*haze);
		grey+=vec3(.19,.162,.123)*folds*(lit+.44*raid);
		grey+=vec3(.064,.022,.01)*raid;
		rgb=grey;
		// 熄灭从背光面开始。温度映射在一条很窄的过渡带中由烟黑、暗红、橘黄升到炽白。
		float energy=exp(-age*(petrol?1.83:2.91))*(1.+.23*exp(-age*11.1));
		if(type>8.5)energy=exp(-max(.0,age-.096)*1.916);
		if(blast){
			float oxygen=.78+.42*fract(seed*17.71);
			float fire=energy*(.36+1.37*heat+.67*(noise-.43)+.51*(smudge-.493)-.14*u.y)*oxygen;
			float red=smoothstep(.133,.442,fire);
			float gold=smoothstep(.213,.736,fire);
			float white=smoothstep(.594,1.29,fire);
			float pores=clamp(.78+1.21*(noise-.43),.0,1.2);
			vec3 flame=vec3(1.097,.231,.013)*red*pores+vec3(.57,.764,.13)*gold;
			flame+=vec3(.36,.42,.687)*white;
			rgb+=flame+vec3(1.,.37,.038)*energy*max(.0,.43-u.y)*.18;
			rgb+=vec3(.37,.187,.061)*smoothstep(.27,.86,fire)*d;
			ignite=clamp(energy*1.86,.0,1.);
		}else{
			rgb+=vec3(1.,.254,.042)*energy*max(.0,.21-u.y)*(.11+folds*.53);
		}
	}else if(coal || fuel || flak){
		float scale=flak?1.28:(fuel?1.48:1.16);
		float pressure=ignite*scale*1.29;
		float fire=smoothstep(.36,.83,heat*pressure*1.46+.11*rim);
		float ember=pressure*pow(clamp(heat+.39*rim,.0,1.),2.);
		vec3 flame=mix(vec3(1.,.243,.023),vec3(1.61,1.09,.64),smoothstep(.46,1.18,ember));
		rgb+=vec3(1.,.176,.02)*ember*1.33;
		rgb=mix(rgb,flame,fire);
		rgb+=vec3(1.36,.471,.117)*max(.0,pressure-.64)*1.57*d;
	}else if(jet){
		rgb=soot+hot*.23*ignite;
	}else{
		rgb+=hot*(.12+lit)*ignite*rim;
	}
	float fog=1.-exp(-max(.0,far-12.)*(dense?.0054:.0083));
	rgb=mix(rgb,vec3(.202,.242,.262)+hot*.29*raid+vec3(.28,.32,.32)*haze,fog*(1.-.83*ignite));
	ALBEDO=rgb;
	ALPHA=clamp(mask*opacity*(1.-smoothstep(.84,1.,r2)),.0,1.);
}
