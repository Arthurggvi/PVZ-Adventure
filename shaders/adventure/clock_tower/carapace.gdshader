// 织布机。月白厚釉、锻金刃口与退进眼窝的红色梭眼。
// 所有磨损都长在零件自身的坐标里，机体翻身时不会随视角滑动。
shader_type spatial;
render_mode cull_disabled, fog_disabled, ambient_light_disabled, specular_disabled;
#include "res://shaders/adventure/clock_tower/lancet.gdshaderinc"

uniform sampler2D nave : filter_linear, repeat_disable;
uniform vec4 window = vec4(.5,.225,.0,.0);
uniform vec3 spill = vec3(.4,.51,1.);
uniform float clock;
uniform float iris_light;
uniform vec3 mandible;
varying vec3 world_pos;

uniform float seconds;
uniform float pressure;
uniform float strike;
uniform vec3 stall; // 机芯遮光量、距最近一次卡齿的秒数、解除前余秒。
uniform float dying;
varying vec3 object_pos;
varying vec3 view_n;
varying flat int alloy;

void vertex(){
	object_pos = VERTEX;
	world_pos = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	// 足段沿骨轴拉伸。合并绘制后用完整实例变换的逆转置，保留各段原有的金属高光。
	view_n = mat3(VIEW_MATRIX) * transpose(inverse(mat3(MODEL_MATRIX))) * NORMAL;
	alloy = int(UV.x+.5);
}

float flecks(vec3 p){
	p = fract(p*vec3(.1031,.11369,.13787));
	p += dot(p,p.yxz+19.19);
	return fract((p.x+p.y)*p.z);
}

float stain(vec3 p){
	vec3 i = floor(p);
	vec3 a = fract(p);
	a = a*a*(3.-2.*a);
	vec2 t = vec2(1.,.0);
	return mix(
		mix(mix(flecks(i),flecks(i+t.xyy),a.x),mix(flecks(i+t.yxy),flecks(i+t.xxy),a.x),a.y),
		mix(mix(flecks(i+t.yyx),flecks(i+t.xyx),a.x),mix(flecks(i+t.yxx),flecks(i+t.xxx),a.x),a.y),a.z);
}

