// 壕沟部队的局部铰链。UV.y 依次标出两条大小腿、头盔和持枪的双臂。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform float raid;
uniform vec4 flare;
uniform vec4 flash_a;
uniform vec4 flash_b;
uniform float command;
uniform float passage;
uniform float siren;
uniform float clock;
varying vec3 wp;
varying vec3 wn;
varying float variety;
varying float surface;
mat2 joint(float a){
	return mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
}

void vertex(){
	float seed=INSTANCE_CUSTOM.x;
	float delay=INSTANCE_CUSTOM.y;
	float role=INSTANCE_CUSTOM.z;
	float order=command-delay*1.34;
	float leap=smoothstep(.0,.74,order);
	float up=leap*(1.-smoothstep(3.57,4.39,order));
	float march=max(.0,order-.41);
	float running=up;
	float cycle=clock*(9.92+seed*2.96)+seed*71.6;
	float bone=floor(UV.y+.5);
	float sway=sin(cycle)*running;
	float stride=sin(cycle+.23)*running;
	float stand=(.5+.5*sin(seed*39.1))*1.3;
	// 一侧先听见发动机，举枪的抬枪口，其他人抬头后重新缩进壕里。
	float lead=passage-delay*.71-stand*.263;
	float glance=smoothstep(.56,1.46,lead)*(1.-smoothstep(2.61,3.67,lead));
	float startle=smoothstep(1.86,2.28,lead)*(1.-smoothstep(2.31,3.95,lead));
	float cover=startle*smoothstep(.47,.94,role);
	float alarm=smoothstep(6.89,7.078,lead)*(1.-smoothstep(7.27,8.91,lead));
	alarm+=smoothstep(9.114,9.436,lead)*(1.-smoothstep(9.877,11.56,lead));
	cover+=alarm*(.16+.84*role);
	float flee=siren-seed*.66;
	float terror=smoothstep(.1,.43,flee)*(1.-smoothstep(10.4+role,12.38+role,flee));
	cover+=terror*(.98+.14*sin(15.*flee+role*3.));
	glance+=.85*smoothstep(.01,.24,flee)*(1.-smoothstep(.26,.58,flee));
	float alert=smoothstep(.067,.52,role);
	float breath=.023*sin(clock*(2.08+seed*2.3)+seed*31.);
	if(bone==7. && role>.131)VERTEX=vec3(.0,1.,.0);
	if(bone>=.9 && bone<4.5){
		float sign_leg=bone>2.5?-1.:1.;
		if(bone==2. || bone==4.){
			float knee=.08+running*(.77+sign_leg*.66*cos(cycle));
			VERTEX.xy=vec2(0.,.472)+joint(knee)*(VERTEX.xy-vec2(0.,.472));
			NORMAL.xy=joint(knee)*NORMAL.xy;
		}
		float hip=sign_leg*(stride*.829+(1.-running)*.196)-.316*running;
		VERTEX.xy=vec2(0.,.901)+joint(hip)*(VERTEX.xy-vec2(0.,.901));
		NORMAL.xy=joint(hip)*NORMAL.xy;
	}else{
		if(bone==5.){
			float pan=(1.-running)*(.58*sin(seed*83.+clock*.61)+.24*cos(3.61*seed+clock*.9));
			VERTEX.xz=vec2(-.142,0.)+joint(pan)*(VERTEX.xz-vec2(-.142,0.));
			NORMAL.xz=joint(pan)*NORMAL.xz;
			float turn=breath*2.41-.133*running+.16*role-.46*glance+.25*cover;
			VERTEX.xy=vec2(-.144,1.437)+joint(turn)*(VERTEX.xy-vec2(-.144,1.437));
			NORMAL.xy=joint(turn)*NORMAL.xy;
		}
		if(bone==6.){
			float turn=.117*sway+(.043+.28*stand-.84*step(.71,role)+.206*cover-.46*glance*alert)*(1.-up)-.26*up;
			float pan=-.11+.21*sin(seed*57.2+clock*.841);
			VERTEX.xz=vec2(-.087,.0)+joint(pan)*(VERTEX.xz-vec2(-.087,.0));
			NORMAL.xz=joint(pan)*NORMAL.xz;
			VERTEX.xy=vec2(-.087,1.33)+joint(turn)*(VERTEX.xy-vec2(-.087,1.33));
			NORMAL.xy=joint(turn)*NORMAL.xy;
		}
		float body=.071*abs(sway)+.28*running-.054*stand+.163*cover+.448*terror+breath-.04*glance;
		VERTEX.xy=vec2(0.,.891)+joint(body)*(VERTEX.xy-vec2(0.,.891));
		NORMAL.xy=joint(body)*NORMAL.xy;
	}
	VERTEX.y+=running*(.107*abs(sway)-.044);
	{
		// 趴在掩体后，跃过沙袋，跑到下一道土坡的背面。
		VERTEX.y-=.302*(1.-leap)+(.49*stand+.57*cover-.16*glance-1.31*breath)*(1.-up);
		VERTEX.y+=.23*sin(3.141593*leap);
		// 跑入下一道土坡后，补位的人从后壕分批探头，避免一排剪影同时重现。
		float returned=step(4.18,order);
		VERTEX.y-=smoothstep(2.76,4.16,order)*2.45*(1.-smoothstep(4.19,5.18,order));
		VERTEX.y-=.302*returned;
		VERTEX.x-=march*(2.04+seed*.78)*(1.-returned);
	}
	wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	variety=seed;
	surface=UV.x;
}

void fragment(){
	vec3 n=normalize(wn);
	vec3 view=normalize(CAMERA_POSITION_WORLD-wp);
	if(dot(n,view)<.0)n=-n;
	vec3 cool=vec3(.44,.68,.83);
	vec3 hot=vec3(1.,.212,.065);
	float rim=pow(1.-clamp(dot(n,view),.0,1.),3.);
	float top=max(.0,dot(n,normalize(vec3(.64,.51,-.73))));
	float wet=pow(max(.0,dot(reflect(-view,n),normalize(vec3(.36,.5,-.96)))),18.);
	float metal=surface==1.?1.:.093;
	vec3 a=COLOR.rgb*(.58+.39*variety);
	float lit=max(.0,dot(n,normalize(flare.xyz-wp)))*flare.w;
	float heat=flash_a.w/(1.+.047*dot(wp-flash_a.xyz,wp-flash_a.xyz));
	heat+=flash_b.w/(1.+.05*dot(wp-flash_b.xyz,wp-flash_b.xyz));
	vec3 coat=a*(vec3(.063,.095,.092)+cool*top*.72+vec3(.81,.85,.74)*lit*.95);
	coat+=hot*(a*(.08+.49*raid+heat)*max(.02,-n.z)+.186*rim*(.19+raid+heat));
	coat+=cool*(rim*.158+wet*metal*.82+lit*metal*.246);
	float steam=smoothstep(6.,34.,length(CAMERA_POSITION_WORLD-wp));
	vec3 air=vec3(.066,.096,.123)+vec3(.33,.381,.368)*flare.w+hot*(.094*raid+.21*heat);
	ALBEDO=mix(coat,air,steam*(.31+.26*variety));
}
