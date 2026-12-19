shader_type canvas_item;
render_mode unshaded,blend_add;
#include "beam_optics.gdshaderinc"

void fragment(){
	vec3 floor_m=on_plane(eye_ray);
	vec3 path=floor_m-emitter_m;
	float z=dot(path,axis_m);
	vec3 radial=path-z*axis_m;
	float radius=max(.01,PUPIL+slope*z);
	float u=length(radial)/radius;
	float t=light.z;
	float hit=light.w;
	float kind=mark.w;
	vec2 d=(at-track.zw)/max(1.,light.x);
	vec2 p=(floor_m.xz-focus_m.xz)/focus_m.w;
	float cutoff=(1.-smoothstep(1.91,2.6,abs(d.x)))*(1.-smoothstep(1.52,1.74,-d.y))*(1.-smoothstep(1.88,2.32,d.y));
	float chop=billow(floor_m.xz*vec2(2.48,16.8)+vec2(t*1.07,-t*1.44));
	float oil=billow(floor_m.xz*vec2(.83,2.24)-vec2(t*.29,-t*.55));
	float broken=smoothstep(.41,.82,chop+.31*oil);
	float limit=u+.047*(chop-.5);
	float spot=1.-smoothstep(.71,1.075,limit);
	float spill=exp(-1.38*u*u);
	float rim=glow(limit-.904,.062);
	vec3 dye=hue.rgb;
	vec3 hot=mix(dye,vec3(1.),.63);
	// 镜面高光沿入射方向和观察方向的角平分线延伸。粗糙水膜把倒影打散成长度不同的横纹。
	vec2 reflected=normalize(vec2(axis_m.x,axis_m.z)+vec2(-eye_ray.x,-eye_ray.z)+vec2(.0001));
	vec2 q=vec2(dot(p,vec2(reflected.y,-reflected.x)),dot(p,reflected));
	float highlight=glow(q.x+(chop-.5)*.29,.12+.38*oil)*glow(q.y-.36,1.24);
	highlight*=smoothstep(-.77,.44,q.y)*broken;
	float sheet=(.23+.67*chop+.46*oil);
	float incidence=sqrt(clamp(-axis_m.y,.07,1.));
	vec3 pool=dye*(.172*spot+.18*spill+.19*broken*rim)*sheet*incidence;
	pool+=hot*(.39*highlight+.11*spill*broken)+dye*(.25+.27*hit)*highlight;
	pool+=hot*hit*.17*spill*sheet;
	if(kind==0.){
		// 只为可铲掉的紫灯留下随倒数缩短的焦边，和实光的斜切轮廓重合。
		float phase=fract(atan(p.y,p.x+.0001)/TAU+.25);
		pool+=hot*step(phase,mark.x)*glow(u-.95,.038)*(.46+.34*mark.z);
		pool+=vec3(.86,.094,.3)*mark.z*spill*(.25+.12*sin(pulse.z*16.));
	}else if(kind==1.){
		pool+=hot*.41*glow(p.x,.23)*spot*sheet;
	}else if(kind==2.){
		pool+=dye*hit*(.32*spot+.31*highlight);
	}else if(kind==3.){
		pool+=vec3(.15,.6,1.)*.53*glow(limit-hit,.09)*sheet;
	}
	if(pulse.w<.5){
		vec2 cell=floor_m.xz*1.71;
		float seed=grain(floor(cell));
		float f=fract(t*(1.82+seed)+seed*17.);
		float ring=length(fract(cell)-.28-.44*vec2(fract(13.1*seed),fract(seed*5.91)));
		float splash=glow(ring-f*.34,.029)*(1.-f);
		pool+=hot*splash*(spot*.74+spill*.55);
	}
	float energy=kind<-.5?.73:1.;
	float peak=max(pool.r,max(pool.g,pool.b))*light.y;
	pool/=1.+1.14*max(.0,peak-.46);
	COLOR=vec4(pool,energy*light.y*cutoff*smoothstep(.0,.16,z));
}
