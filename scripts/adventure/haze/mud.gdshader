// 近处是真实起伏的碎石与车辙。洼地共用水平面，雨滴扰动倒像，车辙压穿水面。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
#include "res://scripts/adventure/haze/lantern.gdshaderinc"
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D earth_diff : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D earth_n : repeat_enable, filter_linear_mipmap;
uniform sampler2D relief : repeat_enable, filter_linear_mipmap;
uniform sampler2D stone : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D stone_n : repeat_enable, filter_linear_mipmap;
uniform sampler2D stone_h : repeat_enable, filter_linear_mipmap;
uniform sampler2D reflection : filter_linear, repeat_disable;
uniform sampler2D contact : filter_linear, repeat_disable;
uniform sampler2D runoff : filter_linear, repeat_disable;
uniform bool mirror;
uniform float clock;
uniform vec4 flare;
uniform vec4 flash_a;
uniform vec4 flash_b;
uniform float raid;
uniform float settle;
uniform float gleam;
uniform int steps;
uniform vec4 rushes[16];
uniform int pits;
uniform vec4 holes[16];
uniform int scars;
uniform vec4 scorch[8];
uniform int sources;
uniform vec4 heat[8];
varying vec3 wp;
varying float dip;

#include "res://scripts/adventure/haze/soil.gdshaderinc"
void vertex(){
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	vec2 p=wp.xz;
	float delta=.0;
	dip=field_height(p,delta);
	for(int i=0;i<pits;i++){
		dip+=basin(p,holes[i].xy,holes[i].zw,delta)*.29;
	}
	VERTEX.y+=max(-.032,dip)*(.79+.7*(1.-settle));
	wp.y=(MODEL_MATRIX*vec4(VERTEX,1.)).y;
}

