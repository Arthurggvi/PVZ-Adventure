// 雨夜军装。所有兵种以同一套骨架和湿布材质投影。UV 存储骨号与表面类别。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

uniform vec4 bones[69];
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D pigment : source_color, filter_linear_mipmap;
uniform int duty;
uniform float dye;
uniform float wet;
uniform float red;
uniform float hurt;
uniform float burn;
uniform float chill;
uniform float fury;
uniform float signal_lamp;
uniform float damage;
uniform float dim;
uniform float sever;
varying vec3 wn;
varying vec3 pt;
varying vec3 local;
varying flat float type;
varying flat int part;

vec3 posed(int id,vec4 v){
	int k=id*3;
	return vec3(dot(bones[k],v),dot(bones[k+1],v),dot(bones[k+2],v));
}

void vertex(){
	part=int(round(UV.x));
	type=round(UV.y);
	pt=VERTEX;
	vec3 p=VERTEX;
	bool mask=duty==3 || duty==7;
	if((part==4 && type==13. && duty==4) || (mask && (part==3 || (part==2 && (type==5. || type==6. || type==14. || type==10. || type==1.))))){
		p=vec3(.0);
	}
	if((type==21. && duty!=4) || (type==19. && duty==4) || (type==20. && !mask) ||
		((type==17. || type==18.) && mask) || (part==4 && type==12. && duty==4))p=vec3(0.);
	if(type==16.)p.y*=max(.0,signal_lamp);
	if(part==5){
		p.x+=max(.0,-p.y)*(.093*sin(wet*9.1+p.z*13.)+.16*fury);
		p.z+=max(.0,-p.y)*.14*sin(p.x*6.1-wet*7.9);
	}
	if(part==22){
		p.z+=.063*sin(wet*6.12+p.y*9.3)*max(.0,.21-p.y);
	}
	if(part==21){
		// 手台线圈两端分别固定在话筒和电台，弧垂随两端距离而变。
		vec3 a=posed(19,vec4(.01,-.13,.01,1.));
		vec3 b=posed(20,vec4(.26,.47,.15,1.));
		if(duty==7){
			a=posed(18,vec4(.136,.031,.028,1.));
			b=posed(20,vec4(.447,.177,.136,1.));
		}
		float t=clamp(p.y,.0,1.);
		local=mix(a,b,t)+vec3(p.x,-(duty==7?.338:.18)*sin(t*PI),p.z+.128*sin(t*PI));
	}else{
		local=posed(part,vec4(p,1.));
	}
	VERTEX=local;
	wn=normalize(MODEL_NORMAL_MATRIX*posed(part,vec4(NORMAL,.0)));
}

