// 军械和断墙共用的材质，UV.x 记录部件类别，UV.y 记录树干和断线的归属。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D relief : repeat_enable, filter_linear_mipmap;
uniform sampler2D wood : source_color, filter_linear_mipmap;
uniform sampler2D masonry : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D plate : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D beam : source_color, repeat_enable, filter_linear_mipmap;
uniform bool log_mesh;
uniform float clock;
uniform vec4 flare;
uniform vec4 flash_a;
uniform vec4 flash_b;
uniform float raid;
uniform float settle;
uniform float gleam;
uniform float fracture;
varying vec3 wp;
varying vec3 wn;
varying flat float kind;

#include "res://scripts/adventure/haze/soil.gdshaderinc"

void vertex(){
	kind = log_mesh ? 7. : floor(UV.x+.5);
	// 被炸断的两棵树各有独立断口。近侧朝侧前方倒，远侧向壕沟折，落地后压断细枝。
	if(UV.y>20.5 && UV.y<24.5){
		bool near_tree=UV.y<21.5 || (UV.y>22.5 && UV.y<23.5);
		float age=max(0.,fracture-(near_tree?.0:.138));
		vec3 root=near_tree?vec3(-2.88,.087,-10.03):vec3(-1.3,.124,-13.2);
		vec3 axis=normalize(near_tree?vec3(.47,.0,.91):vec3(-.84,.0,-.42));
		if(UV.y<22.5){
			float turn=age*(near_tree?.969:1.34)+.798*age*age;
			float lift=max(.0,turn-1.55);
			float a=min(1.55,turn)-sin(min(3.14159,lift*4.46))*.099;
			float s=sin(a);
			float c=cos(a);
			vec3 limb=VERTEX-root;
			vec3 bend=limb*c+cross(axis,limb)*s+axis*dot(axis,limb)*(1.-c);
			bend.y*=1.-smoothstep(1.38,1.82,turn)*.77;
			VERTEX=root+bend;
			NORMAL=NORMAL*c+cross(axis,NORMAL)*s+axis*dot(axis,NORMAL)*(1.-c);
		}else{
			// 线缆被拽断后，从没有支撑的一端向下甩，另一端仍挂在壕边。
			float span=clamp((VERTEX.x+13.4)/(root.x+13.4),.0,1.);
			float dt=max(.0,age-(1.-span)*.184);
			float w=sin(span*4.4+dt*11.)*exp(-dt*2.);
			VERTEX.z+=min(1.,dt*1.96)*(1.65*axis.x+w*.6)*span;
			VERTEX.x+=min(1.,dt*1.78)*(.74*w-.87*axis.z)*span;
			VERTEX.y=max(.023,VERTEX.y-min(8.,4.96*dt*dt)*sqrt(span));
		}
	}
	if(kind==10. || kind==11. || kind==13. || kind==14.){
		float delta=.0;
		float local_dip=field_height(UV2,delta);
		float stalk=max(.0,VERTEX.y);
		if(kind==10.){
			float wave=sin(clock*2.6+VERTEX.x*4.8+VERTEX.z);
			float slipstream=smoothstep(1.39,3.52,clock);
			VERTEX.x+=stalk*stalk*(.62*wave+slipstream*1.673);
			VERTEX.z+=stalk*stalk*(.41*wave+slipstream);
		}
		VERTEX.y+=max(-.032,local_dip)*1.49-.011;
	}
	if(kind==5.){
		float high=smoothstep(.31,2.57,VERTEX.y);
		float face=atan(VERTEX.z,VERTEX.x);
		VERTEX.xz*=1.+high*.021*sin(clock*6.13+face*5.);
		VERTEX.y+=high*.042*sin(clock*4.+face*3.);
	}
	if(kind==8.){
		float low=clamp((.66-VERTEX.y)*3.,0.,1.);
		VERTEX.x+=.086*sin(clock*4.56+VERTEX.y*10.+VERTEX.z*3.6)*low;
		VERTEX.z+=.067*sin(clock*11.38+VERTEX.x*9.3)*low;
	}
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}

float radiance(vec3 n,vec4 src,float k){
	vec3 d=src.xyz-wp;
	return src.w*(.145+.855*max(0.,dot(n,normalize(d))))/(1.+k*dot(d,d));
}

