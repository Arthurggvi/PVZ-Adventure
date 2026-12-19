shader_type canvas_item;
render_mode unshaded;
#include "rain_lens.gdshaderinc"

// 返送屏在车上随脚点运动。中间一面圆弧，左右各有两条可以独立伸出的电视条屏。
uniform int scene;
uniform float t;
uniform float clock;
uniform float strength;
uniform float kick;
uniform vec2 focus;
uniform float reduced;
uniform sampler2D live : filter_linear,repeat_disable;
uniform sampler2D portrait : filter_linear,repeat_disable;
uniform bool has_video;

const vec3 GOLD=vec3(1.,.599,.237);
const vec3 CHAMPAGNE=vec3(1.,.885,.65);
const vec3 RED=vec3(.89,.026,.11);
const vec3 COLD=vec3(.44,.813,1.);

float line(float r,float w){
	return 1.-smoothstep(max(.0,w-.13),w+.13,abs(r));
}
float falloff(float r,float w){
	return exp(-abs(r)/w);
}

float box(vec2 p,vec2 radius){
	vec2 e=abs(p)-radius;
	return min(max(e.x,e.y),0.)+length(max(e,vec2(0.)));
}

// 首次升起，旋转的香槟金光扇和音响背墙交替张开，反光分成独立的金属薄片。
vec3 overture(vec2 p){
	vec2 q=p-vec2(-3.,-89.);
	float r=length(q);
	float angle=atan(q.x,q.y+.001);
	float blade=abs(q.x)+q.y*.67;
	float v=abs(blade-65.-10.*sin(t*2.1));
	float fluting=line(mod(blade,4.6)-2.3,.15);
	float wheel=r-72.-4.*sin(t*2.19);
	vec3 col=vec3(.016,.019,.041)+vec3(.116,.047,.021)*falloff(r,64.);
	col+=GOLD*.25*fluting*smoothstep(29.,59.,blade);
	col+=CHAMPAGNE*(.51*line(v-5.,.32)+.29*line(v-9.,.17)+.17*falloff(v-5.,3.));
	col+=GOLD*(.84*line(wheel,.38)+.32*line(wheel-2.4,.21)+.17*falloff(wheel,2.));
	col+=GOLD*line(abs(wheel)-9.,.39)*step(.22,cos(angle*23.+clock*.7))*.43;
	float ribs=pow(max(0.,cos(angle*26.+sin(clock*1.6)*.9)),11.);
	col+=CHAMPAGNE*(.1+.08*kick)*ribs*smoothstep(26.,41.,r)*falloff(wheel,62.);
	col+=GOLD*falloff(r,51.)*(.29+.51*kick);
	float cone=0.;
	for(int i=0;i<6;i++){
		float side=i<3?-1.:1.;
		float id=mod(float(i),3.);
		float spread=28.+31.*id+47.*sin(t*1.72-.32*id);
		cone+=shaft(p,vec2(side*(18.+27.*id),-8.),vec2(side*spread,-195.),28.);
	}
	col+=CHAMPAGNE*cone*(.2+.13*kick+.19*billow(p*.04-clock*.1));
	col+=vec3(.056,.106,.193)*falloff(q.y+40.,17.);
	return col;
}

