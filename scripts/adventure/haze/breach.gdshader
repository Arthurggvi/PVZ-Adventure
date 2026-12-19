// 以扳机处和地面阀门为原点，在随风移动的局部密度场内积累燃油、卷吸的烟和余火。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;
uniform sampler3D vapour : repeat_enable, filter_linear;
uniform float clock;
uniform float light;
uniform bool thin;
#include "res://scripts/adventure/haze/lantern.gdshaderinc"
varying vec4 data;
varying vec2 pos;

void vertex(){
	pos=vec2(.5-VERTEX.x,VERTEX.y);
	data=INSTANCE_CUSTOM;
}
void fragment(){
	float seed=data.y*47.38;
	float age=data.z;
	float dx=pos.x;
	float y=pos.y;
	float mask=1.-smoothstep(.398,.498,abs(y));
	float weight=data.w*mask;
	if(weight<.01)discard;
	vec3 rgb=vec3(.0);
	float opacity=.0;
	if(data.x<.5){
		// 液流的末端卷起，压实的亮芯在枪口更窄。推进、旋涡和暗烟使用不同的时间尺度。
		float t=clock*1.93+seed;
		float mixin=smoothstep(.0,.58,dx);
		float x=dx*1.089;
		y-=(.218*x*x-.107*x)+(.027*sin(10.*x-5.1*t)+.039*sin(17.*x-4.2*t))*x;
		float radius=.023+.248*pow(x,.84);
		float v=y/radius;
		vec3 uv=vec3(2.47*x-t,.69*v+.127*t,seed+.32*t);
		float noise=texture(vapour,uv*.41).r-.5;
		float curls=texture(vapour,uv*.93+noise*.683).r-.5;
		float grit=texture(vapour,uv*2.68+curls*.443).r-.5;
		float end=1.-smoothstep(.791,1.076,x-.35*noise-.32*curls);
		end*=1.-smoothstep(.893,.995,dx);
		if(end<.005)discard;
		float core=.0;
		float ash=.0;
		int samples=thin?4:7;
		for(int j=0;j<7;j++){
			if(j>=samples)break;
			float z=(float(j)+.5)/float(samples)*2.-1.;
			vec3 p=uv+vec3(noise*.657,curls*.671+z*.076,z*.434);
			float a=texture(vapour,p*1.61).r;
			float b=texture(vapour,p*3.46+.51*a).r;
			float w=(noise*.89+curls*.57+grit*.311+.68*(a-.5)+.38*(b-.5))*mixin;
			float fluid=1.-abs(v+.813*w)-z*z*.671+w*.742+.328*grit;
			float d=clamp((fluid+.111)*2.,.0,1.)*end;
			float absorb=(1.-opacity)*(1.-exp(-d*7.53/float(samples)));
			float hot=fluid+.342-.49*dx+.394*curls+.268*(a-.52);
			core+=max(.0,hot)*absorb;
			ash+=absorb*(a*.7+b*.3);
			opacity+=absorb;
		}
		float heat=clamp(core/max(.01,opacity),.0,1.);
		float soot=ash/max(.01,opacity);
		rgb=mix(vec3(.131,.089,.066)*(.43+soot),vec3(.82,.158,.012),smoothstep(.05,.26,heat));
		rgb=mix(rgb,vec3(1.76,.673,.091),smoothstep(.253,.588,heat));
		rgb=mix(rgb,vec3(2.03,1.69,.857),smoothstep(.47,.89,heat));
		rgb+=vec3(.288,.531,.842)*exp(-15.*dx);
		opacity*=smoothstep(.0,.013,dx)*weight;
	}else{
		// 烟罐先急喷后沉降，烟底沿泥水流动，朝风向的一边更低。
		float x=(.481-dx)*2.;
		float h=y+.301;
		float phase=age*.34+seed;
		float a0=texture(vapour,vec3(x*.76+phase,.7*h-.53*age,seed)).r-.5;
		// 只让烟罐的毒雾退离灯心。喷火兵的燃油与火舌仍可穿过光圈。
		weight*=1.-lantern_light(SCREEN_UV*vec2(1066.,600.),a0).x;
		if(weight<.008)discard;
		vec3 f=vec3(x*1.384+phase,.96*h-.361*age,seed+age*.184)+.21*a0;
		float rise=smoothstep(.0,.45,age);
		float b0=texture(vapour,f*1.84+a0*.773).r-.5;
		float peak=exp(-age*2.751);
		h-=.18*a0+.084*b0;
		float foot=smoothstep(-.162,.052,h)*rise;
		float body=1.-length(vec2(x+.11*age-.217*a0,(h-.123)*1.71));
		float vent=exp(-abs(x+.182*h+.024*sin(28.*age))*18.)*peak;
		float cloud=clamp(body+.737*a0+.417*b0,.0,1.)*foot+vent;
		int samples=thin?3:5;
		for(int i=0;i<5;i++){
			if(i>=samples)break;
			float z=float(i)/float(samples)-.5;
			vec3 p=f+vec3(.21*b0,a0*.363,z*.51);
			float a=texture(vapour,p).r;
			float b=texture(vapour,p*3.42+.31*a).r;
			float curl=(a-.5)+.448*(b-.5);
			float d=max(.0,cloud+.83*curl-z*z*2.)*max(foot,vent);
			float share=(1.-opacity)*(1.-exp(-d*3.74/float(samples)));
			vec3 tint=mix(vec3(.113,.124,.058),vec3(.461,.478,.196),clamp(.35+1.064*curl+h*.811+light*.33,.0,1.));
			rgb+=mix(tint,vec3(.897,.74,.327),vent*.71)*share;
			opacity+=share;
		}
		rgb/=max(.01,opacity);
		opacity*=weight*(1.-smoothstep(.68,1.,abs(x)))*(1.-smoothstep(.31,.486,y));
	}
	if(opacity<.008)discard;
	ALBEDO=rgb;
	ALPHA=clamp(opacity,.0,1.);
}
