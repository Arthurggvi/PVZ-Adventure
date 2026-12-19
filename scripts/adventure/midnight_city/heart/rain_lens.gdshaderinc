// 对近、中、远三个焦平面分别投射雨丝。落速、视差、曝光时间与受光区域均由镜头决定。
float grain(vec2 p) {
	vec3 d=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	d+=dot(d,d.yzx+33.33);
	return fract((d.x+d.y)*d.z);
}

float billow(vec2 p) {
	vec2 cell=floor(p);
	vec2 w=fract(p);
	w=w*w*(3.-2.*w);
	return mix(mix(grain(cell),grain(cell+vec2(1.,0.)),w.x),
		mix(grain(cell+vec2(0.,1.)),grain(cell+vec2(1.)),w.x),w.y);
}

float rain_at(vec2 p, float t, vec2 dir, vec2 pitch, float speed, float shutter) {
	p.x-=p.y*dir.x+t*dir.y;
	p.y-=t*speed;
	p/=pitch;
	vec2 k=floor(p);
	vec2 f=fract(p);
	float r=grain(k);
	float len=shutter*(.42+.58*fract(39.*r));
	float slit=abs(f.x-.08-.84*r)*pitch.x;
	float height=abs(f.y-.5);
	return (1.-smoothstep(.04,clamp(pitch.x*.046,.61,2.85),slit))
		*(1.-smoothstep(len*.13,len,height))*pow(fract(13.21*r),2.);
}

float shaft(vec2 p, vec2 source, vec2 landing, float width) {
	vec2 v=landing-source;
	float along=dot(p-source,v)/max(1.,dot(v,v));
	float d=length(p-source-v*along)/(3.+width*max(along,0.));
	return (max(0.,1.-d*d)*.27+.48*exp(-d*2.)+.25*exp(-d*10.))
		*smoothstep(-.05,.05,along)*(1.-smoothstep(.87,1.32,along));
}
