// 靴跟压水时先掀起环状水膜，水冠撕开后，分离的泥点按各自抛物线落回水面。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;
uniform bool drops;
uniform vec4 flash_a;
uniform vec4 flash_b;
uniform vec4 flare;
uniform float raid;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 wp;
varying vec3 wn;
varying vec3 pos;
varying flat vec4 data;
varying flat float cold;
float hash(float p){
	p=fract(p*.1031);
	p*=p+33.33;
	return fract((p+p)*p);
}
void vertex(){
	data=INSTANCE_CUSTOM;
	pos=VERTEX;
	float t=data.x;
	if(drops){
		float seed=round(UV.x)+data.y;
		float v=hash(seed+4.86);
		float r=hash(seed+1.626);
		float k=hash(seed+5.935);
		float b=hash(seed+2.261);
		float dt=max(.0,t-b*.062);
		float a=seed*2.391+r;
		vec2 side=vec2(cos(a),sin(a));
		float launch=1.085+v*1.385+(b-.5)*.79+max(.0,cos(a))*.436;
		vec3 velocity=vec3(side.x*(.74+r*1.42)+data.w,launch,side.y*(.54+1.81*r));
		bool injured=data.z<.0;
		bool battle=data.z< -1.5;
		if(battle){
			float power=-data.z-2.;
			velocity=vec3((.37+v*2.03)*side.x+.91*data.w,(r-.26)*3.74,side.y*(.437+1.44*b))*power;
		}else if(injured){
			velocity=vec3(-3.45*v-1.13,(r-.43)*3.7,side.y*.816);
		}
		vec3 p=vec3(.171*side.x,.0,.081*side.y)*(injured?.21:1.)+dt*velocity;
		p.y-=6.11*dt*dt;
		vec3 y=normalize(velocity-vec3(.0,12.22*dt,.0));
		vec3 x=normalize(cross(y,vec3(.0,.0,1.)));
		mat3 axis=mat3(x,y,cross(x,y));
		VERTEX*=.0021+.0089*k*k+.0048*b*b;
		if(battle){
			// 出膛一瞬拉成细丝，转过抛物线顶点时收成圆滴。
			VERTEX*=vec3(2.01,1.19+1.09*length(velocity)*exp(-dt*12.),2.01)*(.72+.52*k);
		}
		VERTEX=axis*VERTEX+p;
		NORMAL=axis*NORMAL;
		cold=.32+.68*v;
	}else{
		float a=atan(pos.z,pos.x)+data.y*14.1;
		float dt=clamp(t/.356,.0,1.);
		float f=4.*dt*(1.-dt);
		float ridge=pos.y*(.74+.264*sin(11.*a+data.y)+.179*sin(19.*a+t*7.13));
		float width=.067+.373*pow(dt,.782)+.016*sin(11.*a)+ridge*.086*f;
		vec2 ring=pos.xz*vec2(1.24,.843)*width;
		ring.x+=data.w*t*ridge;
		VERTEX=vec3(ring.x,.148*f*ridge*(1.+.38*max(.0,cos(a))),ring.y);
		VERTEX.y-=.013;
		NORMAL=normalize(vec3(-pos.x+.27*sin(9.*a),.16-ridge*.38+.23*sin(5.*a),-pos.z+.31*cos(9.*a)));
		cold=.97;
	}
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}

float reflected(vec4 light){
	vec3 d=wp-light.xyz;
	return light.w/(1.+dot(d,d)*.077);
}
void fragment(){
	if(wp.y<-.067)discard;
	vec3 n=normalize(wn);
	vec3 eye=normalize(CAMERA_POSITION_WORLD-wp);
	if(dot(n,eye)<.0)n=-n;
	float t=data.x;
	float wet=min(1.,abs(data.z));
	float edge=pow(1.-clamp(dot(n,eye),.0,1.),2.3);
	float gleam=pow(max(0.,dot(reflect(-eye,n),normalize(vec3(.277,.54,-.873)))),10.);
	float spray=texture(grain,wp.xy*4.31+wp.z*3.41).r;
	vec3 moon=vec3(.66,.852,.954);
	vec3 gold=vec3(1.,.329,.091);
	float white=reflected(flare);
	float flash=reflected(flash_a)+reflected(flash_b);
	vec3 light=moon*(.54+white*.64)+gold*(.23+.84*raid+flash*.82);
	vec3 soil=mix(vec3(.047,.034,.031),vec3(.298,.221,.156),spray);
	vec3 lit=mix(soil,vec3(.093,.13,.144),wet*cold*.6);
	if(drops){
		lit+=light*(.16+.79*edge+gleam)*cold*wet;
		ALPHA=smoothstep(.0,.027,t)*(1.-smoothstep(.45,.567,t));
	}else{
		float thin=texture(grain,pos.xz*.91+pos.y*.45).r;
		float variation=.51*thin+.49*spray;
		float tears=smoothstep(.296,.497,variation+.18*(1.-pos.y)-.98*t);
		lit+=light*(.128+.496*edge+gleam*.88+.271*variation)*wet;
		ALPHA=(.286+.489*edge)*(1.-smoothstep(.104,.343,t))*tears;
	}
	if(data.z< -1.5){
		lit=vec3(.403,.026,.014)*(.56+spray)+edge*light*.126+gleam*light*.19;
		ALPHA=smoothstep(.0,.037,t)*(1.-smoothstep(.49,.728,t))*smoothstep(-.065,.024,wp.y);
	}else if(data.z<.0){
		lit=vec3(.471,.023,.014)*(.42+spray)+edge*light*.197;
		ALPHA*=1.-smoothstep(.187,.439,t);
	}
	ALBEDO=lit;
}
