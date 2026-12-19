// 铝皮、夹层玻璃、排气口与弹舱。在机体坐标取样，掠过火线时明暗随曲面滑动。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D plate : source_color, repeat_enable, filter_linear_mipmap;
uniform float clock;
uniform float pass_time;
uniform float raid;
uniform vec4 flash_a;
uniform vec4 flash_b;
uniform vec4 flare;
varying vec3 wp;
varying vec3 wn;
varying vec3 at;
varying vec3 axis;
varying flat float kind;

mat2 hinge(float a){
	return mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
}

void vertex(){
	at=VERTEX;
	axis=NORMAL;
	kind=floor(UV.x+.5);
	float port=UV.y>2. ? 1.:-1.;
	if(kind==5.){
		float e=mod(round(UV.y)-1.,2.);
		vec2 pivot=vec2((3.6+e*4.1)*port,-.38+.51*e);
		mat2 spin=hinge(clock*(49.3+round(UV.y)*2.27)+round(UV.y)*7.5);
		// 快门周期内桨梢跨过大角度，保留近轴实体，外缘用桨盘积分。
		vec2 ray=VERTEX.xy-pivot;
		float speed=1.-.49*smoothstep(.25,1.38,length(ray))*step(.0,pass_time);
		VERTEX.xy=pivot+spin*ray*speed;
		NORMAL.xy=spin*NORMAL.xy;
	}
	if(kind==8.){
		vec2 pivot=vec2(.745*port,-1.24);
		mat2 fan=hinge(1.32*port*smoothstep(1.65,2.87,pass_time));
		VERTEX.xy=pivot+fan*(VERTEX.xy-pivot);
		NORMAL.xy=fan*NORMAL.xy;
	}
	if(kind==9.){
		float dt=max(0.,pass_time-2.77-(7.-round(UV.y))*.064);
		vec3 p=vec3(.302*(mod(round(UV.y),2.)*2.-1.),-1.292,-1.25+floor(round(UV.y)*.5)*1.665);
		mat2 fall=hinge(-min(dt*1.28,1.37));
		VERTEX.zy=p.zy+fall*(VERTEX.zy-p.zy);
		NORMAL.zy=fall*NORMAL.zy;
		VERTEX.y-=dt*(1.67+5.11*dt);
		VERTEX.z-=dt*dt*2.12;
	}
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}

