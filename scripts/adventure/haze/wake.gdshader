// 弹体后方的一条空间截面。热尾在高速下只剩短亮线，卷起的黑烟按经过该位置的时间横移破碎。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec4 flare;
uniform float raid;
varying vec2 along;
varying flat vec4 flight;
varying float depth;
void vertex(){
	flight=INSTANCE_CUSTOM;
	along=vec2(VERTEX.x*2.,VERTEX.y+.5);
	depth=length(CAMERA_POSITION_WORLD-(MODEL_MATRIX*vec4(VERTEX,1.)).xyz);
}
void fragment(){
	float u=along.x;
	float v=along.y;
	float key=flight.y;
	float post=max(.0,-flight.x);
	float age=post+v*flight.z;
	float bright=flight.w;
	float width=max(.016,fwidth(u)*.49);
	// 噪声随世界坐标向后推进，弹头离开后，原处烟丝自行消散。
	float slice=v*flight.z+max(.0,flight.x);
	vec2 f=vec2(.16*u+key,.91*slice+key*.77);
	float a=texture(grain,f+vec2(-age*.211,age*.061)).r-.5;
	float b=texture(grain,f*2.43+a*.131+vec2(-.23*age,.11*age)).r-.5;
	float c=texture(grain,f*5.57+vec2(.11*b,-.27*a)).r-.5;
	float fog=.67*a+.47*b+.28*c;
	float roll=.366*sin(key*261.2+age*3.19);
	float grow=1.-exp(-age*3.36);
	float x=u-(roll+.74*a+.43*b)*grow;
	float r=.039+grow*.328;
	float shell=abs(x)/max(width,r)+.74*fog;
	float smoke=(1.-smoothstep(.18,1.31,shell))*(.67+.688*fog);
	smoke*=smoothstep(.01,.072,age)*(1.-smoothstep(.13,1.11,age));
	smoke*=1.-smoothstep(.72,1.,abs(u));
	float dark=clamp(.39-.34*a+.48*abs(b)+.21*shell,.0,1.);
	vec3 soot=mix(vec3(.027,.029,.034),vec3(.198,.234,.251),dark);
	soot+=vec3(.39,.394,.354)*flare.w*(.62+.38*dark);
	soot+=vec3(.283,.123,.041)*raid*(.36+.24*shell);
	soot=mix(soot,vec3(.211,.248,.286)+flare.w*vec3(.32,.357,.341),smoothstep(41.,151.,depth)*.69);
	float fine=abs(u-.42*fog*grow);
	float flare_width=max(.008,.038+.109*fog)*exp(-v*3.3);
	float line=1.-smoothstep(.001,flare_width+width,fine);
	float taper=1.-smoothstep(.022,.147+.186*fract(key*8.48),age);
	float spark=smoothstep(.01,.33,fog+.48*c)*exp(-abs(x)*13.)*exp(-age*5.43);
	float core=line*taper*smoothstep(.0,.019,v+.008)*clamp(.707+1.284*fog+.73*c,.136,1.21);
	float veil=exp(-abs(u)*5.73-age*10.1);
	float flame=bright*(.47+1.6*max(.0,.86-age*3.17))*(1.-smoothstep(.0,.087,post));
	float lit=flame*(core+.758*spark+.346*veil);
	vec3 heat=mix(vec3(1.51,.271,.027),vec3(1.64,1.27,.673),smoothstep(.11,.93,lit));
	float opacity=clamp(smoke*.82+.76*lit,.0,.988);
	opacity*=(1.-smoothstep(.56,.996,v))*smoothstep(.0,.016,v);
	opacity*=1.-smoothstep(1.06,1.34,flight.x);
	heat*=vec3(.71,.45,.31)+vec3(.51,.58,.88)*smoothstep(.06,.747,lit);
	ALBEDO=mix(soot,heat,smoothstep(.012,.611,lit));
	ALPHA=opacity;
}
