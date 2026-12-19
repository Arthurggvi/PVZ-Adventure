// 泥柱、破木、大小不同的湿土块共用初速度。柱顶先撕裂，重块越过烟顶，火星在半途熄灭。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

uniform float raid;
uniform vec4 flare;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 wp;
varying vec3 wn;
varying flat vec4 info;
varying flat float particle;
varying flat float age;
varying flat float dying;
varying flat float id;

// 整数部分低频，避免多个渲染后端的正弦精度差让碎片和泥柱分家。
float hash(float p){
	p=fract(p*.1031);
	p*=p+33.33;
	return fract((p+p)*p);
}
vec3 turn(vec3 p,vec3 a,float t){
	return p*cos(t)+cross(a,p)*sin(t)+a*dot(a,p)*(1.-cos(t));
}
void vertex(){
	info=INSTANCE_CUSTOM;
	float serial=round(UV.x);
	particle=round(UV.y);
	id=mod(serial,23.);
	float key=info.y+id*4.17;
	float seed=serial*.943+info.y;
	float t=info.x;
	float scatter=hash(seed+9.92);
	float aside=hash(seed+2.87);
	float wide=hash(key+5.85);
	float reach=hash(key+.21);
	float heading=key*2.401+hash(key)*1.11;

	float lift=(.31+reach*1.19)*(.42+.73*wide);
	float range_xz=(1.61-wide*1.34)*(.54+.76*hash(key+7.15));
	float energy=info.z>.5 && info.z<1.5 ? .56:1.;
	float depth=MODEL_MATRIX[3].y/max(.1,length(MODEL_MATRIX[0].xyz));
	vec3 g=vec3(.0);
	dying=0.;
	{
		float wood=step(.5,particle)*(1.-step(1.5,particle));
		float spark=step(2.5,particle);
		float small=step(1.5,particle);
		float vertical=energy*(.48+scatter*.95)*lift;
		float horizontal=energy*range_xz*(.78+aside*.76);
		float speed=.943+.586*scatter;
		vertical+=.24*wood+.38*spark;
		horizontal+=wood*.26+spark*.47;
		heading+=(aside-.5)*.46;
		if(serial<5.5){
			// 一小撮越过前沿砸向观察者的大土块。相同编号对应延迟的回震声。
			heading=1.57+(serial-2.5)*.22+.068*(aside-.5);
			horizontal=1.61+scatter*.72;
			vertical=.39+.417*aside;
		}
		vec2 dir=vec2(cos(heading),sin(heading));
		float dt=max(0.,t-aside*.057);
		float flight=(.37+sqrt(max(.01,vertical+depth))*.93)/speed;
		float phase=dt/flight;
		float u=min(1.,phase);
		// 高阻力的初段上冲，回落后短跳一次再滑进泥里。
		float h=vertical*(1.-pow(1.-u,8.8))*(1.-u*u)-depth*u*u;
		float skid=clamp((dt-flight)*3.8,0.,1.);
		float x=(1.-pow(1.-u,4.36))*.76+u*.24;
		h+=skid*(1.-skid)*.175;
		float rest=step(.857,info.w)*step(.45,aside)*(1.-small);
		dying=smoothstep(1.92+aside*.69,3.62+aside*.41,t)*mix(.19,.003+.008*scatter,rest);
		g=vec3(dir.x*horizontal*(x+.068*skid),h-dying,dir.y*horizontal*(x+.068*skid));
		vec3 a=normalize(vec3(aside-.5,scatter-.42,hash(seed*1.23)-.39));
		float theta=hash(seed)*8.+(u+skid*.155)*(6.68+scatter*14.7);
		if(spark>.1){
			vec3 v=vec3(dir.x*horizontal*(2.37-2.25*u),vertical*(2.1-5.22*u),dir.y*horizontal*(2.37-2.25*u));
			float hot=.84+.76*aside;
			VERTEX=vec3(VERTEX.xy,.0)*hot*2.25+VERTEX.z*v*(2.91-2.07*u);
			VERTEX*=1.-smoothstep(.23,.55+scatter*.37,phase);
		}else{
			if(wood>.5){
				float torn=hash(seed+floor((VERTEX.y+.21)*39.2));
				VERTEX.x+=VERTEX.y*(.26*torn-.13);
				VERTEX.y*=.76+.38*torn;
			}
			VERTEX=turn(VERTEX,a,theta);
			NORMAL=turn(NORMAL,a,theta);
			VERTEX*=1.-.7*small*smoothstep(1.,1.21,phase);
			VERTEX.y*=1.-(.52+.16*wood)*skid;
		}
		if(serial<5.5 && info.w<.9)VERTEX*=.53;
		VERTEX+=g;
	}
	age=t;
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
	if(wp.y<-.047)discard;
	vec3 eye=normalize(CAMERA_POSITION_WORLD-wp);
	vec3 n=normalize(wn);
	if(dot(n,eye)<0.)n=-n;
	float edge=pow(1.-clamp(dot(n,eye),.0,1.),2.4);
	float falloff=1.-exp(-max(.0,length(wp-CAMERA_POSITION_WORLD)-7.)*.009);
	float grit=texture(grain,wp.xy*1.31+wp.z*.52).r;
	float flash=exp(-age*6.1);
	float dusk=max(.0,dot(n,normalize(vec3(-.59,.61,-.77))));
	vec3 red=vec3(1.,.234,.051);
	vec3 base=(COLOR.rgb+vec3(.081,.062,.048))*(1.43*grit+.37);
	vec3 light=vec3(.146,.163,.19)+vec3(.46,.68,.74)*(.44*dusk+.3*edge);
	light+=red*(.26*raid+flash*(1.+edge*2.52))+vec3(.71,.75,.72)*flare.w*(.15+edge);
	vec3 lit=base*light+vec3(.081,.074,.061)*edge;
	if(particle>2.5){
		float t=age*(.724+.536*hash(id));
		lit=mix(vec3(1.11,.107,.018),vec3(2.24,1.536,.727),exp(-t*2.97))*(1.-smoothstep(.53,1.31,t));
	}
	ALBEDO=mix(lit,vec3(.188,.238,.261)+red*(.16*raid+.16*flash),falloff);
}
