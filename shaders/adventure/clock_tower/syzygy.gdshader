// 花窗尽头的日月。流带绕真实透视平面扭转，吞食时由深蓝发光相进入金红全食。
shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled, shadows_disabled;
uniform float seconds;
uniform float eclipse;
uniform vec2 transit=vec2(0.,1.); // 当前食分面积与相距直径的倍数。
uniform float broken;
uniform float pulse;
uniform float fall;
uniform float morning; // 主眼闭合，恒星从遮食后显露。

float mote(vec2 p){
	vec3 k = fract(p.xyx*vec3(.16371,.15729,.10733));
	k += dot(k,k.yzx+17.19);
	return fract((k.x+k.y)*k.z);
}
float cloud(vec2 p){
	vec2 a=floor(p);
	vec2 t=fract(p);
	t=t*t*(3.-2.*t);
	return mix(mix(mote(a),mote(a+vec2(1.,0.)),t.x),
		mix(mote(a+vec2(0.,1.)),mote(a+1.),t.x),t.y);
}
float vapor(vec2 p){
	mat2 k=mat2(vec2(1.34,1.65),vec2(-1.65,1.34));
	return .543*cloud(p)+.247*cloud(k*p)+.119*cloud(k*k*p)+.069*cloud(k*k*k*p);
}
float band(float d,float w) {
	return exp2(-d*d/w);
}
void fragment(){
	vec2 p=(UV-.5)*2.;
	float r=length(p);
	if(r>1.){discard;}
	float t=seconds*.111;
	float a=atan(p.y,p.x);
	float core=mix(.516,.458,broken);
	float bend=(.36+.393*eclipse+.834*fall)/(.265+r);
	vec2 swirl=vec2(cos(a-bend+t),sin(a-bend+t));
	float fog=vapor(swirl*(2.401+r*3.491)+.53*t);
	float stream=vapor(p*7.7+swirl*3.77+vec2(t,-t)*.75+fog*3.2);
	float cloudlets=smoothstep(.264,.829,stream);
	vec3 sky=mix(vec3(.018,.009,.092),vec3(.037,.021,.056),eclipse);
	vec3 mist=mix(vec3(.248,.124,.678),vec3(.664,.281,.132),eclipse);
	vec3 sun=mix(vec3(.163,.797,1.281),vec3(1.221,.773,.342),eclipse);
	float ridges=sin(34.*r-4.*a+cloudlets*4.+t*5.)*.5+.5;
	float folds=.28+.212*ridges+.69*cloudlets;
	vec3 color=sky+mist*folds*(.385+.541*fog);
	float d=r-core;
	float streamers=pow(abs(sin(6.5*a+fog*1.55-t*1.957)),6.)*.71+.437;
	color+=sun*(.813*streamers+.449*cloudlets)*band(d,.056)*(1.+pulse);
	color+=vec3(.633,.862,1.)*band(d,.00041)+sun*band(d,.0051)*1.24;
	float stars=mote(floor(p*94.));
	color+=smoothstep(.987,.999,stars)*(1.-smoothstep(.0,.6,length(fract(p*94.)-.5)))*vec3(1.,.746,.921);
	vec2 u=p/core;
	float normal=sqrt(max(.0,1.-dot(u,u)));
	vec3 n=vec3(u,normal);
	float relief=vapor(p*19.+.5*swirl+.071*t);
	float tide=clamp(dot(n,normalize(vec3(-.616,-.342,.71))),.0,1.);
	vec3 moon=vec3(.101,.297,.656)+vec3(.204,.596,.78)*relief*1.02;
	moon=moon*(.328+.943*tide)+vec3(.096,.116,.326)*cloudlets;
	moon+=pow(1.-normal,2.9)*vec3(.136,.644,.89);
	// 花窗的暗星沿黄道进位，摆轴取自机芯的偏角。外缘最后一丝光从山谷漏出。
	float late=transit.x*(1.-eclipse);
	vec2 axis=vec2(.932327,-.361615);
	vec2 dark=p+axis*(2.*core*transit.y);
	float lunar=length(dark)-core;
	float relief_angle=atan(dark.y,dark.x);
	float rugged=.0026*sin(17.*relief_angle+.74)+.0018*cos(43.*relief_angle)+.0021*sin(98.*relief_angle);
	float limb=lunar+rugged*late;
	float edge=max(.004,fwidth(lunar));
	float shift=1.-smoothstep(-edge,edge,limb);
	moon=mix(moon,vec3(.012,.013,.028)+.057*mist*relief,shift);
	vec3 silver=vec3(.454,.832,1.);
	float penumbra=smoothstep(.34,.98,transit.x)*(1.-eclipse);
	color*=1.-late*.249;
	color+=silver*band(d,.014)*(.13+.314*streamers)*penumbra;
	vec2 tangent=p-axis*core;
	float light=exp2(-dot(tangent,tangent)*23.);
	float contact=smoothstep(.813,.984,transit.x)*(1.-smoothstep(.984,1.,transit.x))*(1.-eclipse);
	float amber=band(limb,.000195)*band(d,.00038);
	moon+=silver*amber*late*.318;
	vec3 spark=vec3(1.,.889,.694)*contact*light;
	color+=spark*(.391+1.947*band(d,.000294));
	moon+=spark*band(d,.000384)*.741;
	color=mix(moon,color,smoothstep(-.017,.013,d));
	color+=band(d,.000172)*vec3(.721,.771,.916);
	float y=p.y+.099*p.x-.081*pow(abs(p.x),.51);
	color+=band(y,.0008)*sun*eclipse*band(d,.109);
	if(morning>.001) {
		// 闭眼后从遮食的内缘露出光球。把白炽的一瞬留给曝光，日轮本身保留晨昏和缕状暗面。
		float rim=smoothstep(-.178,.019,morning-r*.941);
		float disk=1.-smoothstep(-.022,.021,d);
		float depth=1.-normal;
		vec2 sphere=u*(1.+.514*depth);
		float plage=vapor(sphere*3.196+swirl*.198+relief*.727);
		float cell=vapor(sphere*16.71+plage*3.71);
		float filaments=1.-smoothstep(.004,.054,abs(plage+.227*cell-.521));
		float luminous=smoothstep(.232,.777,plage*.751+cell*.377);
		vec3 day=mix(vec3(.784,.337,.103),vec3(.987,.839,.624),luminous);
		day+=vec3(.119,.137,.147)*filaments+vec3(.068,.067,.071)*normal*normal;
		day*=1.-depth*vec3(.176,.314,.448);
		day+=vec3(.341,.459,.531)*band(d,.00059);
		color=mix(color,day,morning*rim*disk);
		color+=morning*(1.-disk)*band(d,.0023)*sun*streamers*.316;
	}
	color*=1.-.374*smoothstep(.718,1.,r);
	color+=sun*pulse*.24;
	ALBEDO=min(color,.812)+.187*(1.-exp(-max(color-.812,vec3(.0))*5.));
}