// 升空时屏幕从冷白转为绯红，巨型 V 形斜拉梁与发光日轮锁定帽檐。
vec3 crown(vec2 p){
	float lift=smoothstep(1.92,2.81,t);
	float heat=smoothstep(3.26,4.14,t);
	vec2 q=p-vec2(0.,-84.);
	float x=abs(q.x);
	float distance_to_v=q.y+x*.94-31.-34.*(1.-lift);
	float tri=max(abs(distance_to_v)-7.,x-74.);
	float shadow=min(abs(mod(q.x+q.y+4.*clock,32.)-16.),abs(mod(q.x-q.y-4.*clock,32.)-16.));
	float fog=billow(p*vec2(.023,.047)-vec2(.44,.19)*clock);
	float back=falloff(length(q*.9),125.);
	vec3 rgb=mix(vec3(.09,.005,.064),vec3(.54,.014,.109),1.-smoothstep(-160.,-25.,p.y));
	rgb+=RED*(.18*back+.043*fog);
	rgb*=.94+.06*cos(q.x*5.22);
	rgb+=vec3(1.,.32,.38)*.13*line(shadow,.28)*(1.-smoothstep(-172.,-61.,p.y));
	float upper=step(-172.,p.y)*line(distance_to_v+19.,3.3)*smoothstep(22.,29.,x)*(1.-smoothstep(57.,61.,x));
	rgb+=mix(RED,vec3(1.,.35,.41),heat)*(.56*line(tri,1.62)+.49*(1.-smoothstep(-.21,.21,tri))+.55*upper);
	rgb+=vec3(1.,.27,.29)*.27*falloff(tri,3.7);
	float beam=x+q.y*.278-104.;
	float cable=x-q.y*.416-128.;
	rgb+=RED*.36*line(mod(beam,6.4)-3.2,.27)*smoothstep(-42.,18.,beam);
	rgb=mix(rgb,vec3(.114,.005,.041),.74*line(cable,5.8));
	rgb+=RED*(line(abs(cable)-5.8,.32)+.52*falloff(cable-5.8,4.3));
	vec2 sun=p-(focus+vec2(4.6,-8.));
	float circle=length(sun);
	float radius=mix(45.,25.+1.1*sin(clock*4.),lift);
	rgb+=vec3(.89,.035,.062)*falloff(circle,radius*2.36)*.58;
	rgb+=vec3(1.,.47,.52)*(.86*falloff(circle-radius,.89)+.58*falloff(circle-radius,2.4));
	rgb=mix(rgb,vec3(1.,.15,.164)+vec3(.06,.56,.52)*smoothstep(.66,1.,circle/radius),1.-smoothstep(radius-.22,radius+.1,circle));
	rgb+=vec3(1.,.5,.5)*line(circle-radius-4.-13.*heat,.24)*(.24+.46*heat);
	rgb+=vec3(1.,.52,.45)*falloff(sun.y,.61)*.67*falloff(sun.x,61.);
	return mix(vec3(.997,.973,.94),rgb,smoothstep(1.67,2.4,t));
}

// 两翼的弧形电视。常态是战场，近景是同棚实时返送。
vec3 broadcast(vec2 uv,vec2 p,vec3 metal){
	vec2 st=uv;
	if(p.x>0.) st.x=1.-st.x;
	vec2 image=(st-.5)*vec2(.41,.58)+vec2(.471,.244);
	image.y+=.034*image.x;
	vec3 back=vec3(.016,.027,.052);
	vec4 quote=texture(portrait,clamp(image,.0,1.));
	vec3 close=quote.rgb+back*(1.-quote.a);
	vec2 feed_uv=vec2(.32+st.x*.35,st.y*.78+.11);
	vec3 actual=has_video?texture(live,feed_uv).rgb:close;
	vec3 show=p.x<0.?close:mix(actual,vec3(dot(actual,vec3(.29,.6,.11)))*metal,.37);
	if(scene==2) show=mix(show*.33*RED,vec3(.89),1.-smoothstep(1.47,2.04,t));
	show*=.84+.16*cos(p.y*5.9);
	show+=metal*.11*falloff(uv.x-.43*sin(t+.7)-.4,.073);
	return show;
}

