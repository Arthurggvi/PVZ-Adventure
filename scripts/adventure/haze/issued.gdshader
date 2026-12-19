// 缝线带动绸面受风。伞边、风绳与士兵腕部共用局部原点。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float clock;
uniform float light;
uniform float fire;
varying vec4 data;
varying vec3 norm;
varying vec3 model;
varying flat float part;

void vertex(){
	data=INSTANCE_CUSTOM;
	part=round(UV.x);
	model=VERTEX;
	if(data.x>1.5 && data.x<3.5){
		float u=data.z;
		float wrinkle=.52*sin(7.35*VERTEX.x+clock*6.4+data.y)+.36*sin(12.21*VERTEX.z+clock*7.9);
		float air=smoothstep(.0,.252,u)*(1.-smoothstep(.0,.74,data.w));
		float fall=smoothstep(.0,.83,data.w);
		float skirt=1.-smoothstep(1.11,1.79,VERTEX.y);
		VERTEX.xz*=mix(.132,1.,air)*(1.+(.138+.189*fall)*skirt*wrinkle);
		VERTEX.y*=1.04-.029*air+.043*wrinkle*skirt;
		VERTEX.x+=VERTEX.y*(.08*sin(clock*2.45+data.y*6.)+fall*.42);
		VERTEX.y-=fall*(VERTEX.y*(.73+.216*wrinkle)+.178*abs(VERTEX.z));
		VERTEX.x+=.171*fall*sin(VERTEX.z*5.);
	}
	norm=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
	vec3 n=normalize(norm);
	n=n.z<0.?-n:n;
	float sep=1.-abs(n.z);
	float key=dot(n,normalize(vec3(-.581,.821,.363)));
	vec2 pos=model.xy+model.z*vec2(.735,-.494);
	float noise=texture(grain,pos*1.48).r;
	float rough=texture(grain,pos*6.93+noise*.083).r;
	vec3 metal=COLOR.rgb;
	float rim=pow(sep,2.08);
	vec3 c=metal*(.362+.46*max(.0,key)+.336*light)*(.638+.61*noise);
	c+=vec3(.39,.571,.731)*rim*(.25+.15*light);
	c+=vec3(.603,.162,.059)*fire*(.083+.31*max(.0,-key));
	if(data.x>1.5 && data.x<3.5){
		float f=sin(UV2.x*PI);
		if(part<.5){
			float ray=smoothstep(.0,1.,1.-UV2.y);
			float wet=texture(grain,pos*vec2(5.32,1.38)+vec2(.037*noise,.0)).r;
			c*=.674+.28*f+.147*wet;
			c+=vec3(.76,.642,.426)*(.141+.139*noise)*(.74+.26*f)*(.53+ray);
			c+=vec3(.19,.288,.39)*pow(f,2.)*max(.0,key)*(.44+.57*light);
			c*=.866+.243*rough;
			if(rough>.731 && noise>.619 && UV2.y>.51)discard;
		}else if(part>1.5){
			c=mix(vec3(.106,.091,.068),vec3(.876,.782,.62),.14+.44*light);
		}
		c*=1.-.48*smoothstep(.29,1.28,data.w);
	}else if(data.x>3.5){
		c=vec3(.109,.11,.112)+vec3(.183,.194,.198)*max(.0,key)*(.36+.41*noise);
	}else{
		c+=vec3(.78,.69,.43)*pow(max(.0,dot(n,normalize(vec3(-.419,.22,.887)))),9.);
		if(model.y>.723)c+=vec3(.973,.211,.042)*(.5+.5*sin(28.*clock+data.y*16.));
	}
	if(data.x>2.5)c=mix(c,vec3(.25,.292,.306),.322);
	ALBEDO=max(c,vec3(.006));
}
