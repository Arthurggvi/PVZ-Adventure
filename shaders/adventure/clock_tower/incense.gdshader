// 天井中翻涌的亮云。射线穿过三维密度场，向日蚀方向二次取样估算云体自身的阴影。
shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform bool apse; // 陈列窗没有后置天井，云后须留有实色衬底。
uniform sampler2D slice : repeat_enable, filter_linear;
uniform vec4 optic; // 主钟投影、召临与失速。
uniform vec4 motion; // 局内时间、积蓄、轰鸣与飞离的比率。

float noise3(vec3 q) {
	vec3 id=floor(q);
	vec3 r=fract(q);
	r=r*r*(3.-2.*r);
	vec2 p=(id.xy+vec2(41.,23.)*id.z+r.xy+.5)/256.;
	vec2 s=textureLod(slice,p,.0).rg;
	return mix(s.x,s.y,r.z);
}
float weather(vec3 p) {
	vec3 v=p*3.87;
	float v1=noise3(v);
	vec3 turn=v.yzx*2.09+vec3(37.12,5.41,8.3)+v1*.29;
	float n= .512*v1+.262*noise3(turn)+.131*noise3(turn.zxy*2.031-4.78);
	n+=.065*noise3(turn*4.193+31.46)+.03*noise3(turn.yzx*8.349);
	return n;
}
float field(vec3 p) {
	float n=noise3(p*3.87);
	return n*.684+.316*noise3(p.yzx*8.089+vec3(37.12,5.41,8.3)+n*.29);
}
float grain(vec2 p) {
	return fract(52.982*fract(dot(p,vec2(.06711056,.00583715))));
}

// 沿本次镜头在拱顶坐标系中的真实射线行进。上下两层积云之间给主眼留出中空的风道。
uniform mat4 nave_from_eye;
uniform float nave_fov; // 垂直半视角的正切，零时回到正常战斗的钟井。

float sea_distance(vec3 p){
	float side = p.x<.0?-1.:1.;
	vec3 v=vec3(abs(p.x),p.y,p.z);
	vec3 base=(v-vec3(7.812-.614*side,-10.146+1.074*side,4.327-.711*side))/vec3(6.84,4.681,5.268);
	vec3 bank=(v-vec3(14.572+.44*side,-1.317-.667*side,2.494+2.087*side))/vec3(7.043,8.18,5.71);
	vec3 billow=(v-vec3(11.46,10.541+.288*side,-.263+.711*side))/vec3(6.37,7.14,5.012);
	return min(length(base),min(length(bank),length(billow)));
}

vec4 march_nave(vec2 uv,float t,float jitter){
	vec2 view=(uv*2.-1.)*vec2(1.7775,-1.)*nave_fov;
	vec3 ray=(nave_from_eye*vec4(view,-1.,.0)).xyz;
	vec3 eye=nave_from_eye[3].xyz;
	vec3 light=normalize(vec3(-.254,.621,-.723));
	float near_z=min(9.,eye.z);
	float step_z=(near_z+7.)/34.;
	float gap=step_z*length(ray)/max(.01,abs(ray.z));
	float weight=.0;
	float mean=.0;
	float spread=.0;
	float flux=.0;
	float tail=1.;
	float pulse=smoothstep(3.989,5.316,t);
	vec3 drift=vec3(-.153*t,.54*t,.143*t);
	for(int i=0;i<34;i++){
		float z=near_z-(float(i)+jitter)*step_z;
		vec3 at=eye+ray*((z-eye.z)/ray.z);
		// 第一声远钟推开最里层云壁；体积本身留在原来的深度，不跟着透镜平移。
		at.xy*=1.-.067*pulse;
		float shape=sea_distance(at);
		if(shape>1.934) continue;
		vec3 q=(at-drift)*.0841+vec3(2.983,1.137,3.491);
		q.x+=.029*sin(at.z*.683-t*.246)+.063*sin(at.y*.527);
		q.y+=.031*sin(at.x*.717+at.z*.467+t*.2);
		float n=weather(q);
		float mass=max(.0,n-.472+.367*(1.-shape));
		if(mass<=.0)continue;
		float sun0=field(q+light*.043);
		float sun1=field(q+light*.139);
		float forward=sea_distance(at+light*2.247);
		float diffuse=clamp(.448+3.363*(n-sun0)+.462*(forward-shape),.0,1.);
		float shadow=max(.0,sun1-.506+.413*(1.-forward));
		float sun=diffuse*exp(-4.18*shadow);
		float ivory=.126+.813*sun+.194*smoothstep(.0,.286,n-sun0-.012);
		ivory+=.274*exp(-6.41*mass)+.068*smoothstep(.0,8.,at.y);
		float optical=gap*mass*1.877;
		float absorption=1.-exp(-optical);
		float h=(z+7.)/16.;
		weight+=optical;
		mean+=h*optical;
		spread+=h*h*optical;
		flux+=ivory*tail*absorption;
		tail*=1.-absorption;
	}
	float measure=1./max(.0001,weight);
	float origin=mean*measure;
	float sigma=sqrt(max(.0001,spread*measure-origin*origin));
	return vec4(flux/max(.0001,1.-tail),origin,sigma/.36,1.-tail);
}