float rain(vec2 p,float t){
	vec2 cell=floor(p);
	vec2 q=fract(p)-.5;
	vec2 seed=fract(vec2(dot(cell,vec2(13.87,5.47)),dot(cell,vec2(2.378,6.6))));
	q+=(seed-.5)*.42;
	float u=fract(t+seed.x*3.2+seed.y);
	float r=length(q)-u*.31;
	return sin(124.*r)*(1.-smoothstep(.015,.091,abs(r)))*(1.-u);
}
float burn(vec4 src,vec3 n){
	vec3 d=src.xyz-wp;
	return src.w*(.24+.91*max(.0,dot(normalize(d),n)))/(1.+.52*dot(d,d));
}
void fragment(){
	vec3 v=normalize(CAMERA_POSITION_WORLD-wp);
	vec2 p=wp.xz;
	vec2 pixel=SCREEN_UV*vec2(1066.,600.);
	vec4 q=vec4(texture(grain,p*.039).r,texture(grain,p*.125).r,texture(grain,p*.411).r,texture(grain,p*1.72).r);
	vec2 mud_uv=p*.243+vec2(.087*q.x,.043*q.y);
	vec2 rock_uv=mat2(vec2(.78,-.62),vec2(.62,.78))*p*.316+q.x*.057;
	float rockiness=smoothstep(.31,.67,q.x*.57+q.y*.43+.24*(q.z-.5));
	vec3 mud=texture(earth_diff,mud_uv).rgb;
	vec3 rock=texture(stone,rock_uv).rgb;
	vec3 a=mix(mud*vec3(1.04,.872,.77),rock*vec3(.893,.736,.62),rockiness);
	float grain_h=mix(texture(relief,mud_uv).r,texture(stone_h,rock_uv).r,rockiness);
	vec3 crack=mix(texture(earth_n,mud_uv).rgb,texture(stone_n,rock_uv).rgb,rockiness)*2.-1.;
	vec3 n=normalize(vec3(crack.x,1.07,crack.y));
	vec3 face=normalize(cross(dFdx(wp),dFdy(wp)));
	n=normalize(n+face*sign(face.y)*.21);
	float dry=dip+(grain_h-.49)*.123+(q.z-.5)*.063+(q.w-.5)*.043;
	// 履带的压痕有弯曲、缺口和积水。横向凸齿不在种植格边界上截断。
	float rut=abs(abs(p.x*.79+p.y*.61-1.17+.24*sin(.65*p.y))-.867);
	float bed=1.-smoothstep(.168,.246,rut+.081*(q.z-.5));
	float tread=abs(fract((p.y*.79-p.x*.61-.46*rut)*5.1)-.5);
	bed*=smoothstep(.32,.51,q.y+.26*q.x);
	float groove=bed*(1.-smoothstep(.21,.32,tread));
	dry-=.018*bed+.023*groove;
	float water=1.-smoothstep(-.026,-.015,dry);
	float border=1.-smoothstep(.0,.035,abs(dry+.012));
	vec3 refl=reflect(-v,n);
	vec3 cold=vec3(.49,.736,.868);
	vec3 hot=vec3(1.,.22,.052);
	vec3 moon=normalize(vec3(.56,.31,-.85));
	float white=flare.w;
	vec3 from=normalize(flare.xyz-wp);
	float light=burn(flash_a,n)+burn(flash_b,n);
	float luma=.41+.79*max(.0,dot(moon,n));
	float clouds=smoothstep(.31,.78,q.x*.78+q.y*.43);
	float fire=(.094+raid*.38)*(.194+.86*clouds);
	float shade=clamp(.96-.59*groove-.31*bed,.19,1.);
	a*=shade*(.53+.92*grain_h)*(.55+.78*clouds)*(.91-.52*border);
	vec3 lit=a*(cold*luma*.83+hot*(light*3.+fire)+vec3(.91,.965,.875)*white*(.27+.96*max(0.,dot(from,n))));
	float wetshine=.326+.49*border+.1*groove;
	lit+=wetshine*(cold*pow(max(.0,dot(refl,moon)),32.)+vec3(.94,1.,.97)*white*pow(max(.0,dot(refl,from)),23.));
	vec2 shift=vec2(p.x*.55,p.y*2.37-clock*.13);
	float wave=texture(grain,shift).r-.5;
	float shimmer=texture(grain,vec2(p.x*.18,p.y*1.82-clock*.04)).r;
	float impact=rain(p*2.12,clock*1.47)+rain(p*vec2(3.41,3.46)+vec2(.61,.47),clock*1.32);
	// 触地时的凹坑和传播出去的波峰共用脚点，扰动反射相机取样和浅水的高光。
	float wake=.0;
	float boot_ao=.0;
	for(int j=0;j<steps;j++){
		vec4 mark=rushes[j];
		vec2 d=p-mark.xy;
		float dt=mark.z;
		float r=length(d);
		float peak=r-sqrt(dt)*1.11*mark.w;
		float crests=sin(peak*44.+wave*1.31)*exp(-abs(peak)*7.9);
		wake+=mark.w*crests*(1.-smoothstep(.12,1.57,dt));
		boot_ao+=exp(-dot(d,d)*16.-dt*5.);
	}
	impact+=wake*.67;
	lit*=1.-.76*min(1.,boot_ao);
	vec3 sky=cold*(.139+.11*shimmer+white*.52);
	vec2 uv=vec2(SCREEN_UV.x,1.-SCREEN_UV.y)+vec2(wave*.016,(wave+.83*impact)*.094);
	float skyline=1.;
	if(mirror){
		vec4 obj=texture(reflection,uv);
		sky=sky*(1.-obj.a)+obj.rgb*.77;
		skyline=1.-obj.a*.87;
	}
	float ripple=(.59+.76*wave+.42*impact);
	float streak=exp(-abs(v.x+.22+wave*.076)*11.);
	float glimmer=exp(-abs(v.x-.049+wave*.074)*14.);
	float fresnel=pow(1.-clamp(v.y,.0,1.),2.);
	vec3 pool=vec3(.019,.034,.041)+sky*(.34+.52*fresnel);
	pool+=hot*(light*.64+(.24+.91*raid)*glimmer*skyline+fire*.33)*ripple;
	pool+=vec3(.83,.9,.91)*(.43*streak*skyline+.084*impact+.16*white)*ripple;
	pool+=cold*pow(abs(impact)*.77,3.)*.73;
	pool+=abs(wake)*(.184*cold+hot*.071*raid);
	// 灯心倒映到根部下方，积水把暖光打碎成窄的亮片。湿土只吃近处的漫反射。
	if(lamp_count>0 && settle>.01){
		vec2 reflected=vec2(.0);
		for(int i=0;i<lamp_count;i++){
			vec4 lamp=lanterns[i];
			vec2 d=pixel-lamp.xy;
			if(abs(d.x)>148. || abs(d.y)>175.)continue;
			vec2 reach=(d-vec2(.0,41.))/vec2(84.,48.);
			float spill=exp(-dot(reach,reach));
			vec2 offset=(d-vec2(19.*wave+7.*impact,76.+13.*shimmer))/vec2(16.,53.);
			float shine=exp(-dot(offset,offset))*smoothstep(31.,63.,d.y);
			reflected=max(reflected,lamp.w*vec2(spill,shine));
		}
		vec3 amber=vec3(1.,.58,.158)*settle*(1.-.71*white);
		lit+=a*amber*reflected.x*(.42+.94*max(.0,n.y));
		pool+=amber*(.106*reflected.x+.76*reflected.y)*max(.0,ripple+.22*shimmer);
	}
	pool*=1.-.67*min(1.,boot_ao);
	// 鞋跟和前掌刻进干处；同一次踏步在浅水中只留下波纹和被撕碎的倒像。
	if(settle>.01){
		vec3 step_mark=texture(contact,SCREEN_UV).rgb;
		float boot=step_mark.r*settle;
		vec3 ichor=texture(runoff,SCREEN_UV+vec2(wave*.003,impact*.003)).rgb;
		float seep=ichor.r+.39*ichor.b+.193*(q.z-.5)+.33*(grain_h-.53);
		float stain=smoothstep(.12,.586,seep);
		vec3 rust=mix(vec3(.203,.023,.016),vec3(.471,.034,.018),ichor.g+.076*white);
		vec3 soaked=lit*vec3(.427,.146,.149)+rust*(.426+.743*grain_h+.193*white);
		lit=mix(lit,soaked,stain);
		pool=mix(pool,.31*pool+rust*(.54+wave*.47),stain);
		lit*=1.-.67*boot;
		lit+=vec3(.051,.066,.069)*max(.0,texture(contact,SCREEN_UV+vec2(.0,.003)).r-boot)*settle;
		vec2 drift=vec2(wave*.005,(impact*.57+wave+.61*step_mark.g)*.019);
		float soldier=texture(contact,SCREEN_UV+drift).b*settle;
		pool*=1.-soldier*(.52+.23*shimmer);
		pool+=step_mark.g*(cold*(.128+.19*white)+hot*.093*raid)*(.72+.52*wave);
	}
	// 暗红泥水沿浅沟淌开，横切的水波会拨动边缘。
	if(settle<.6){
		vec2 blood=p-vec2(-10.721,-4.466);
		float slick=length((blood-vec2(.126,-.05))*vec2(.99,2.8));
		slick+=.44*(shimmer-.5)+.23*(q.y-.5)+.103*impact;
		float film=(1.-smoothstep(.13,.89,slick))*(.78+.39*wave);
		pool=mix(pool,vec3(.142,.009,.004)*(.58+.63*q.w)+pool*.231,film);
		lit=mix(lit,lit*vec3(.72,.083,.061),film);
	}
	lit=mix(lit,pool,water);
	// 翻出的湿土压住旧车辙。爆心冷却后，焦木、溅泥和凝结物仍留在弹坑四周。
	for(int i=0;i<scars;i++){
		vec4 hit=scorch[i];
		vec2 dv=(p-hit.xy)/max(.08,hit.z);
		float age=max(.0,clock-hit.w);
		if(dot(dv,dv)>2.27)continue;
		float phase=smoothstep(.0,.217,age);
		float wind=length(dv*vec2(.93,.864)+.211*vec2(q.y-.58,q.x-.51));
		float raw=wind+.36*(q.z-.53)+.34*(q.w-.48)+.18*(grain_h-.49);
		float blast=1.-smoothstep(.32,.82,raw);
		float scatter=(1.-smoothstep(.59,1.34,wind))*smoothstep(.63,.81,q.z*.36+q.w*.64);
		float wet=clamp(phase*(blast+scatter),.0,1.);
		float burnish=smoothstep(.216,.812,wind)*(.21+.79*q.w);
		vec3 charred=lit*vec3(.286,.231,.203)+vec3(.081,.047,.033)*burnish;
		charred=mix(charred,pool*vec3(.51,.31,.258),water*(.4+.6*smoothstep(.37,5.21,age)));
		lit=mix(lit,charred,.884*wet);
		float coal=smoothstep(.658,.769,q.w*.61+q.y*.23+shimmer*.16);
		float embers=.82+.18*sin(clock*5.27+p.y*11.67);
		lit+=vec3(1.12,.24,.037)*wet*exp(-age*.264)*(.31*burnish+coal*1.64)*embers;
	}
	// 地块用磨损的浅沟和局部土脊界定，保留水洼和轮迹的连续性。
	vec2 cell=(pixel-vec2(60.,185.))/vec2(86.,70.);
	float edge=smoothstep(-.31,.06,min(min(cell.x,11.-cell.x),min(cell.y,5.-cell.y)));
	vec2 f=fract(cell);
	vec2 ridge=abs(f-.5);
	float furrow=smoothstep(.443,.499,max(ridge.x,ridge.y)+.042*(q.z-.5));
	float lip=smoothstep(.442,.477,max(.5-f.x,.5-f.y))*(1.-furrow);
	float parity=mod(floor(cell.x)+floor(cell.y),2.);
	float mark=smoothstep(.438,.493,min(ridge.x,ridge.y));
	lit*=mix(1.,.954+.232*parity-.39*furrow,settle*edge);
	lit+=vec3(.67,.72,.63)*(.077*lip+.29*mark)*(.39+q.z)*settle*edge;
	// 信号筒的短焰倒映在积水中。落弹后泥坑灌水，裸露的泥脊逐渐失去余热。
	for(int i=0;i<sources;i++){
		vec4 info=heat[i];
		vec2 from_heat=pixel-info.xy;
		if(abs(from_heat.x)>129. || abs(from_heat.y)>139.)continue;
		vec2 d=from_heat+vec2(6.,1.);
		float rough=(q.y-.5)*.32+(q.w-.5)*.25;
		float reach=length(d*vec2(.023,.034));
		float tube=length(d*vec2(.056,.079));
		float age=info.z;
		if(age>.0){
			float last=1.-smoothstep(.0,2.47,age);
			float body=exp(-reach*reach*1.24);
			vec3 glow=mix(vec3(1.,.028,.004),vec3(1.,.31,.014),info.w);
			float pulse=.83+.15*sin(clock*16.71+info.x)+.094*sin(age*23.);
			float spill=1.-smoothstep(.02,.86,tube+rough);
			float rays=pow(max(.0,dot(n,normalize(vec3(-d.x*.049,.61,-d.y*.073)))),2.);
			float flecks=pow(max(.0,shimmer+.21*impact),3.);
			float tail_light=exp(-abs(d.x*.107+1.4*wave)*1.41)*smoothstep(-.4,2.1,d.y)*exp(-abs(d.y)*.034);
			float lightcone=body*(.246+.592*rays)+spill*.435;
			lit+=glow*(lightcone+water*tail_light*(.913+flecks))*pulse*(.726+.67*last);
			lit+=vec3(.95,.567,.217)*max(.0,spill)*(.13+.66*flecks);
			// 航弹压来的暗影先从远侧扫进，停在雾中的部队也会短暂背光。
			vec2 shadow=from_heat+vec2(-61.,149.)*age;
			float penumbra=length(shadow*vec2(.036,.057));
			lit*=1.-smoothstep(.0,.27,.68-age)*exp(-penumbra*penumbra)*.62;
		}else if(info.w<2.5){
			float weight=smoothstep(.0,.74,-age);
			float dist=reach+rough;
			float lip=1.-smoothstep(.0,.214,abs(dist-.873));
			float pit=1.-smoothstep(.44,.913,dist);
			float fill=1.-smoothstep(-4.92,-.05,age);
			vec3 trench=mix(pool*.24,vec3(.022,.019,.016),fill*.741);
			lit=mix(lit,trench,pit*weight*.96);
			lit+=vec3(.72,.17,.033)*lip*weight*smoothstep(.461,.687,.77*q.w+.23*shimmer)*(.29+.59*fill);
		}else{
			vec3 heat_color=vec3(1.13,.141,.013);
			float r=length(from_heat*vec2(.022,.051))+rough*.57;
			float k=exp(-r*r)*smoothstep(.0,1.12,-age);
			float trickle=exp(-.061*abs(d.x+.78*wave*12.)-.022*abs(d.y));
			lit+=heat_color*k*(.46+shimmer*.74);
			lit+=heat_color*water*trickle*(.71+.96*wave)*smoothstep(.0,.73,-age);
		}
	}
	float ao=1.-.75*exp(-abs(p.y+21.8)*1.9)-.63*exp(-abs(p.y-3.29)*6.2);
	lit*=ao*mix(1.,.57+.43*edge,settle);
	float dist=length(wp-CAMERA_POSITION_WORLD);
	float far=1.-exp(-max(.0,dist-9.)*.022);
	lit=mix(lit,cold*(.195+white*.62)+hot*(raid*.31+.08),far*(.62+q.x*.52));
	ALBEDO=lit+hot*gleam*.08;
}
