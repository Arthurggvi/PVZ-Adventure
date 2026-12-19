shader_type canvas_item;
render_mode unshaded;
#include "wet_skin.gdshaderinc"
#include "rain_lens.gdshaderinc"

// 按整副实时骨架的覆盖率描边，不在分件之间生成内轮廓。
uniform vec4 head;
uniform int scene;
uniform float t;
uniform float clock;
uniform float visibility;
uniform float kick;
uniform float weight;
uniform bool wet;
uniform sampler2D live : filter_linear, repeat_disable;
uniform bool has_video;

void fragment(){
	vec2 uv=UV;
	float depart=smoothstep(3.11,3.74,t)*float(scene==3);

	vec2 d=TEXTURE_PIXEL_SIZE;
	float size_r=scene==2 && !wet?3.82:1.83;
	vec2 k=d*size_r;
	vec4 sample_a=texture(TEXTURE,uv);
	vec3 base=sample_a.rgb/max(sample_a.a,.013);
	float alpha=sample_a.a;
	vec2 r=uv/d;
	vec2 q=mat2(vec2(cos(head.z),-sin(head.z)),vec2(sin(head.z),cos(head.z)))*(r-head.xy)/max(.01,head.w);
	float open=scene==2?smoothstep(4.85,5.21,t):1.;
	if(scene==3){
		// 谢幕时短暂低眼，作出离开的决定后眼里的高光先收回。
		open-=.63*exp(-abs(t-1.51)*11.)+.78*smoothstep(2.71,3.19,t);
	}
	base=duke_skin(base,q,clock,float(wet),open,kick);
	if(!wet && has_video){
		vec4 optics = duke_optics(false);
		vec2 lens = duke_eye_offset(q, optics);
		lens.y += lens.x * .06;
		vec2 spot = lens / (duke_near_eye(q, optics) ? vec2(83., 68.) : vec2(65., 61.));
		float shape=1.-smoothstep(.73,1.,length(spot));
		vec2 film=vec2(.5-spot.x*.47,.47+spot.y*.43);
		vec3 news=texture(live,clamp(film,.001,.999)).rgb;
		base=mix(base,base*.84+news*vec3(.4,.51,.59),shape);
	}
	float lu=texture(TEXTURE,uv-k).a;
	float ll=texture(TEXTURE,uv+vec2(-k.x,k.y)).a;
	float ru=texture(TEXTURE,uv+vec2(k.x,-k.y)).a;
	float rr=texture(TEXTURE,uv+k).a;
	float outline=clamp(max(max(lu,ll),max(ru,rr))-alpha,0.,1.);
	float left=(1.-.78*lu-.22*ll);
	float right=(1.-.82*ru-.18*rr);
	float top=1.-texture(TEXTURE,uv-vec2(0.,k.y*.63)).a;
	float side=step(.52,uv.x);
	float luma=dot(base,vec3(.27,.62,.11));
	float focal=exp(-length((r-vec2(469.,197.))*vec2(.013,.006)));
	vec3 rgb=base;
	if(scene==2 && wet){
		vec2 eye=q-duke_optics(true).zw;
		eye.y+=eye.x*.008;
		float light=smoothstep(4.77,5.24,t);
		float key=exp(-abs(eye.x*.35+eye.y+41.)/358.);
		float pulse=exp(-abs(t-5.23)*6.);
		float aftermath=1.-smoothstep(5.52,6.3,t);
		vec3 look=base*vec3(.74,.86,1.04)*(.23+.81*key)*(.135+.89*light);
		// 先让冷光从左边的雨水反进眼底，再由玻璃外墙的红色反光扫过耳后。
		vec2 orbit=duke_eye_offset(q, duke_optics(true));
		float pupil_glow=exp(-length(orbit/vec2(44.,24.)));
		float skim=exp(-abs(eye.x+eye.y*.43-409.*(t-5.04))/66.);
		float reflected=smoothstep(.26,.78,base.b)*smoothstep(.12,.41,base.g);
		look+=vec3(.0,.29,.78)*(.21+.12*pulse)*pupil_glow*open;
		look+=vec3(.43,.77,.98)*skim*reflected*light*.38;
		look+=vec3(.91,.021,.036)*exp(-abs(eye.x+eye.y*.37-492.+(t-5.)*177.)/87.)*.41;
		rgb=mix(base*.85,look,aftermath)+vec3(.35,.75,1.)*left+vec3(1.,.08,.04)*right;
	}else if(scene==1){
		vec3 warm=vec3(1.,.69,.366);
		rgb*=vec3(1.01,1.,.99)*(.78+.25*focal);
		rgb+=vec3(.51,.86,1.)*(left*.72+.48*top);
		rgb+=warm*right*(.87+.41*kick);
		rgb+=warm*outline*.61;
	}else if(scene==2){
		vec3 fire=vec3(.98,.063,.119);
		vec3 ice=vec3(.55,1.,1.);
		float port=texture(TEXTURE,uv-vec2(k.x*3.97,k.y*.71)).a;
		float starboard=texture(TEXTURE,uv+vec2(k.x*2.94,-k.y*.73)).a;
		// 衣料只保留宽的酒红切面，铂金色受光沿外边缘爬过帽子、肩膀和手指。
		float fabric=smoothstep(.28,.71,luma)*(.54+.46*step(.39,UV.y));
		float facet=smoothstep(.69,.805,luma);
		float near_red=(.39+.61*smoothstep(.16,.52,UV.x))*fabric;
		rgb=vec3(.009,.012,.034)+fire*(.28*near_red+.12*facet);
		rgb+=fire*.41*(1.-starboard)+vec3(.048,.12,.18)*(1.-port);
		rgb+=fire*right*.56+ice*left;
		rgb+=vec3(.96,.95,.87)*top;
		rgb+=mix(ice,vec3(1.,.82,.77),side)*outline;
		// 沿反射面勾出缝痕和墨镜棱线，保留原画形状。
		vec2 mirror = duke_eye_offset(q, duke_optics(false));
		float lens=1.-smoothstep(.0,54.,abs(mirror.y+.06*mirror.x));
		rgb+=ice*facet*lens*.88;
		rgb+=vec3(.472,.883,1.)*facet*(1.-smoothstep(.06,.32,abs(uv.x-.33)))*.48;
	}else{
		float white=smoothstep(3.1,3.62,t);
		float edge=(left+right)*.37+top*.57;
		rgb=base*vec3(.77,.86,1.)*(.81+.23*focal);
		rgb+=vec3(.64,.9,1.)*edge*(.68+white*.61);
		rgb+=vec3(.64,.88,1.)*outline*.6;
		// 雨线同时穿过整个人，暗部先透出车道，最后只剩一瞬间贴在光幕上的轮廓。
		// 用全身曝光统一收掉脸和衣服，不从下向上裁断人物。
		float strands=billow(vec2(r.x*.078+clock*.46,r.y*.006-clock*1.94));
		float fog=billow(vec2(r.x*.016,r.y*.026-clock*2.77));
		float shift=clamp(depart+(.33*strands+.16*fog-.24)*sin(PI*depart),.0,1.);
		float exposure=smoothstep(.0,.51,shift);
		float linen=1.-smoothstep(.24,.956,shift);
		vec3 screen_light=vec3(.74,.9,1.)*(.68+strands*.81);
		rgb=mix(rgb,screen_light,exposure*.93);
		alpha*=linen;
	}
	float covered=max(alpha,outline*.76*(1.-smoothstep(.02,.15,depart)));

	rgb=mix(base,rgb,weight);
	COLOR=vec4(rgb,covered*visibility);
}