void fragment() {
	if(nave_fov>.0){
		COLOR=march_nave(UV,motion.x,grain(FRAGCOORD.xy));
	}else{
		float t=motion.x;
		float fall=optic.w;
		vec2 aspect=vec2(1.7775,1.);
		vec2 plane=(UV-optic.xy)*aspect;
		float radius=length(plane);
		float throat=1.-smoothstep(.093,.391,radius);
		float draft=sin(t*.28)*.043;
		float banks=.145*smoothstep(-.07,.116,plane.y)+.077*smoothstep(.231,.584,plane.x);
		// 保留主钟的孔洞，积云沿六翼的两侧涌出。
		float cut=.638-banks-.067*optic.z+.172*throat;
		vec3 ray=normalize(vec3(plane*.638,1.));
		vec3 shift=vec3(-.017*t,4.751+.047*t,.019*t);
		vec3 light=normalize(vec3(-plane.x*.928,-.327-plane.y*.817,.531));
		float f=grain(FRAGCOORD.xy);
		float tail=1.;
		vec3 cloud=vec3(.0);
		float sky=motion.z*.263+motion.y*.093;
		for(int i=0;i<21;i++){
			float z=(float(i)+f)*.061;
			vec3 p=vec3(plane*(1.083+z*.083),-.196)+ray*z;
			p.x+=.057*sin(p.y*4.1+z*2.7+t*.22)+draft;
			p.y-=z*.132+fall*mod(t*1.9,256.)*.055;
			p+=shift;
			float n=weather(p);
			float d=n-cut-.097*abs(z-.73);
			if(d>.0){
				float sun=clamp(.419+(n-field(p+light*.103))*4.83,.0,1.);
				float penumbra=max(.0,field(p+light*.267)-cut);
				sun*=exp(-3.68*penumbra);
				float height=smoothstep(.235,1.44,z);
				vec3 low=mix(vec3(.312,.342,.466),vec3(.529,.357,.334),height);
				vec3 high=vec3(1.083,.998,.903)+vec3(.219,.117,.041)*sky;
				vec3 lamp=mix(low,high,sun);
				lamp=mix(lamp,vec3(1.,.958,.902),.127+.28*height);
				lamp+=vec3(.71,.604,.467)*exp(-radius*3.746);
				lamp=mix(lamp,lamp*vec3(.37,.433,.724),fall*.923);
				float alpha=1.-exp(-d*4.87);
				cloud+=tail*alpha*lamp;
				tail*=1.-alpha;
				if(tail<.013)break;
			}
		}
		float flash=exp(-3.863*radius)*(.393+.214*sky);
		cloud+=vec3(1.,.847,.722)*tail*flash;
		if(apse){
			float interior=exp(-radius*radius*9.4);
			vec3 shade=mix(vec3(.099,.123,.213),vec3(.431,.396,.537),interior);
			vec3 sundown=mix(vec3(.148,.07,.123),vec3(.771,.386,.206),interior);
			vec3 arch=mix(shade,sundown,fall);
			COLOR=vec4(arch*(.541+.459*tail)+cloud*.459,1.);
		}else{
			COLOR=vec4(cloud,1.-tail);
		}
	}
}