void fragment(){
	vec3 eye=normalize(CAMERA_POSITION_WORLD-wp);
	vec3 n=normalize(wn);
	if(dot(n,eye)<0.)n=-n;
	vec3 alb=COLOR.rgb;
	vec2 facing=abs(n.y)>.64 ? wp.xz : (abs(n.x)>.6 ? wp.zy : wp.xy);
	float dent=texture(grain,facing*.173).r;
	float ash=texture(grain,facing*.89).r;
	if(log_mesh)alb=texture(wood,UV).rgb;
	else if(kind==6.||kind==0.)alb*=.12+texture(masonry,facing*.207).rgb*1.34;
	else if(kind==1.)alb*=.21+1.35*texture(plate,facing*.38).rgb;
	else if(kind==7.)alb*=.12+1.18*texture(beam,facing*vec2(.42,.216)).rgb;
	if(kind==9. || kind==12.){
		vec2 bark_uv=facing*vec2(2.87,.314);
		float scratch=texture(grain,bark_uv).r;
		float peel=texture(grain,bark_uv*3.91+scratch*.087).r;
		float line=smoothstep(.16,.69,scratch*.77+peel*.33);
		alb*=.416+.63*line;
		if(kind==12.)alb+=vec3(.2,.122,.068)*line;
		n=normalize(n+vec3(.5-scratch,.113*(peel-.5),.38*(peel-.39)));
	}
	alb*=.27+.68*dent+.52*ash;
	vec3 l=normalize(vec3(.43,.38,-.87));
	float sun=max(dot(l,n),0.);
	float edge=pow(1.-clamp(dot(n,eye),.0,1.),2.7);
	vec3 cold=vec3(.51,.775,.935);
	vec3 hot=vec3(1.,.232,.052);
	vec3 lit=alb*(vec3(.083,.126,.164)+cold*(sun*.82+.2*edge));
	float deep=1.-smoothstep(-49.,-10.,wp.z);
	float flame=(.25+.93*raid+.081*sin(clock*4.52+wp.x))*(1.-smoothstep(-56.,-8.,wp.z));
	float impact=radiance(n,flash_a,.032)+radiance(n,flash_b,.027);
	float white=radiance(n,flare,.00105);
	vec3 spec=reflect(-eye,n);
	float gloss=(kind==1.||kind==3.)?.71:.13;
	lit+=hot*alb*(impact*4.88+flame*(.083+1.27*max(.0,-n.z)+.28*edge)+raid*.18);
	lit+=alb*vec3(1.,1.037,.93)*white*1.98;
	lit+=gloss*cold*(.61*pow(max(.0,dot(spec,l)),22.)+1.71*white*pow(max(0.,dot(spec,normalize(flare.xyz-wp))),13.));
	if(kind==9. || kind==12.)lit+=cold*edge*(.139+.23*flare.w)*ash;
	if(kind==11.){
		float brass=pow(max(.0,dot(spec,normalize(vec3(.43,.971,-.79)))),14.);
		lit+=alb*(brass+.346*edge+.116)+hot*.085*edge;
	}
	if(kind==10.)lit+=alb*(edge*.54+.132*sun)+vec3(.29,.193,.147)*impact;
	if(wp.y>3.&&kind==1.)lit+=hot*(.06+.31*raid)*edge;
	if(kind==2.)lit=alb*vec3(1.24,.96,.73)*(.84+.16*sin(clock*9.61+wp.x*13.));
	if(kind==5.)lit=alb*(vec3(.108,.14,.18)+vec3(.641,.542,.416)*flare.w*(.386+.57*abs(n.y)));
	if(kind==8.)lit+=alb*vec3(.47,.38,.36);
	lit*=.41+.59*smoothstep(-.11,.52,wp.y);
	// 雾层和近景的烟火分离。远处尖塔只能看见剪影，飞机之间也留有空气。
	float depth=length(CAMERA_POSITION_WORLD-wp);
	vec2 plane=wp.xy*.012+wp.z*.004-vec2(clock*.008,clock*.001);
	float fog=texture(grain,plane).r;
	float height=exp(-max(wp.y-.21,0.)*.122);
	float falloff=1.-exp(-max(0.,depth-6.)*(.0083+.0097*height));
	float front=exp(-abs(wp.x-3.)*.052)*(.33+fog);
	float lit_fog=(.15+1.26*raid)*deep*height*(.19+front);
	vec3 cloud=mix(vec3(.043,.114,.16),vec3(.355,.446,.456),smoothstep(-.54,.47,-eye.x));
	cloud+=vec3(1.,.82,.58)*exp(-length((eye.xy+vec2(.34,.184))*vec2(4.1,5.1)))*.86;
	cloud+=hot*(lit_fog+.38*impact);
	cloud+=vec3(.82,.88,.82)*flare.w*(.21+.66*height);
	float smoke=clamp(falloff*(.52+fog*.64)+.12*deep*height,.0,.92);
	lit=mix(lit,cloud,smoke);
	lit+=hot*gleam*.046;
	ALBEDO=max(lit,vec3(.003));
}
