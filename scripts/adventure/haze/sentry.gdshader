// 近景跑兵。每顶点四个骨骼权重，金属与湿布采用不同的粗糙度和法线。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform vec4 bones[69];
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D flesh : source_color, filter_linear_mipmap;
uniform sampler2D wool : source_color, filter_linear_mipmap;
uniform sampler2D shell : source_color, filter_linear_mipmap;
uniform sampler2D kit : source_color, filter_linear_mipmap;
uniform sampler2D flesh_n : filter_linear_mipmap;
uniform sampler2D wool_n : filter_linear_mipmap;
uniform sampler2D shell_n : filter_linear_mipmap;
uniform sampler2D kit_n : filter_linear_mipmap;
uniform bool fallen;
uniform float hit;
uniform float dye;
uniform float wet;
// 张口幅度、回望、眨眼、追视高处。
uniform vec4 reaction;
uniform float red;
uniform vec4 flare;
uniform vec4 flash_a;
uniform vec4 flash_b;
varying vec3 wp;
varying vec3 wn;
varying vec3 bind_point;
varying vec3 expression;
varying flat int piece;

vec3 posed(int id,vec4 v){
	int k=id*3;
	return vec3(dot(bones[k],v),dot(bones[k+1],v),dot(bones[k+2],v));
}

void vertex(){
	ivec2 packed_ids=ivec2(round(UV2));
	ivec4 ids=ivec4(packed_ids.x%32,packed_ids.x/32,packed_ids.y%32,packed_ids.y/32);
	vec4 weights=COLOR/max(.001,dot(COLOR,vec4(1.)));
	vec3 position=vec3(.0);
	vec3 normal=vec3(.0);
	piece=int(floor(UV.x));
	UV=(UV-vec2(float(piece)+.0625,.0625))/.875;
	bind_point=VERTEX;
	if(piece==0 && VERTEX.x<-.023){
		float across=abs(VERTEX.z);
		float center=1.-smoothstep(.018,.053,across);
		float jaw=1.-smoothstep(1.6219,1.6237,VERTEX.y+.0015*across/.03-.00168*NORMAL.y);
		float lower=jaw*reaction.x*(1.-smoothstep(-.086,-.024,VERTEX.x))*(.49+.51*center);
		VERTEX.y-=lower;
		VERTEX.x+=lower*.29;
		float cheek=1.-smoothstep(.011,.024,abs(across-.0312));
		float brow=1.-smoothstep(.003,.024,abs(VERTEX.y-1.714));
		float lids=1.-smoothstep(.002,.012,abs(VERTEX.y-1.702));
		VERTEX.y+=cheek*brow*(.0052*reaction.y*(1.-smoothstep(.019,.047,across))-.003*reaction.z);
		VERTEX.y-=cheek*lids*(VERTEX.y-1.701)*reaction.z;
		VERTEX.x-=cheek*lids*.004*reaction.z;
	}
	if(piece==4 || piece==5){
		float strap=1.-smoothstep(1.593,1.692,VERTEX.y);
		VERTEX.y-=strap*(.032+reaction.x*.51);
		VERTEX.x+=strap*.022;
		VERTEX.z*=1.-.145*strap;
	}
	expression=VERTEX;
	for(int j=0;j<4;j++){
		if(weights[j]>.0){
			position+=posed(ids[j],vec4(VERTEX,1.))*weights[j];
			normal+=posed(ids[j],vec4(NORMAL,.0))*weights[j];
		}
	}
	VERTEX=position;
	wp=(MODEL_MATRIX*vec4(position,1.)).xyz;
	wn=normalize(MODEL_NORMAL_MATRIX*normal);
}

// 使用已经变形的三角形恢复切线方向，翻转的衣袖共用同一份法线图。
vec3 detail_normal(vec3 n,vec3 dpdx,vec3 dpdy,vec2 du,vec2 dv,vec3 detail){
	vec3 v=cross(dpdy,n);
	vec3 u=cross(n,dpdx);
	vec3 t=v*du.x+u*dv.x;
	vec3 b=v*du.y+u*dv.y;
	float scale=inversesqrt(max(1e-13,max(dot(t,t),dot(b,b))));
	return normalize(t*scale*detail.x+b*scale*detail.y+n*max(.21,detail.z));
}

