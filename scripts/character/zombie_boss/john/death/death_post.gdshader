shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform vec2 subject = vec2(.5);
uniform float clock = 0.;
// 蓄力轨道上真实的连续秒数以及来自世界的非对称引力。
uniform float charge_time = 0.;
uniform float feed = 0.;
// 最后一缕热量退到胸口后，钢桥和演员渐失暖色，高光针点保留。
uniform float pin_hold = 0.;
uniform float compression = 0.;
uniform float strike = 0.;
uniform float tear = 0.;
uniform float flash = 0.;
uniform float cinematic = 0.;
uniform float local_only = 0.;

float luminance(vec3 c) { return dot(c, vec3(.2126,.7152,.0722)); }
vec2 safe_uv(vec2 uv, vec2 px) { return clamp(uv,px*.5,vec2(1.)-px*.5); }

// 连续的烟流用插值噪声；胶片状的断层沿碎甲外抛方向整体平移。
float grain(vec2 p) {
	vec3 n=fract(vec3(p.xyx)*vec3(.1031,.1099,.0973));
	n+=dot(n,n.yzx+33.33);
	return fract((n.x+n.y)*n.z);
}
float soot(vec2 p) {
	vec2 tile=floor(p), f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(grain(tile),grain(tile+vec2(1.,0.)),f.x),
	           mix(grain(tile+vec2(0.,1.)),grain(tile+vec2(1.)),f.x),f.y);
}

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec2 uv = SCREEN_UV;
	vec2 aspect = vec2(px.y/px.x,1.);
	vec2 delta = (uv-subject)*aspect;
	vec2 axis = normalize(vec2(-1.,.18));
	vec2 normal = vec2(-axis.y,axis.x);
	float along = dot(delta,axis);
	float across = dot(delta,normal);
	float distance2 = dot(delta,delta);
	float local = exp(-distance2*19.);
	float mask = mix(1.,local,local_only);
	// 热带的外缘弯曲背景。演员面部和黑色炉心附近保持清晰稳定。
	float rim = exp(-pow((sqrt(distance2)-.29)/.16,2.));
	vec2 warp = uv + (delta*.052 + normal*.012*sin(along*15.))*rim*compression*mask/aspect;
	if (charge_time>0. && feed!=0.) {
		// 两道不对称的引力畸变剪过真实桥板和肩甲。中心没有固定边界，透明气浪从一侧被卷进去。
		vec2 q=delta*vec2(1.,1.28);
		float eddy=soot(q*5.+vec2(-charge_time*.18,charge_time*.086));
		float bend=exp(-dot(q,q)*9.)*(1.-exp(-dot(q,q)*165.));
		float sweep=sin(atan(q.y,q.x+.00001)*1.0+length(q)*12.-charge_time*1.17);
		vec2 curl=vec2(-q.y,q.x)*(.11+.11*sweep)+q*(.09+.14*eddy);
		warp-=curl*feed*bend*mask/aspect;
	}
	// 折射只随一侧锋面经过，每个像素最多一次撕开，余帧能重新看见实物甲片。
	float front = max(0.,clock-6.65)*2.9-.09;
	float edge = exp(-pow((along-front)/.15,2.));
	float sheet = exp(-abs(across)*6.);
	warp += axis*(.042*edge*sheet*tear*mask)/aspect;
	vec3 source = texture(scene_tex,safe_uv(warp,px)).rgb;
	vec3 color = source;
	if (tear>.001) {
		vec2 offset = axis/aspect*(.007*tear*sheet*edge*mask);
		color.r = texture(scene_tex,safe_uv(warp+offset,px)).r;
		color.b = texture(scene_tex,safe_uv(warp-offset,px)).b;
	}
	color *= 1.-compression*mask*(.43-.30*local);
	color += vec3(.052,.012,.088)*compression*rim*mask;
	if (pin_hold>0.) {
		float shade=pin_hold*mask*(.83-.61*exp(-distance2*37.));
		color=mix(color,vec3(luminance(color)) * vec3(.56,.50,.72),shade);
		color*=1.-.38*shade;
	}
	if (strike>.001) {
		float l = luminance(source);
		vec2 step_uv = 1.8*px;
		float dx = abs(l-luminance(texture(scene_tex,safe_uv(warp+vec2(step_uv.x,0.),px)).rgb));
		float dy = abs(l-luminance(texture(scene_tex,safe_uv(warp+vec2(0.,step_uv.y),px)).rgb));
		float engraving = smoothstep(.032,.18,dx+dy);
		float hot = smoothstep(.53,.87,l);
		vec3 plate = mix(vec3(.023,.009,.051),vec3(.35,.12,.49),smoothstep(.10,.44,l));
		plate = mix(plate,vec3(1.,.86,.58),max(engraving,hot));
		color = mix(color,plate,strike*mask);
	}
	float exposure = flash*mask*(.22+.77*sheet*exp(-abs(along-.18)*1.6));
	color = mix(color,vec3(1.,.956,.84),exposure);
	// 主击的半秒里出现大片过曝和不透光的断带。压力按真实爆心向外滚动，最后一股烟离开后显回桥面。
	float age=clock-6.65;
	if (age>=0. && age<1.05) {
		float blast=smoothstep(.008,.073,age)*(1.-smoothstep(.36,.92,age));
		float reach=mix(1.,exp(-distance2*8.),local_only);
		float gate=blast*reach;
		float radius=length(delta);
		vec2 ray=delta/max(.035,radius);
		// 扇面在引爆点汇成一个孔，近镜边缘被迅速拉长。破坏形态随波头扩张而改变。
		float yaw=dot(ray,normal);
		float phase=age*8.;
		vec2 carrier=vec2((radius-age*2.18)*4.8+along*1.5,
		                  yaw*4.7+across*5.+.82*sin(radius*9.-phase)+.29*sin(phase*1.8-along*5.));
		float plume=.64*soot(carrier)+.26*soot(carrier*2.33+vec2(4.,-age*2.1))+.10*soot(carrier*6.1);
		float shock=abs(along)*.69+abs(across)*1.18-age*2.65;
		float sheet_noise=soot(vec2(along*3.1-age*4.0,across*26.+plume));
		float white_phase=1.-smoothstep(.12,.32,age);
		float light=smoothstep(.24,.66,plume+.19*white_phase-.16*shock);
		float breach=exp(-pow((age-.255)/.083,2.));
		float coal=smoothstep(.47,.72,sheet_noise+.22*plume-.06*white_phase+.16*breach);
		float slice=floor((across+.018*plume)*25.);
		float direction=sign(along+.05);
		float jerk=(.085+.12*plume)*gate*direction*step(.32,grain(vec2(slice,3.)));
		vec2 fractured=safe_uv(warp+(axis*jerk+normal*(plume-.5)*.053*gate)/aspect,px);
		vec3 torn=texture(scene_tex,fractured).rgb;
		float etched=clamp(luminance(torn)*2.4,0.,1.);
		vec3 purple=mix(vec3(.028,.003,.059),vec3(.54,.026,.80),smoothstep(.20,.67,etched+.28*plume));
		vec3 fire=mix(vec3(.68,.22,.95),vec3(1.,.975,.82),smoothstep(.22,.62,light+.24*etched));
		vec3 burned=mix(purple,fire,smoothstep(.22,.63,light+.22*white_phase));
		vec3 cinder=mix(vec3(.006,.003,.015),vec3(.12,.016,.20),pow(etched,2.));
		burned=mix(burned,cinder,coal*.97);
		float rimheat=exp(-abs(plume+.10*white_phase-.52)*27.)*(1.-coal);
		vec2 blow_uv=vec2(radius*22.-age*30.,yaw*48.+across*18.);
		float dust=soot(blow_uv)*.58+soot(blow_uv*3.65)*.42;
		float swarf=smoothstep(.58,.79,dust)*smoothstep(.10,.43,abs(yaw)+radius*.3);
		float hotedge=length(torn-texture(scene_tex,safe_uv(fractured+px*vec2(2.,1.),px)).rgb);
		float pits=smoothstep(.47,.72,dust)*(.40+.60*coal);
		burned*=1.-.47*pits*(1.-.58*white_phase);
		burned=mix(burned,vec3(.027,.010,.046),swarf*.70);
		burned+=vec3(.46,.23,.045)*rimheat+vec3(.39,.12,.53)*clamp(hotedge,0.,1.)*(.32+coal);
		// 炉心放出的第一次曝光保留白场，后一道炭黑遮片滚过去时仍可瞥见装甲断缘。
		float burn=exp(-pow((age-.096)/.038,2.))*(.81+.19*sheet);
		burned=mix(burned,vec3(1.,.985,.935),burn*.86);
		color=mix(color,burned,clamp(gate*(.88+.22*white_phase),0.,1.));
	}
	float bar = .057*cinematic;
	float matte = smoothstep(bar-px.y,bar+px.y,min(uv.y,1.-uv.y));
	COLOR=vec4(mix(vec3(.008,.004,.012),color,bar>.001 ? matte : 1.),1.);
}
