shader_type canvas_item;
render_mode unshaded, blend_add;
uniform vec2 head;
uniform vec2 target;
uniform float light_strength = 0.0;
uniform vec4 bridge_rect = vec4(-2000.0,0.0,0.0,0.0);
uniform float wind_time;
varying vec2 world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,0.0,1.0)).xy;}
#include "res://scripts/adventure/midnight_city/heart/rain_lens.gdshaderinc"

// 机载白光在雨中散射。发射点来自机腹转台，束轴一直指向新闻机位追踪的真实交战点。
void fragment(){
	vec2 axis=target-head;
	float reach=max(length(axis),1.);
	vec2 ray=axis/reach;
	vec2 normal=vec2(-ray.y,ray.x);
	float range=dot(world-head,ray);
	float z=clamp(range/reach,.0,1.);
	float q=dot(world-head,normal);
	float radius=mix(2.7,73.,z);
	float across=q/radius;
	float roll=abs(across);
	vec2 d0=world-bridge_rect.xy;
	vec2 d1=bridge_rect.xy+bridge_rect.zw-world;
	float occluded=smoothstep(-4.,3.,min(min(d0.x,d1.x),min(d0.y,d1.y)));
	float lit=smoothstep(-.01,.042,z)*(1.-smoothstep(.87,1.,z));
	float fringe=1.-smoothstep(.79,1.14,roll);
	float body=exp(-across*across*1.94);
	float cone=fringe*.48+body*.52;
	float mist=billow(world*vec2(.008,.019)+vec2(-wind_time*.85,wind_time*.33));
	float stream=billow(vec2(across*3.23-wind_time*.86,z*15.+wind_time*1.11));
	// 流过四叶桨的水汽形成低对比明暗带。机身大半时间在取景框以外，光路仍有速度与方向。
	float blades=.5+.5*cos(z*27.+across*.86-wind_time*34.1);
	float swirl=mix(.75,1.21,mist)*(.67+.62*stream)*(.94+.097*blades);
	float ring=exp(-abs(roll-.844)*37.);
	float barrel=exp(-abs(roll-.38)*17.)*.33+.64*ring;
	float volume=(.43*cone+.14*body+.074*barrel)*lit*mix(1.56,.63,z)*swirl;
	float halo=exp(-3.87*roll)*.071*lit+1.07*exp(-abs(range)*.063-abs(q)*.112);
	// 穿入光锥的雨丝受到桨风，边缘先偏折再短促亮起。
	vec2 p=world;
	p.x+=smoothstep(.45,.92,z)*across*12.;
	float falling=rain_at(p,wind_time,vec2(.283,6.1),vec2(8.,83.),978.,.18);
	float other=rain_at(p,wind_time,vec2(.33,5.2),vec2(19.,127.),1340.,.14);
	float drops=lit*fringe*(falling*1.31+other*.79)*(.33+.91*mist);
	float vanes=exp(-abs(across+.26-.036*cos(wind_time*5.))*51.)*.124*stream*lit;
	vec3 air_color=vec3(.815,.929,1.)*(volume+halo+vanes);
	air_color+=vec3(.99,1.,1.)*drops;
	COLOR=vec4(air_color,light_strength*(1.-occluded*.91)*(1.-smoothstep(1.18,1.32,roll)));
}