// 压缝的阴面、翻边与两侧小铆钉只在能分辨的距离出现。
vec2 joinery(vec2 uv){
	vec2 cell=abs(fract(uv+.5)-.5);
	float w=clamp(length(fwidth(uv))*.5,.002,.09);
	float edge=min(cell.x,cell.y);
	float line=1.-smoothstep(.004,.009+w,edge);
	float lip=1.-smoothstep(.001,.007+w,abs(edge-.016));
	vec2 pitch=abs(fract(uv.yx*13.+.5)-.5)/13.;
	vec2 stud=(cell-vec2(.042))*(cell-vec2(.042))+pitch*pitch;
	float heads=1.-smoothstep(.003,.011+w,sqrt(min(stud.x,stud.y)));
	return vec2(line,lip*.33+heads*.71)*(1.-smoothstep(.018,.084,w));
}
float radiance(vec3 n,vec3 eye,vec4 src){
	vec3 d=src.xyz-wp;
	float q=dot(d,d);
	vec3 l=d*inversesqrt(q+.001);
	return (.13+.91*max(.0,dot(n,l))+pow(max(.0,dot(reflect(-eye,n),l)),17.)*3.)*src.w/(1.+q*.006);
}
void fragment(){
	vec3 eye=normalize(CAMERA_POSITION_WORLD-wp);
	vec3 n=normalize(wn);
	if(dot(n,eye)<0.) n=-n;
	vec3 a=abs(axis);
	vec2 uv=a.y>.62?at.xz:(a.x>.61?at.yz:at.xy);
	vec2 skin=uv*vec2(.906,.745);
	float dist=length(wp-CAMERA_POSITION_WORLD);
	float fre=pow(1.-clamp(dot(n,eye),.0,1.),3.);
	float varnish=texture(grain,uv*.29).r;
	float oil=texture(grain,uv*vec2(3.65,.32)).r;
	vec3 sheet=texture(plate,uv*.434).rgb;
	vec2 seam=joinery(skin);
	float exposed=clamp(.11+1.47*sheet.r+.35*varnish+.17*oil,.22,1.28);
	vec3 paint=COLOR.rgb*exposed*(1.-seam.x*.71);
	float span=abs(at.x);
	// 浸油的检修口与沿气流向后熏黑的铝板。识别带跨过铰链，漆在铆钉处剥落。
	if(kind==1. && at.z> -3.){
		float soot=min(abs(span-3.6),abs(span-7.7));
		paint*=1.-.68*smoothstep(.0,2.7,3.52-at.z)*exp(-1.2*soot*soot)*(1.55-.91*oil);
		float stripe=abs(abs(span-9.71)-.264);
		vec2 q=vec2(span-12.29,at.z-1.23);
		float r=length(q);
		float aa=max(.01,fwidth(r));
		float patina=smoothstep(.18,.47,oil+.16*varnish-.14*seam.y);
		float band=(1.-smoothstep(.077,.077+aa,stripe))*patina;
		float id=1.-smoothstep(1.085,1.085+aa,r);
		float disc=smoothstep(.82,.82+aa,r)-smoothstep(.975,.975+aa,r);
		float slash=1.-smoothstep(.087,.087+aa,abs(abs(q.x-q.y*.29)-.232));
		paint=mix(paint,vec3(.05,.092,.101),id*patina*.83);
		paint=mix(paint,vec3(.361,.318,.267)*exposed,(.53*band+disc*patina*.93));
		paint=mix(paint,vec3(.289,.062,.044)*(.56+exposed),slash*patina*(1.-smoothstep(.66,.66+aa,r)));
		float flap=abs(at.z+.82-max(.0,span-5.)*.105);
		paint*=1.-.73*(1.-smoothstep(.043,.043+aa,flap))*step(4.6,span)*step(span,14.);
	}
	float polished=.29+.61*oil;
	vec3 r=reflect(-eye,n);
	vec3 key=normalize(vec3(.63,.37,-.83));
	vec3 blue=vec3(.49,.79,.98);
	vec3 sodium=vec3(1.,.325,.086);
	float shine=max(0.,dot(key,r));
	float fire=smoothstep(1.78,2.83,pass_time)*(1.-smoothstep(3.41,4.,pass_time));
	vec3 city=vec3(-15.+(pass_time-2.9)*23.,.0,-21.+7.*(pass_time-2.92));
	vec3 fire_ray=normalize(city-wp);
	float hit=fire*(.026+.974*max(.0,dot(n,fire_ray))+.81*pow(max(0.,dot(fire_ray,r)),17.))/(1.+.006*dot(city-wp,city-wp));
	float ambient=radiance(n,eye,flash_a)+radiance(n,eye,flash_b);
	float back=pow(1.-smoothstep(0.,.95,abs(n.y)),2.)*.053;
	float up=clamp(n.y*.5+.5,.0,1.);
	float glare=pow(shine,24.)+pow(shine,120.)*1.84;
	vec3 illum=vec3(.135,.225,.266)+blue*(.63*up+.73*max(dot(n,key),0.)+.27*fre);
	illum+=sodium*(hit*2.22+ambient*1.99+(.18+.57*raid)*(1.-up));
	illum+=vec3(.86,.91,.96)*radiance(n,eye,flare);
	vec3 lit=paint*illum*(.65+.45*oil);
	lit+=blue*polished*(.32*glare+fre*.146+back);
	lit+=seam.y*(blue*.059+illum*.159)*polished;
	if(kind==2.){
		float clouds=texture(grain,r.xy*.62+r.z*.22).r;
		lit=vec3(.012,.028,.036)+blue*(.68*glare+.63*fre+.46*smoothstep(-.31,.43,r.y))*(.43+.94*clouds);
		lit+=sodium*(hit*.45+.4*pow(max(.0,dot(fire_ray,r)),4.));
	}else if(kind==4.){
		lit=at.x<0.?vec3(1.,.044,.01):vec3(.033,.82,.58);
	}else if(kind==7.){
		lit=sodium*(.35+.35*sin(clock*71.+wp.z*14.));
	}else if(kind==5.){
		lit*=.63;
	}
	if(pass_time<.0 && dist<16. && kind!=4.){
		// 低空掠镜，地面信号弹在蒙皮接缝和发动机罩上形成移动的暖反光。
		float low=max(.0,-n.y);
		float lamp_hit=pow(max(.0,dot(r,normalize(vec3(.29,-.81,-.61)))),7.);
		float sweep=smoothstep(.0,.79,low)*(.41+.59*oil);
		lit+=sodium*(sweep*.21+lamp_hit*.376+fre*.13)*(.51+.49*oil);
		lit+=blue*(.143*fre+.13*seam.y+.14*polished*lamp_hit);
	}
	vec3 fog=mix(vec3(.054,.116,.168),vec3(.372,.46,.48),smoothstep(-.66,.49,-eye.x));
	float dust=texture(grain,wp.xy*.013+clock*.007).r;
	fog+=sodium*(raid*.11+.19*ambient)+vec3(.53,.67,.73)*flare.w*.28;
	ALBEDO=mix(lit,fog,min(.865,1.-exp(-max(.0,dist-14.)*(.0075+dust*.0042))));
}
