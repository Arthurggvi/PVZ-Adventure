// 同一套面部坐标用于甲板上的真人和直播近景。眉骨、眼睑与水痕都固定在颅骨坐标内。
float bead_seed(float n) {
	return fract(sin(n*17.39+55.08)*4613.297);
}

// 两只镜片和虹膜的灯光锚点，以新原画的像素坐标计。近侧写入 zw。
vec4 duke_optics(bool wet) {
	return wet ? vec4(232., 548., 414., 526.) : vec4(178., 545., 415., 529.);
}

bool duke_near_eye(vec2 local, vec4 optics) {
	return distance(local, optics.zw) < distance(local, optics.xy);
}

vec2 duke_eye_offset(vec2 local, vec4 optics) {
	return local - (duke_near_eye(local, optics) ? optics.zw : optics.xy);
}

// 材质左边是近处路面的冷反光，右边接远处楼群的红光。
vec3 duke_skin(vec3 rgb, vec2 local, float tick, float wet, float blink, float strike) {
	vec2 p=local/888.;
	if (p.x<.04 || p.x>.955 || p.y<.06 || p.y>.941) {
		return rgb;
	}
	vec4 optics = duke_optics(wet > .5);
	bool near_eye = duke_near_eye(local, optics);
	vec2 socket = duke_eye_offset(local, optics) / 888.;
	socket.y += socket.x * mix(.06, .12, wet);
	if(wet<.5) {
		float band=abs(socket.y);
		float spec=fract(1.7*socket.x+socket.y+tick*.47+p.x);
		float flicker=smoothstep(.68,1.,cos(tick*2.9));
		float lenses=1.-smoothstep(.76,1.,length(socket/(near_eye ? vec2(.092,.078) : vec2(.075,.070))));
		rgb+=vec3(.57,.87,1.)*(1.-smoothstep(.003,.073,abs(spec-.55)))*lenses*(.22+.28*strike);
		rgb+=vec3(.9,.14,.04)*lenses*flicker*(1.-smoothstep(.0,.013,band));
	} else {
		// 仅沿各自的虹膜提亮，露出及合眼的节奏跟着揭面镜头。
		float open_eye=smoothstep(.09,.93,blink);
		float width=near_eye ? .071 : .049;
		float lid=length(socket/vec2(width,.029));
		float pupil=length(socket/vec2(near_eye ? .032 : .026,.031));
		float strip=1.-smoothstep(.001,.005,abs(socket.x-.007*cos(tick*3.91)-.005));
		float glass=1.-smoothstep(.73,1.,lid);
		float iris=1.-smoothstep(.63,1.06,pupil);
		float ring=exp(-abs(pupil-.84)*7.)*glass;
		float catchlight=1.-smoothstep(.001,.006,length(socket-vec2(-.004,-.004)));
		float lid_shadow=(1.-smoothstep(.69,1.61,lid))*(1.-open_eye);
		rgb=mix(rgb,vec3(.016,.024,.038),lid_shadow);
		rgb+=vec3(.013,.13,.34)*exp(-.97*lid)*open_eye;
		vec3 blue=vec3(.025,.29,.84)*iris+vec3(.12,.71,.99)*ring+vec3(.72,.96,1.)*catchlight;
		vec3 glint=vec3(.14,.69,.98)*strip*(.36+strike*.49);
		rgb+=open_eye*glass*(.21*blue+glint*.31+vec3(.0,.034,.075));
	}
	// 揭面原画已带有雨滴，只叠少量移动的水光。
	vec2 q=p;
	q.x+=.017*cos(q.y*9.+3.*q.x)+q.y*.045;
	float slot=floor(q.x*16.);
	float z=bead_seed(slot+8.);
	float slide=fract(tick*(.44+z*.82)+bead_seed(slot));
	float dy=q.y-.17-slide*.93;
	float dx=(fract(q.x*16.)-.24-.5*z)/16.;
	float drop=length(vec2(dx*1.6,dy));
	float trail=smoothstep(-.19,.0,dy)*(1.-smoothstep(-.006,.003,dy));
	float shine=(1.-smoothstep(.0003,.0021,abs(dx+.0016)))*trail;
	float shade=(1.-smoothstep(.0009,.0045,abs(dx-.0019)))*trail;
	float edge=(1.-smoothstep(.0007,.0033,abs(drop-.008)));
	float tiny=1.-smoothstep(.001,.0041,length(vec2(dx+.002,dy+.004)));
	float water=mix(.049,.16,wet)*smoothstep(.0,.12,slide)*(1.-smoothstep(.75,.96,slide));
	rgb=rgb*(1.-.37*water*shade)+water*vec3(.56,.79,1.)*(.51*shine+.67*edge+tiny);
	return rgb;
}