void fragment(){
	vec3 n = normalize(view_n);
	vec3 v = normalize(VIEW);
	if(dot(v,n)<0.) n=-n;
	vec3 p = object_pos*vec3(1.11,1.34,1.);
	float tooth = flecks(floor(p*112.));
	float wear = stain(p*14.3)+.362*stain(p*31.)+.14*tooth;
	float scratch = smoothstep(.91,.977,stain(p*vec3(11.,117.,65.))+.09*tooth);
	float ink = 1.-smoothstep(.025,.257,dot(n,v));
	vec3 r = reflect(-v,n);
	vec2 uv = window.xy;
	vec2 radius = vec2(.036,.065);
	// 拨过发光面的远处链条会截光，近处曲面按视线取到同一束真实窗光。
	vec3 scene = texture(nave,uv).rgb*.383;
	scene += texture(nave,uv+vec2(radius.x,.0)).rgb*.172;
	scene += texture(nave,uv-vec2(radius.x,.0)).rgb*.172;
	scene += texture(nave,uv+vec2(.0,radius.y)).rgb*.137;
	scene += texture(nave,uv-vec2(.0,radius.y)).rgb*.136;
	vec2 beam = (SCREEN_UV-uv)*vec2(1.7778,1.);
	float signal_level = min(1.3,dot(scene,vec3(.57,.792,.487)));
	float power = window.z*(.663+.587*signal_level);
	float optical = exp(-dot(beam,beam)*1.977);
	vec3 radiance = mix(spill,spill*.73+scene*.647,.682);
	float gilt = float(alloy==2||alloy==3||alloy==5||alloy==8||alloy==9||alloy==14);
	float enamel = float(alloy==0||alloy==1||alloy==7||alloy==15);
	float iron = 1.-max(gilt,enamel);
	float crest = max(.0,dot(n,normalize(vec3(-.64,.77,.371))));
	float terrace = smoothstep(.327,.493,crest+.081*wear);
	float side = clamp(.58+.432*n.y,0.,1.);
	float toothline = smoothstep(1.04,1.234,wear+scratch*.148);
	// 釉下的杂质与蚀斑固定在壳内，白釉只在边缘与外侧反射环境光。
	vec3 pigment = mix(vec3(.79,.842,.925),vec3(.971,.961,.898),.28+.43*crest);
	if(alloy==1) pigment*=.711;
	if(alloy==15) pigment*=.492;
	pigment = mix(pigment,vec3(.27,.173,.128),toothline*.364);
	pigment *= .962+.062*wear+.047*tooth+.041*scratch;
	pigment = mix(pigment,vec3(.116,.083,.114),iron);
	pigment = mix(pigment,vec3(1.,.607,.098),gilt);
	if(alloy==3) pigment+=vec3(.097,.131,.114);
	if(alloy==5||alloy==9) pigment*=vec3(.667,.527,.628);
	float ao = clamp(UV.y,.23,1.06);
	float depth = (1.-dying*.854)*(.56+.44*ao)*ao;
	float narrow = pow(1.-max(.0,dot(n,v)),2.);
	vec3 skylight = mix(vec3(.187,.217,.326),vec3(.103,.126,.249),window.w);
	vec3 fill = skylight*(.621+.784*side)+vec3(.316,.262,.228)*crest+.142*terrace;
	fill += vec3(.237,.086,.036)*max(.0,-n.y);
	fill += (scene*.197+radiance*.041)*optical;
	vec3 lamp = normalize(vec3(-beam*vec2(3.731,-3.731),-.74));
	float latch = smoothstep(.177,.839,dot(n,lamp));
	float halo = (1.-smoothstep(.0,.417,length(beam)))*.19;
	vec3 line = radiance*(narrow*latch*.628+halo)*power;
	// 经抛光的金边只留下窄窗与重锤的倒影，黑芯和白瓷保持各自的粗糙度。
	float rail = r.y+.267*r.x-.014*r.z;
	float flare = abs(dot(r,normalize(vec3(beam.x*2.04,-beam.y*1.753,.623))));
	vec3 reflected = texture(nave,clamp(.5+r.xy*vec2(.472,-.472),.009,.991)).rgb;
	vec3 gold = vec3(.369,.126,.027)+vec3(.508,.429,.072)*crest;
	gold += (.821+.263*sin(r.x*7.))*vec3(.632,.483,.246)*(1.-smoothstep(.004,.074,abs(rail-.479)));
	gold += pow(flare,36.)*.787*vec3(1.,.86,.472);
	gold += reflected*vec3(1.137,.763,.359)*.784;
	gold *= .887+.109*wear;
	vec3 color = mix(pigment*fill,gold,gilt*.907);
	color += reflected*enamel*.072;
	color *= 1.-ink*.687;
	color += line*(.413+.816*enamel);
	float lamp_eye = float(alloy>=10&&alloy<=13);
	if(lamp_eye>.5){
		float pulse = .5+.5*sin(TAU*seconds+object_pos.z*.77);
		vec3 ember = vec3(1.377,.053,.019);
		if(alloy==11) ember=vec3(1.656,.804,.479);
		if(alloy==12) ember=vec3(1.053,.178,.046);
		if(alloy==13) ember=vec3(.448,.006,.037);
		color = ember*(.767+.181*pulse+pressure*.532);
		pigment = vec3(.0);
	}
	if(alloy==24){
		// 竖瞳藏在玻璃凸面内。靠近时，十三齿的光阑收束到白热的中心。
		vec2 q = object_pos.xy-vec2(.166*sin(seconds*.746),.073*cos(seconds*.62));
		float d = length(q);
		float a = atan(q.y,q.x);
		float sector = .56+.44*cos(13.*a+.5*seconds);
		float cut = .449-.162*iris_light;
		float slit = length(vec2(q.x*2.36,q.y*.607));
		float rim = 1.-smoothstep(.039,.124,abs(d-.622));
		vec3 iris = vec3(1.263,.042,.041)*(.537+.362*sector+.386*rim);
		iris += vec3(1.27,.221,.031)*(1.-smoothstep(.0,.193,abs(slit-cut)));
		iris = mix(vec3(.077,.002,.007),iris,smoothstep(cut-.061,cut+.009,slit));
		iris += vec3(.907,.661,.244)*rim*step(.818,sector);
		iris += vec3(1.7,.931,.58)*exp(-53.*dot(q-vec2(-.29,.296),q-vec2(-.29,.296)));
		color = iris*(.44+iris_light);
		pigment=vec3(.0);
	}
	if(alloy==25){
		// 围绕赤色釉下点的冷边，依靠旋转时的凸面高光表现切磨宝石。
		float edge=pow(max(.0,dot(n,normalize(vec3(-.27,.692,.66)))),48.);
		color=vec3(.751,.014,.037)*(.56+.65*crest)+vec3(.681,.108,.053)*edge;
		pigment=vec3(.351,.008,.029);
	}
	if(alloy==27){
		// 受力丝的连续高光沿远足轮廓移动，主光转到另一侧时仍可辨认折角。
		color = mix(vec3(.471,.241,.114),vec3(1.156,.954,.692),.38+.53*crest+.158*cos(77.*object_pos.z-6.283*clock));
		pigment = vec3(.43,.263,.091);
	}
	// 热光照到短触肢和两把活动颚的内缘。近处反射出的是光阑的猩红色。
	vec3 offset = mandible-world_pos;
	float near_cavity = length(offset);
	float bounce = .34+.61*max(.0,dot(n,normalize(mat3(VIEW_MATRIX)*offset)));
	color += iris_light*vec3(.741,.031,.017)*bounce*exp2(-near_cavity*near_cavity*.279)*(1.-lamp_eye);
	if(oculus.y>.0){
		vec4 pane=lancet(world_pos);
		float beam=pow(max(.0,dot(n,normalize(vec3(-.44,.693,.673)))),9.);
		color+=pane.rgb*pane.a*(.027+.198*beam)*(1.-lamp_eye);
		pigment*=1.-.079*oculus.y+pane.a*.204;
	}
	color += strike*vec3(.294,.224,.146);
	float dark = stall.x*max(lamp_eye,float(alloy==24||alloy==25)); // 停摆中脱扣时仍保留暗红玻璃底色。
	color *= 1.-.89*dark;
	pigment *= 1.-.64*dark;
	if(stall.z>0.){
		// 制动冲击沿镶金传动件向足尖散开，复位的暖光从外侧返回机芯。
		float reach = min(near_cavity,13.); // 机壳和足节共用同一波面。
		float slip = reach-23.*stall.y; // 绕过卵腹后逐渐减弱。
		float latch_back = reach-42.*stall.z; // 回程光在复眼打开时抵达前额。
		float wave = exp2(-1.63*slip*slip);
		float return_wave = exp2(-.84*latch_back*latch_back);
		float edge = .15+.73*gilt+.34*narrow; // 釉面只在轮廓处接到少许辉光。
		color += edge*(vec3(.56,1.17,1.39)*wave+vec3(1.27,.633,.149)*return_wave);
	}
	// 光源的漫反射与投影由 light() 合成，装甲边沿不再被固定方向的假灯打平。
	EMISSION = color*depth;
	ALBEDO = max(vec3(.0),pigment*(.596+.351*optical)*depth*power);
	ROUGHNESS = mix(.78,.34,gilt);
	METALLIC = gilt;
}

void light(){
	vec3 n = normalize(view_n);
	if(dot(VIEW,n)<.0) n=-n;
	float cos_nl = dot(n,LIGHT);
	float bath = max(.0,cos_nl);
	float edge = 1.-clamp(dot(n,VIEW),.0,1.);
	float rim = smoothstep(.07,.86,edge)*smoothstep(-.119,.17,cos_nl);
	vec3 h = normalize(LIGHT+VIEW);
	float polished = 1.-smoothstep(.32,.77,ROUGHNESS);
	float peak = pow(max(.0,dot(h,n)),mix(12.,48.,polished));
	vec3 diffuse = ALBEDO*(.751*bath+.22*smoothstep(.16,.58,bath));
	vec3 luster = vec3(.34+.66*polished)*peak*.613+ALBEDO*rim*.857;
	vec3 radiance = mix(spill,vec3(1.,.926,.917),.212);
	DIFFUSE_LIGHT += (diffuse+luster)*radiance*ATTENUATION;
}