float impact(vec4 light,vec3 n){
	vec3 d=light.xyz-wp;
	return light.w*(.132+.868*max(.0,dot(n,normalize(d))))/(1.+.054*dot(d,d));
}

void fragment(){
	vec3 view=normalize(CAMERA_POSITION_WORLD-wp);
	vec3 n=normalize(wn);
	if(dot(n,view)<.0)n=-n;
	vec3 pigment=vec3(.247,.201,.15);
	vec3 detail=vec3(.5,.5,1.);
	vec2 du=dFdx(UV);
	vec2 dv=dFdy(UV);
	if(piece==0){
		pigment=textureGrad(flesh,UV,du,dv).rgb;
		detail=textureGrad(flesh_n,UV,du,dv).rgb;
	}else if(piece==1){
		pigment=textureGrad(wool,UV,du,dv).rgb;
		detail=textureGrad(wool_n,UV,du,dv).rgb;
	}else if(piece==2){
		pigment=textureGrad(shell,UV,du,dv).rgb;
		detail=textureGrad(shell_n,UV,du,dv).rgb;
	}else if(piece==3){
		pigment=textureGrad(kit,UV,du,dv).rgb;
		detail=textureGrad(kit_n,UV,du,dv).rgb;
	}else if(piece==4){
		pigment=vec3(.471,.397,.273);
	}else if(piece>=6){
		pigment=vec3(UV.x,.28*UV.x+.72*UV.y,UV.y);
	}
	vec2 pat=bind_point.xy+bind_point.zy*vec2(.746,.36)+dye;
	float grit=texture(grain,pat*2.47).r;
	float grit2=texture(grain,pat*8.79).r;
	float damp=texture(grain,pat*.81+grit*.024).r;
	float water=texture(grain,pat*vec2(7.8,1.86)+vec2(.0,wet*.64)).r;
	float rim=pow(clamp(1.-dot(n,view),.0,1.),2.46);
	n=detail_normal(n,dFdx(wp),dFdy(wp),du,dv,detail*2.-1.);
	vec3 key=normalize(vec3(-.58,.92,.13));
	vec3 back=normalize(vec3(.36,.48,-.88));
	vec3 sky=vec3(.549,.727,.897);
	vec3 heat=vec3(1.,.314,.089);
	float dirt=clamp(.77-smoothstep(.07,.84,bind_point.y)+.56*damp+.51*grit,.0,1.);
	if(piece>=6)dirt=.04;
	float mud=smoothstep(.51,.76,.27*grit+.42*damp+.31*grit2+.15*dirt);
	float shade=smoothstep(.015,.68,wp.y);
	float metal=piece==2 || piece==6 || piece==4?1.:.0;
	float cloth=piece==1 || piece==3?1.:.0;
	float blood=smoothstep(.678,.769,.41*grit+.39*grit2+.20*damp+.08*dye);
	pigment=mix(pigment,vec3(dot(pigment,vec3(.28,.584,.136))),.37+.14*cloth);
	pigment*=mix(.72,1.29,damp)*(.72+grit2*.58);
	pigment=mix(pigment,vec3(.185,.135,.088)*(.69+grit),mud*.61);
	pigment=mix(pigment,vec3(.218,.035,.017),blood*.84);
	float moon=max(.0,dot(n,key));
	float rear=max(.0,dot(n,back));
	float face=max(.0,dot(n,normalize(vec3(-.48,.24,.82))));
	float burst=impact(flash_a,n)+impact(flash_b,n);
	vec3 fire_pos=normalize(flare.xyz-wp);
	float overhead=max(.0,dot(n,fire_pos));
	float power=.33+red*.39;
	if(piece==1)pigment*=vec3(.97,.832,.621);
	if(piece==3)pigment*=vec3(1.29,1.08,.86);
	if(piece==8)pigment*=vec3(.78,.711,.69);
	vec3 amb=sky*(.187+moon*.47+face*.22+rear*.56+.17*max(.0,n.y));
	amb+=heat*(.053+.35*rear+.23*max(.0,-n.y))*power;
	amb+=vec3(1.,.942,.86)*flare.w*(.187+.86*overhead);
	amb+=vec3(1.,.421,.108)*burst*1.473;
	float shine=clamp(.07+metal*.21+.151*water+.16*grit,.0,.62);
	float glint=pow(max(.0,dot(n,normalize(key+view))),13.+metal*24.);
	float gleam=pow(max(.0,dot(n,normalize(back+view))),12.+metal*26.);
	float light=pow(max(.0,dot(n,normalize(fire_pos+view))),31.);
	float drips=smoothstep(.625,.785,water*.66+grit2*.34);
	vec3 luster=sky*(glint*.62+rim*(.14+.64*moon));
	luster+=mix(sky,heat,clamp(red,.0,.83))*(gleam+rear*rim*.76);
	luster+=vec3(1.,.958,.891)*flare.w*(light+.47*rim*overhead);
	luster+=heat*burst*rim;
	vec3 color=pigment*amb+luster*(shine+.25*drips);
	float ao=(.51+.49*shade)*(.67+.45*grit);
	if(piece==0 && bind_point.y>1.6){
		ao*=.85-.36*smoothstep(1.687,1.759,bind_point.y);
		float socket=length((vec2(bind_point.y,abs(bind_point.z))-vec2(1.706,.031))*vec2(1.4,.883));
		ao*=.56+.44*smoothstep(.008,.022,socket);
		// 张口时压暗两唇间的内壁，保留唇缘与门齿的明暗分界。
		vec2 lips=vec2(expression.z/.024,(expression.y-1.6232+reaction.x*.43)/(.001+.476*reaction.x));
		float gap=(1.-smoothstep(.67,1.081,length(lips)))*(1.-smoothstep(-.085,-.057,expression.x));
		ao*=1.-gap*.923;
	}
	if(piece==10)ao*=.52;
	// 镜外远炮扫亮棉布、肩带和脸侧，背后仍由机群轮廓光勾边。
	float wash=smoothstep(.62,1.11,wet)*(1.-smoothstep(1.21,2.4,wet));
	float orange=max(.0,dot(n,normalize(vec3(-.63,.21,-.61))));
	float contact=1.-smoothstep(-.036,.049,wp.y);
	color+=vec3(1.,.384,.121)*(.25+.81*wash)*orange*(pigment*.91+rim*.13);
	color+=heat*(.065+.25*wash)*max(.0,dot(n,normalize(vec3(-.71,-.24,.47))))*pigment;
	if(piece==9){
		// 眼睛保留真实球面。先朝来弹偏转，头转到后视线稍收。
		vec2 pupil=bind_point.zy-vec2(.0312*sign(bind_point.z)+.0076*reaction.y,1.703+.0043*reaction.w);
		float eye=length(pupil);
		color=mix(vec3(.039,.033,.027),vec3(.429,.44,.395)*(.262+amb*.74),smoothstep(.0054,.0076,eye));
		color+=vec3(.71,.786,.83)*pow(max(.0,dot(n,normalize(key+view))),47.);
		color=mix(color,vec3(.032,.016,.01),reaction.z);
		ao=.71;
	}
	if(hit>.0){
		float r=length((bind_point-vec3(-.021,1.46,.113))*vec3(2.47,2.76,2.86));
		float wound=1.-smoothstep(.187,.68,r+.57*(grit-.41));
		color=mix(color,vec3(.293,.021,.01)*(.29+.82*grit2),wound*.93);
	}
	if(fallen){
		// 破口从耳后延伸至衣领。泥水压暗浸湿的帆布和血迹。
		float injury=length((bind_point-vec3(.081,1.594,-.079))*vec3(3.46,3.82,4.87));
		float wound=1.-smoothstep(.37,.72,injury+.5*(.64-grit)+.55*(.5-grit2));
		float stain=smoothstep(.546,.754,.66*grit2+.34*damp+(.42-abs(wp.y))*.18);
		float red_earth=clamp(.82*stain+wound,.0,1.);
		color*=.74+.46*smoothstep(.0,.37,wp.y);
		vec3 clot=mix(vec3(.068,.006,.003),vec3(.386,.047,.028),grit);
		color=mix(color,clot*(.48+.52*moon)+luster*.211,red_earth);
	}
	if(contact>.0)color+=sky*contact*max(.0,glint)*.41;
	ALBEDO=color*ao;
}
