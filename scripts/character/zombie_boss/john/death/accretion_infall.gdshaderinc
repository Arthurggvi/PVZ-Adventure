// 跌入胸腔的气体。两张画布计算同一片有厚度、扭曲和透镜折叠的物质，再按前后侧切开遮挡。
uniform sampler2D flow_atlas : repeat_enable, filter_linear;
uniform float material_time;
uniform float feeding;
uniform float gulp;
uniform float collapse;

vec2 shear_turn(vec2 v,float a) {
	float s=sin(a);
	float c=cos(a);
	return vec2(c*v.x-s*v.y,s*v.x+c*v.y);
}

vec4 falling_cloud(vec2 uv,float pixel_height) {
	vec2 p=(uv*2.-1.)*vec2(1.50,.89);
	float clockwork=material_time-3.8;
	float clip_edge=1.-smoothstep(.91,.995,max(abs(p.x)/1.5,abs(p.y)/.89));
	if (clip_edge<=0.) {return vec4(0.);}
	// 重心、潮汐弯折、远肩隆起都在时空中光滑变化。胸前不另画一张正圆黑盘。
	vec2 gravity=vec2(-.070+.036*sin(clockwork*.71),-.021+.026*sin(clockwork*.92+.8))*(1.-collapse);
	vec2 q=p-gravity;
	vec3 folds=texture(flow_atlas,q*vec2(.22,.34)+vec2(clockwork*.022,-clockwork*.018)).rgb-.5;
	float wake=.080*sin(q.x*3.10+clockwork*.55)*smoothstep(.1,1.12,abs(q.x))-.083*q.x;
	float lens_bend=.153*exp(-pow((q.x+.08)/.44,2.))*smoothstep(.0,.32,-q.y);
	float depth_y=q.y-wake+lens_bend+.089*folds.g*(1.-collapse);
	vec2 disc=vec2(q.x,depth_y/(.48+.095*gulp+.085*q.x));
	disc+=vec2(.105*folds.b,.145*folds.r);
	float r=length(disc);
	if(r>1.78) {return vec4(0.);}
	// 同一入流在外侧是一股桥灰，向内受差速剪切，绕过一次之后贴着暗核落下。
	float winding=2.9*exp(-r*1.68)+.34/(.32+r)+.44*sin(clockwork*.53-r*2.7)+gulp*.60/(.45+r);
	vec2 stream=shear_turn(disc,winding);
	vec3 coarse=texture(flow_atlas,stream*vec2(.22,.42)+vec2(clockwork*.042,-clockwork*.027)).rgb;
	float bed=stream.y+.13-.25*stream.x+.31*stream.x*stream.x+(coarse.r-.50)*.35;
	float heat_side=.5+.5*sin(stream.x*3.66-clockwork*1.26+coarse.g*3.9);
	float thickness=(.067+.27*coarse.b+.135*heat_side)*(.79+.30*gulp);
	float margin=abs(bed)/thickness;
	float radial=(1.-smoothstep(1.03,1.53,r))*smoothstep(.040,.24,r);
	float foldback=stream.y-.48+.43*stream.x+coarse.r*.27;
	float fork=exp(-pow(foldback/(.075+.12*coarse.g),2.))*smoothstep(.14,.52,stream.x)*(1.-smoothstep(.81,1.38,r));
	float smoke=(exp(-margin*margin*.69)*radial+.58*fork)*feeding;
	// 拉长的纹理跟随物质坐标前进。暗色藏进谷底，金白和紫罗兰只落在转向光源的皱褶上。
	vec2 fiber=vec2(stream.x*.49+clockwork*.085,bed*1.88+coarse.g*.18-clockwork*.035);
	vec3 grains=texture(flow_atlas,fiber).rgb;
	vec3 eddies=texture(flow_atlas,fiber*2.68+grains.rg*.17).rgb;
	// 大块煤尘和湍涡保留近似各向等性的尺度；只有它们之间的热流才被剪成长纹。
	vec2 cloud_uv=shear_turn(q,-.37+gulp*.12)*vec2(.58,.66)+folds.rb*.12+vec2(clockwork*.054,-clockwork*.031);
	vec3 clods=texture(flow_atlas,cloud_uv).rgb;
	vec3 cinders=texture(flow_atlas,cloud_uv*3.65+clods.rb*.16).rgb;
	float lump=clods.r*.55+clods.g*.22+cinders.g*.23;
	float cavity_gap=smoothstep(.46,.75,clods.r*.64+coarse.b*.17+cinders.g*.19);
	float grain_edge=smoothstep(.50,.77,cinders.b)*smoothstep(.33,.69,clods.b);
	float split=smoothstep(.23,.68,lump+.16*coarse.r);
	smoke*=mix(.21,1.,split)*(1.-.73*cavity_gap*smoothstep(.32,.97,margin));
	float tuft=coarse.g*.18+grains.b*.27+eddies.g*.14+clods.b*.26+cinders.r*.15;
	float gas=smoke*smoothstep(.15,.67,tuft+.13*exp(-margin));
	float flame=falloff((bed/thickness*.70-.24+(grains.g-.5)*2.2)/(.15+.20*clods.g));
	float filament=falloff((eddies.b+grains.r*.48-.83)/(.046+.096*cinders.r))*smoothstep(.41,.73,grains.g)*split;
	float glare=(.18+.82*smoothstep(.29,.66,clods.b))*(1.-.83*cavity_gap);
	float heat=clamp((flame*.67+filament*.62)*(.35+.73*heat_side)*glare+.32*tuft+.23*grain_edge,0.,1.);
	float hot=clamp(.33-.55*stream.x+.78*coarse.r-.29*grains.b,0.,1.);
	vec3 cold=mix(vec3(.041,.015,.084),vec3(.31,.092,.55),tuft);
	vec3 violet=mix(vec3(.40,.085,.69),vec3(.89,.35,.95),heat_side);
	vec3 light=mix(violet,mix(vec3(.92,.38,.20),vec3(1.,.85,.59),heat),smoothstep(.45,.89,hot)*(.65+.35*heat_side));
	vec3 matter=mix(cold,light,smoothstep(.24,.82,heat)) + vec3(.26,.21,.23)*pow(heat,4.);
	matter*=.56+.44*split;
	float spill=smoothstep(.53,.79,coarse.r*.43+clods.g*.33+cinders.b*.24)*smoothstep(.56,.87,heat+grain_edge*.17);
	matter=mix(matter,vec3(1.12,.92,.64),spill*.87);
	// 暗核本身是歪斜的撕口，粗轮廓与先前的弯折场相连。侧光只在实际被气体擦亮的一段出现。
	vec2 throat=vec2(q.x+.48*q.y+.067*folds.r+.024*sin(clockwork*.68), (q.y-.046+.029*sin(q.x*12.+clockwork*.64)+.042*folds.b)*1.74);
	float cavity=length(throat)-(.177+.039*folds.g+.013*gulp);
	float black=1.-smoothstep(-.027,.034,cavity);
	float seam=falloff((cavity-.006)/.026)*smoothstep(-.03,.25,-throat.x+throat.y*.46)*(.27+.73*grains.g)*smoothstep(.16,.68,tuft);
	float z=depth_y+.14*disc.x+.083*(coarse.b-.5)+.038*sin(disc.x*6.1-clockwork*.82);
	float jaw_clear=mix(1.,smoothstep(-.095,.025,q.y+.12*q.x),1.-smoothstep(.09,.32,abs(q.x)));
	float front=smoothstep(-.065,.055,z)*jaw_clear;
	float slice=near_side?front:1.-front;
	vec4 outflow=vec4(0.);
	float emissive=radiance*(1.-collapse);
	if (near_side) {
		outflow=coat(outflow,vec3(.008,.003,.018),black*min(1.,radiance*1.63)*(.77+.22*feeding)*(1.-collapse));
		outflow=coat(outflow,mix(vec3(.52,.18,.81),vec3(1.,.75,.54),hot),seam*emissive);
	}
	outflow=coat(outflow,cold*.70,smoke*slice*emissive*(.52+.34*coarse.g));
	outflow=coat(outflow,matter,gas*slice*emissive*(.89+.25*gulp));
	float fringe=falloff((margin-.90+.32*(grains.r-.5))/.20)*radial*feeding*slice*smoothstep(.50,.79,tuft+.14*heat_side)*glare;
	outflow=coat(outflow,mix(violet,vec3(1.,.84,.51),hot),fringe*emissive*(.32+.57*filament));
	// 末拍只剩收缩的负压切口和材质白点。其方向延续刚消失的进料，辉光没有闭环。
	if (near_side && collapse>.008) {
		float pixel=max(length(dFdx(q)),length(dFdy(q)));
		float pin_unit=pixel*max(.70,1./(1080.*pixel_height));
		vec2 lance=shear_turn(q,.35)/max(pin_unit,.00001);
		float engraved=lance.y+.057*lance.x+.85*sin(lance.x*.24)*smoothstep(3.,13.,abs(lance.x));
		float needle=falloff(lance.x/(23.+12.*(1.-collapse)))*falloff(engraved/1.15);
		float baseline=length(lance*vec2(.92,1.10));
		float ember=1.-smoothstep(2.45,4.62,baseline);
		float afterglow=falloff(baseline/9.0);
		outflow=coat(outflow,vec3(1.,.56,.26),collapse*afterglow*.78);
		outflow=coat(outflow,vec3(1.13,.92,.65),collapse*needle);
		outflow=coat(outflow,vec3(1.48,1.38,1.15),smoothstep(.11,.61,collapse)*ember);
	}
	return outflow*clip_edge;
}
