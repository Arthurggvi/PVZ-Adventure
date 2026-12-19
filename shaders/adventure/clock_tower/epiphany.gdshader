// 拱廊向天空开放。近段金属遮住窗光，翼骨遮住的区域形成光道。钟面和瞳孔共用一次曝光。
shader_type canvas_item;
render_mode unshaded;
uniform bool banks; // 使用全景深云柱时，画面里已包含云层对天光的遮蔽。
uniform sampler2D vault : filter_linear, repeat_disable;
uniform sampler2D beyond : filter_linear, repeat_disable;
uniform sampler2D air : filter_linear, repeat_disable;
uniform vec4 hour; // 拍、过廊、近眼、开眼
uniform vec2 aperture; // 与天井月食匹配的瞳心投影。
uniform vec2 landing; // 角膜完全被遮盖及操作交还的时刻，单位是观者秒。
float grain(vec2 p){
	vec3 v=fract(p.xyx*vec3(.1031,.11369,.13603));
	v+=dot(v,v.yzx+19.19);
	return fract((v.x+v.y)*v.z);
}
void fragment(){
	float t=hour.x;
	float reveal=hour.y;
	float seek=hour.z;
	float strike=hour.w;
	float pause=smoothstep(2.097,3.344,t);
	float noon=smoothstep(3.914,4.624,t);
	float shutter=smoothstep(2.677,3.584,t)*(1.-smoothstep(3.931,4.289,t));
	vec2 center=vec2(.5,.437);
	vec2 aspect=vec2(1.7775,1.);
	vec2 d=(UV-center)*aspect;
	vec4 front=texture(vault,UV);
	float depth=length(d);
	vec2 gate=vec2(.5,.361)-vec2(.0,.247)*pause;
	float distance_to_light=length((UV-gate)*aspect);
	vec2 airspace=(UV-.5)*(.746+.257*reveal-.229*seek)+vec2(.5,.454);
	float haze_cut=banks?smoothstep(.519,1.106,t)*(1.-smoothstep(5.911,6.293,t)):.0;
	vec4 cloud=vec4(.0);
	if(haze_cut<1.)cloud=texture(air,airspace)*(1.-haze_cut);
	vec3 clear=vec3(.946,.929,.928)+vec3(.132,.117,.085)*exp(-2.17*depth);
	vec3 valley=clear*(1.-cloud.a)+cloud.rgb;
	valley=mix(valley,clear,.138+.277*exp(-3.311*distance_to_light));
	vec3 daylight=vec3(1.,.893,.757);
	// 门外是无尽的冷铁，只有中央轴越过最后一层还能看见白昼。
	float inner=length((UV-vec2(.5,.492))*aspect);
	float dim=1.-smoothstep(.063+reveal*.161,.112+reveal*.312,inner);
	vec3 deep=vec3(.083,.103,.16)+cloud.rgb*vec3(.11,.138,.202);
	valley=mix(deep,valley,clamp(dim+.537*pause+.447*noon,.0,1.));
	float open=1.-front.a;
	vec3 c=front.rgb+valley*open;
	// 一扇天窗同时穿过十二小时圈和十三座券洞，投影位置随着实际镜头一起走。
	float stagger=grain(floor(UV*vec2(1920.,1080.)));
	float dust=.0;
	vec3 scattering=vec3(.0);
	for(int i=0;i<19;i++){
		float slice=(float(i)+stagger)/19.;
		vec2 sample_uv=mix(UV,gate,.735*slice);
		vec4 p=texture(vault,sample_uv);
		float lit=1.-p.a;
		dust+=lit*(1.-.704*slice);
		scattering+=max(vec3(.0),p.rgb-.649)*(.033-.013*slice);
	}
	float volume=exp(-2.664*distance_to_light)*dust/12.;
	float sky=(.152+.177*pause+.247*noon)*(1.-smoothstep(.31,.916,seek));
	c=mix(c,c*vec3(.512,.518,.591),shutter*front.a);
	c+=daylight*volume*sky+scattering*(.311-.237*seek);
	float haze=smoothstep(.316,.957,depth)*pause*(1.-smoothstep(.0,.68,seek));
	// 远处的云层向近光漫过。只散射在前后钟圈之间，眼与羽根会挡住这股气流。
	float fringe=smoothstep(.28,.639,depth);
	float bloom=clamp(.23*cloud.a+.064,.0,.35);
	float drift=(.37+.63*noon)*(1.-.9*shutter);
	c=mix(c,valley,haze*bloom*drift*(1.-.7*haze_cut));
	float smoke=(.138+.867*cloud.a)*fringe;
	vec3 steam=mix(vec3(.74,.722,.811),vec3(1.,.913,.826),.33+.45*volume);
	c=mix(c,steam,smoke*drift*mix(.13+.42*noon,.081+.073*noon,haze_cut)*pause*(1.-seek));
	vec2 ray=(UV-vec2(.496,.511))*aspect;
	float ray_gap=dot(ray,ray);
	float scatter=exp(-ray_gap*2.147)*pause*(1.-seek);
	c+=vec3(1.,.889,.71)*scatter*(.122*volume+.067*noon)*(.73+.27*cloud.a);
	c=mix(c,c*vec3(.861,.874,.942),1.-pause);
	c+=strike*(daylight*(.244*volume+.039)+.127*scattering);
	float dark=dot(d,d);
	c*=1.-dark*(.503-.317*pause+.174*shutter+.179*seek);
	c+=vec3(.006,.009,.017);
	// 明处的肩部、白羽和金叶仍有层次，超过纸白的少量高光再向上压缩。
	vec3 highlights=max(c-.731,vec3(.0));
	c=min(c,vec3(.731))+.303*(1.-exp(-highlights*3.626));
	c=mix(c,vec3(dot(c,vec3(.243,.683,.074))),.113);
	c=pow(max(vec3(.0),c),vec3(1.057,1.071,1.059));
	// 第一束光贴角膜反射扫过，两幅画面以同一个暗圆完成交接。
	float pupil=length((UV-aperture)*aspect);
	float revelation=smoothstep(6.163,landing.x,t); // 角膜与日蚀同心显影。
	float corner=length(max(aperture,1.-aperture)*aspect); // 偏轴画面最远一点也要盖过，右下角不能残留副眼。
	float rim=.11+1.01*revelation*revelation+max(.0,corner-1.063)*smoothstep(.808,1.,revelation); // 保持虹膜内圈的原有行程。
	float halo=1.-smoothstep(rim-.042,rim+.031,pupil);
	float fire=exp(-abs(pupil-rim)*17.)*sin(3.14159265*revelation);
	vec3 light=texture(beyond,UV).rgb;
	c=mix(c,light,halo*revelation);
	c+=vec3(1.,.841,.614)*fire*.273;
	c+=(stagger-.5)*.01;
	// 钟面先在瞳孔里接到远景的真实辉光。只有越过虹膜边缘的部分才逐步露出机台及卡槽。
	float boundary=smoothstep(.154,1.213,pupil); // 从天井到近景框架的景深差。
	float arrival=mix(landing.x-.237,landing.x-.037,boundary); // 向前推进的光环按同一景深接回前场。
	float inner_light=smoothstep(arrival,mix(landing.x+.069,landing.y,boundary),t); // 越靠近钟心，交接越缓。
	float edge=smoothstep(arrival+.039,arrival+.167,t); // 高反差的框架只短暂叠合，避免重影。
	float room=mix(inner_light,edge,smoothstep(.27,.539,pupil))*halo; // 依托遮光进度，侧边保留角膜。
	COLOR=vec4(c,smoothstep(.023,.513,t)*(1.-room));
}
