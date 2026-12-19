// 轮毂坐标和链节原始弧长写在模型里。轮胎从未打滑的路程得到角速度。
// UV.x 为零件组，UV.y 是半径或链条相位。UV2 保存轴心。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D plate : source_color, repeat_enable, filter_linear_mipmap;
uniform float wet;
uniform float travel;
uniform float damage;
uniform float hurt;
uniform float chill;
uniform float dim;
uniform float stain;
uniform float lights;
uniform float recoil;
varying vec3 pos;
varying vec3 normal;
varying vec3 inlay;
varying flat float type;

mat2 turn(float angle){
	float c=cos(angle);
	float s=sin(angle);
	return mat2(vec2(c,s),vec2(-s,c));
}
vec3 course(float t){
	float d=fract(t)*7.169;
	float theta=0.;
	if(d<2.331)return vec3(-.54+d,.036,.0);
	if(d<3.5845){
		theta=(d-2.331)/.399;
		return vec3(1.791+.399*sin(theta),.435-.399*cos(theta),theta);
	}
	if(d<5.9155)return vec3(1.791-(d-3.5845),.834,PI);
	theta=PI+(d-5.9155)/.399;
	return vec3(-.54+.399*sin(theta),.435-.399*cos(theta),theta);
}
void vertex(){
	type=round(UV.x);
	inlay=VERTEX;
	if(type==1.){
		mat2 spin=turn(travel/max(.07,UV.y));
		VERTEX.xy=spin*(VERTEX.xy-UV2)+UV2;
		NORMAL.xy=spin*NORMAL.xy;
	}else if(type==2.){
		vec3 start=course(UV.y);
		vec3 live=course(UV.y+travel/7.169);
		mat2 pitch=turn(live.z-start.z);
		VERTEX.xy=pitch*(VERTEX.xy-UV2)+live.xy;
		NORMAL.xy=pitch*NORMAL.xy;
	}else if(type==3.){
		VERTEX.x+=pow(max(0.,VERTEX.y-1.76),2.)*(.08*sin(wet*11.)-.097*recoil);
	}
	pos=VERTEX;
	normal=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
	vec3 n=normalize(normal);
	if(n.z<0.)n=-n;
	vec2 uv=inlay.xy+inlay.z*vec2(.419,-.71);
	float grain_a=texture(grain,uv*.974).r;
	float rust=texture(grain,uv*2.42+grain_a*.036).r;
	float holes=texture(grain,uv*6.32).r;
	float water=texture(grain,uv*vec2(1.83,.28)).r;
	vec3 patina=texture(plate,uv*.581).rgb;
	float light=dot(n,normalize(vec3(-.59,.741,.283)));
	float sky=max(.0,dot(n,normalize(vec3(.512,.893,-.39))));
	float rim=pow(1.-abs(n.z),2.4);
	vec3 metal=COLOR.rgb*(.78+.38*grain_a)*(.723+.674*patina);
	float earth=1.-smoothstep(-.36,.61,pos.y-grain_a*.741-rust*.427);
	float scars=smoothstep(.37,.71,.57*water+.43*holes);
	metal=mix(metal,vec3(.24,.127,.067),.471*scars);
	metal*=.76+.347*smoothstep(.26,.77,grain_a);
	metal=mix(metal,vec3(.154,.113,.089)*(.32+1.34*rust),earth*.813);
	metal*=.828+.27*water;
	metal=mix(metal,vec3(.078,.067,.051),smoothstep(.672,.913,rust)*.46);
	vec3 lit=metal*(.48+.45*max(light,0.)+.19*step(.234,light)+.36*sky);
	lit+=vec3(.47,.66,.811)*(.17*rim+.14*sky)*(.4+.79*grain_a);
	float spec=pow(max(.0,dot(n,normalize(vec3(-.276,.464,.913)))),17.);
	lit+=vec3(.43,.591,.69)*(spec+pow(holes,6.)*.91)*(.47+.69*grain_a);
	lit+=vec3(.824,.24,.061)*pow(max(.0,dot(n,normalize(vec3(.641,.393,.133)))),3.73)*(.32+recoil);
	lit*=1.-damage*smoothstep(.28,.77,.6*rust+.4*grain_a)*.68;
	if(type==1. || type==2.){
		lit*=.64+.24*step(1.,type)+.19*holes;
		lit=mix(lit,vec3(.301,.026,.017)*(.58+holes),stain*smoothstep(.196,.766,grain_a+.54*(holes-.5))*(1.-smoothstep(.183,.681,pos.y+rust*.216-.156)));
	}
	if(type==4.)lit=vec3(1.39,1.31,.94)*lights;
	if(type==5.)lit=vec3(1.21,.054,.013)*lights;
	lit=mix(lit,vec3(.37,.664,.84)+lit*.43,chill*.74);
	lit+=vec3(.461,.329,.213)*hurt;
	ALBEDO=max(.004*vec3(1.),lit*(1.-dim*.481));
}