void fragment(){
	if((abs(local.x)>2.99 || abs(local.y*.995-local.z*.094-.84)>2.24))discard;
	vec3 eye=vec3(.0,.0,1.);
	vec3 n=normalize(wn);
	if(dot(n,eye)<.0)n=-n;
	float edge=1.-clamp(dot(n,eye),.0,1.);
	float rim=pow(edge,2.17);
	vec2 surf=pt.xy+pt.z*vec2(.49,.94)+vec2(dye,float(part)*.133);
	float grit=texture(grain,surf*2.56).r;
	float stain=texture(grain,surf*.91+vec2(.0,grit*.068)).r;
	float tear=texture(grain,surf*8.33).r;
	vec3 cloth=COLOR.rgb;
	bool hard=(type==2. || type==3. || type==13. || type==9.);
	bool face=type==1. || type==10.;
	if(duty==4 && type==0.)cloth=mix(cloth,vec3(.184,.179,.165),.68);
	if(type==0. || type==8. || type==4.){
		float mottling=mix(.789,1.12,smoothstep(.26,.72,grit));
		cloth*=mottling*(.891+.248*stain)*(.83+.33*dye);
		float blood=smoothstep(.66,.746,.42*grit+.29*stain+.29*tear+.172*damage);
		float spat=smoothstep(.79,.87,tear+.17*grit);
		cloth=mix(cloth,vec3(.349,.063,.041)*(.39+.94*grit),clamp(blood+.51*spat,.0,.97));
	}
	if(type==12.){
		cloth*=.73+.45*grit;
		if(pt.y<-.15)cloth*=.77+.43*tear;
	}
	if(type==13.){
		cloth*=.46+.83*grit;
		cloth=mix(cloth,vec3(.19,.116,.076),smoothstep(.59,.74,stain*.48+tear*.52));
		cloth+=smoothstep(.66,.787,tear)*.22;
	}
	float dirt=(1.-smoothstep(.0,.36,local.y))*(.43+.94*stain);
	cloth=mix(cloth,vec3(.141,.101,.061),.47*dirt);
	cloth*=1.-burn*(.35+.56*grit);
	// 按各肢段的轴向取原衣料上的压线、靴带和机油痕，手部与枪械仍用独立曲面。
	if(part>=5 && part<=16){
		vec2 ref=vec2(.0);
		float ink_weight=.0;
		if(part==8 || part==11){
			ref=vec2(202.+pt.x*181.+pt.y*24.,294.-pt.y*147.+pt.x*32.);
			ink_weight=.79;
		}else if(part==7 || part==10){
			ref=vec2(232.+pt.y*42.+pt.x*95.,228.-pt.y*126.-pt.x*33.);
			ink_weight=.76;
		}else if(part==12 || part==15){
			ref=vec2(282.-pt.y*106.+pt.x*128.,84.-pt.y*134.-pt.x*104.);
			ink_weight=.73;
		}else if(part==13 || part==16){
			ref=vec2(311.+pt.y*152.+pt.x*46.,126.-pt.y*86.+pt.x*104.);
			ink_weight=.68;
		}else if(part==5){
			ref=vec2(301.+pt.x*115.,159.-pt.y*167.+pt.z*49.);
			ink_weight=.65;
		}
		vec4 draw=texture(pigment,ref/vec2(1536.,1024.));
		vec3 wear=mix(draw.rgb,vec3(dot(draw.rgb,vec3(.278,.61,.112))),duty==4?.61:.0);
		cloth=mix(cloth,wear,draw.a*ink_weight);
	}
	if((part==6 || part==9) && pt.y<-.303)cloth=mix(cloth,vec3(.37,.026,.016)*(.37+grit),sever);
	if(sever>.0 && local.y<-.091 && (part==7 || part==8 || part==10 || part==11 || part==18 || part==19))discard;
	vec3 sky=vec3(.56,.758,.91);
	vec3 heat=vec3(1.,.309,.071);
	vec3 key=normalize(vec3(-.592,.883,.423));
	float top=max(.0,dot(n,key));
	float moon=max(.0,dot(n,normalize(vec3(.451,.72,-.49))));
	float line=1.-smoothstep(.68,.97,edge);
	float diffuse=.296+.423*top+.251*smoothstep(.133,.28,top)+.24*smoothstep(.713,.83,top);
	float wetness=hard?.93:(type==4.?.346:.136);
	float glint=pow(max(.0,dot(reflect(-eye,n),normalize(vec3(.62,.633,-.58)))),14.);
	vec3 ink=mix(vec3(.103,.083,.062),vec3(1.),mix(.44,1.,line));
	vec3 lit=cloth*diffuse*ink*(.99+max(.0,n.z)*.16);
	lit+=sky*wetness*(.48*glint+.18*rim+.17*moon);
	lit+=heat*(.24*red*rim+.41*red*cloth*max(.0,n.x));
	if(face)lit+=cloth*.076;
	if(type==5.)lit=vec3(1.02,.958,.782)*(.778+.323*top);
	if(type==5. || type==9.)lit=mix(lit,vec3(.593,.016,.008)+vec3(.55,.097,.015)*pow(top,1.69),.92*fury);
	if(type==6. || type==14.)lit=cloth*.315;
	if(type==15.)lit=vec3(1.41,.19,.031)*(.29+signal_lamp*(.91+.29*sin(24.*wet)));
	if(type==9.)lit+=vec3(.92,.83,.63)*(glint+.51*pow(max(.0,dot(n,normalize(vec3(-.75,.29,.821)))),49.))+.11*rim;
	if(type==5. || type==9.)lit+=vec3(.3,.182,.109)*pow(max(.0,dot(n,normalize(vec3(-.59,.42,.829)))),43.);
	if(type>=17.){
		// 头骨有真实的纵深。原稿的眼窝与牙缝在左右侧面各占一套坐标。
		vec2 ink_uv=UV2*vec2(1536.,1024.);
		vec4 source=texture(pigment,UV2);
		if(ink_uv.x<.01)source=vec4(.071,.058,.048,1.);
		if(source.a<.19)discard;
		vec2 eye_center=type==20.?vec2(1191.,402.):vec2(204.,56.);
		float orb=1.-smoothstep(6.8,9.4,length(ink_uv-eye_center));
		if(type==20.)orb=max(orb,1.-smoothstep(.67,1.,length((ink_uv-vec2(1169.,404.))/vec2(4.7,9.91))));
		if(type==19. && ink_uv.x>.01 && ink_uv.y>42.+(ink_uv.x-225.)*.14+abs(ink_uv.x-212.)*.099)discard;
		if(type==17. || type==20.){
			source.rgb=mix(source.rgb,vec3(1.18,.028,.009)*(.34+.74*source.r),orb*fury);
		}
		lit=source.rgb*(.828+.28*top+.14*moon+.08*dye)+sky*.12*rim;
		if(type==19. || type==21.)lit+=sky*glint*.43;
		if(type==20.)lit+=vec3(.43,.026,.011)*orb*fury;
	}
	lit*=vec3(1.-.27*chill,1.-.12*chill,1.);
	lit+=vec3(.124,.397,.674)*chill*(.74+.47*grit);
	lit*=1.-.48*dim;
	lit+=vec3(.96,.421,.267)*hurt*(.27+.32*grit);
	ALBEDO=max(lit,vec3(.003));
}
