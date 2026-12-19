shader_type canvas_item;
render_mode unshaded, blend_add;
#include "rain_lens.gdshaderinc"

uniform int scene;
uniform float t;
uniform float clock;
uniform float strength;
uniform float kick;
uniform vec2 focus;
uniform float reduced;

// 贴近演员的雨点在幕墙前亮起。末灯只存在于他的脚点上，最后一次心搏后从两侧合拢。
void fragment(){
	vec2 p=UV*vec2(608.,296.)-vec2(304.,251.);
	vec2 q=p-focus;
	float shutter=1.-smoothstep(4.,4.16,t);
	float lit=scene==3?shutter:(scene==2?smoothstep(.1,.6,t)*(1.-smoothstep(5.93,7.,t)):strength);
	float hit=abs(p.y);
	float x=p.x;
	float end=scene==3?smoothstep(2.98,3.49,t):0.;
	float mist=billow(p*vec2(.024,.081)-vec2(clock*.62,clock*.29));
	float down=rain_at(p,clock,vec2(.216,-1.52),vec2(7.,39.),215.,.139);
	float near=rain_at(p,clock,vec2(.27,2.),vec2(13.,66.),266.,.138);
	float spray=rain_at(vec2(p.x,-p.y),clock,vec2(.67,4.),vec2(2.,13.),112.,.094);
	vec3 cool=vec3(.56,.84,1.);
	vec3 rgb=cool*((.32*near+.19*down)*(.47+mist*.81)+.37*spray*exp(-hit*.23-abs(x)/66.));
	rgb+=cool*mist*exp(-hit*.14-abs(x)/62.)*.29;
	if(scene==1){
		vec3 gold=vec3(1.,.72,.46);
		float scroll=abs(p.x+p.y*.26-34.+179.*(t-3.38));
		rgb+=gold*(.38*exp(-abs(q.y)/.52-abs(q.x)/28.)+.18*exp(-length(q)/56.));
		rgb+=gold*(.57*exp(-scroll*1.34)+.13*exp(-scroll*.067))*smoothstep(2.26,2.88,t);
	}else if(scene==2){
		float final=smoothstep(3.62,4.16,t)*(1.-smoothstep(4.24,4.55,t));
		float column=exp(-abs(q.x)/(2.+18.*final));
		rgb+=vec3(.76,.92,1.)*(.55*column+1.72*exp(-abs(q.y)/1.12)+.75*exp(-length(q)/38.))*final;
		float reveal=smoothstep(4.42,4.94,t)*(1.-smoothstep(5.65,6.21,t));
		vec2 close=p-focus;
		float veils=rain_at(close+focus*.71,clock,vec2(.23,-3.74),vec2(5.,36.),238.,.131);
		rgb+=cool*(near*.15+veils*.41*reveal*(.17+.83*smoothstep(13.,49.,abs(close.x))));
	}else{
		float w=mix(36.,5.,smoothstep(3.78,4.16,t));
		float beam=exp(-abs(x+p.y*.104)/w);
		float strings=.72+.21*sin(x*.47+clock*.81)+.14*cos(x*1.1-clock*1.36);
		float falling=rain_at(p,clock,vec2(.191,-.34),vec2(3.,37.),365.,.18);
		rgb+=cool*beam*(.15+.28*mist+falling*.71)*strings*end;
		rgb+=cool*end*.66*exp(-hit/2.9-abs(x)/(1.77*w));
		float puddle=exp(-abs(p.y-3.)*.088-abs(x)*.022);
		float run=billow(p*vec2(.068,.67)-vec2(clock*1.53,clock*1.73));
		float ping=rain_at(p,clock,vec2(.215,-.51),vec2(5.,27.),291.,.219);
		float glisten=exp(-abs(x+p.y*.099)*.026);
		rgb+=cool*puddle*(.14+.26*end)*smoothstep(.28,.86,run);
		rgb+=cool*glisten*ping*(.21+.4*mist);
		float touch=smoothstep(1.32,1.43,t)*(1.-smoothstep(1.43,1.92,t));
		float d=length((p-vec2(4.,-2.))*vec2(1.,2.74));
		rgb+=cool*exp(-abs(d-68.*(t-1.38))*1.66)*touch*.81;
		rgb+=cool*spray*exp(-hit*.24-abs(x)/23.)*touch*2.;
	}
	float borders=(1.-smoothstep(114.,211.,abs(x)))*smoothstep(-251.,-182.,p.y)*(1.-smoothstep(17.,44.,p.y));
	COLOR=vec4(rgb,lit*borders*(1.-.48*reduced));
}