void fragment(){
	vec2 p=UV*vec2(608.,296.)-vec2(304.,251.);
	float x=abs(p.x);
	float a=strength;
	vec3 hue=scene==2?RED:(scene==1?GOLD:COLD);
	float near_fold=smoothstep(.08,.94,a);
	vec2 q=vec2(x,p.y-.00057*p.x*p.x);
	float opening=1.-near_fold;
	float keel=q.x-37.-108.*near_fold;
	float middle=box(q-vec2(0.,-102.+193.*opening),vec2(145.,92.));
	float top_edge=middle;
	float links=abs(abs(q.x)-120.)+q.y*.11;
	float interrupt=step(1.76,abs(mod(x-16.,65.)-32.5));
	vec3 rgb=vec3(0.);
	float alpha=.0;
	if(middle<4. && q.y<-8.){
		vec2 surface=q-vec2(0.,193.*opening);
		surface.x=p.x;
		vec3 show;
		if(scene==2){
			show=crown(surface);
		}else{
			show=overture(surface);
		}
		float seamed=(1.-interrupt)*.8;
		rgb=mix(show,vec3(.018,.019,.038),seamed);
		rgb+=hue*(line(abs(middle)-.85,.34)*.8+.41*falloff(middle,1.2));
		rgb*=1.-.48*opening;
		alpha=(1.-smoothstep(1.3,2.35,middle))*(1.-smoothstep(-10.,-8.,q.y))*(.93-.25*opening);
	}
	float panel_x=202.-56.*opening;
	vec2 pos=vec2(x-panel_x,p.y+123.-142.*opening-.26*(x-panel_x));
	vec2 size=vec2(41.,64.);
	float frame=box(pos,size);
	if(frame<6.  && p.y<-11.){
		vec2 uv=.5+pos/(2.*size);
		if(p.x<0.)uv.x=1.-uv.x;
		vec3 led=broadcast(uv,p,hue);
		vec3 side=mix(led,vec3(.033,.042,.066),smoothstep(-.22,.0,frame));
		side+=hue*(.7*line(frame,.37)+.2*line(frame-1.26,.28)+.16*falloff(frame,1.72));
		float glass=(1.-smoothstep(2.44,3.,frame))*a;
		rgb=mix(rgb,side,glass);
		alpha=max(alpha,glass*.95);
	}
	float truss=abs(keel-.24*q.y);
	float tube=(1.-smoothstep(2.1,2.41,truss));
	float metal=step(-189.+137.*opening,q.y)*(1.-step(-4.,q.y))*tube;
	rgb=mix(rgb,vec3(.024,.009,.016)+hue*.36*falloff(truss-.61,.22),metal);
	alpha=max(alpha,metal);
	// 收束的台口延伸到脚下，黑钢折边中只亮少数的一线灯。
	float Y=p.y;
	float clip=x-79.*near_fold-.32*max(0.,Y);
	if(clip<12. && Y>-9. && Y<29.){
		float wet=billow(vec2(p.x*.181,Y*2.7)+vec2(-clock*.34,clock*.35));
		vec3 iron=vec3(.009,.008,.018)+hue*.017;
		float top=1.-smoothstep(1.8,2.,Y);
		iron+=hue*top*(.064+.43*wet)*falloff(x,52.);
		iron+=hue*(.71*line(Y+6.,.34)+.26*falloff(Y+6.,1.9));
		iron+=hue*(line(clip-7.,.68)*.51+line(Y-13.,.37)*.26);
		iron+=COLD*(line(Y-4.,.51)+.35*falloff(Y-4.,1.5))*(1.-smoothstep(49.,63.,x));
		iron+=hue*line(clip,.65)*.59;
		float thick=(1.-smoothstep(8.,9.,clip))*smoothstep(-9.,-8.,Y)*(1.-smoothstep(17.,22.,Y));
		rgb=mix(rgb,iron,thick);
		alpha=max(alpha,thick);
	}
	float flecks=rain_at(p,clock,vec2(.19,4.),vec2(5.,37.),235.,.136);
	float sheen=.22+.39*falloff(frame,13.)+.42*falloff(top_edge,12.);
	rgb+=COLD*flecks*sheen*.37;
	COLOR=vec4(rgb*(1.-.21*reduced),alpha*smoothstep(.0,.67,a));
}
