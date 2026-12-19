// 井筒广角与校时台长焦共享光色，保持可种植面的投影和高频信息。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/adventure/clock_tower/pressure.gdshaderinc"

#include "res://shaders/adventure/clock_tower/meridian.gdshaderinc"
uniform vec4 bounds=vec4(.0,.0,1422.,800.); // 按机台标定的可见范围。
uniform sampler2D nave : filter_linear, repeat_disable;
uniform sampler2D engine : filter_linear, repeat_disable;
uniform sampler2D halo : filter_linear, repeat_disable;
uniform sampler2D veil : filter_linear, repeat_disable;
uniform float beat;
uniform vec4 vespers; // 噩梦层、月食、失速、击钟。
uniform float heat;
uniform float zenith;
uniform float drift;
uniform vec3 drive_left;
uniform vec3 drive_right;
uniform vec3 signal_tint;
uniform float astral;
uniform float dusk;
uniform vec3 sun_disc;
uniform vec3 solar_glass;
uniform float eclipse;
uniform float unfold;
uniform bool effects;
uniform bool empty;
uniform sampler2D mist : filter_linear, repeat_disable;
uniform vec4 heavens; // 井口指向、显现程度与第二食相。
uniform vec2 benediction; // 退场后重新见光的井底、空气中的余辉。
uniform vec4 objective; // 通过十三叶光阑时真实的画面中心、口径和对焦深度。
uniform vec4 rosette; // 窗心在承台画幅中的位置、碎裂秒和破口透光强度。
uniform vec4 summons; // 入场秒、蓄力、冲击与飞离。

float grain(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(.1031,.11369,.13787));
	q += dot(q,q.yzx+19.19);
	return fract((q.x+q.y)*q.z);
}
#include "res://shaders/adventure/clock_tower/wake.gdshaderinc"
#include "res://shaders/adventure/clock_tower/escapement.gdshaderinc"
#include "res://shaders/adventure/clock_tower/analepsis.gdshaderinc"
float beam(float x,float width) {
	return width/(width+x*x);
}
float shaft(float a) {
	float q = a*164.;
	float p = floor(q);
	float v = smoothstep(.0,1.,fract(q));
	return mix(grain(vec2(p,.618)),grain(vec2(p+1.,.618)),v);
}
// 按球心和视半径计算衍射带，不固定在屏幕中央。钟面的花窗和日冕共用镜头散射。
vec3 radiance(vec2 uv, vec3 disc, float ring) {
	vec2 p = (uv-disc.xy)*vec2(1.77778,1.)/max(.002,disc.z);
	float d = length(p);
	float a = atan(p.y,p.x)+.014*beat;
	float angle = a*.6214;
	float threads = .31*shaft(angle*.56)+.479*shaft(angle*.18)+.21*shaft(angle*.048);
	float rays = (.399+2.611*threads*threads)*pow(max(0.,1.-abs(d-ring)*.61),4.);
	float edge = beam(d-ring,.026);
	float far_edge = beam(d-ring,.417);
	float spot = pow(max(0.,sin(a*7.-beat*.29)),10.)*.30;
	float spokes = (.13+spot)*rays+edge*.272+far_edge*.106;
	return vec3(1.,.605,.182)*spokes+vec3(.47,.456,.337)*edge*.58;
}

// 镜头内只有受力的光源才有镜片衍射，角度与点光的实际位置一起投影。
float catch_glow(vec2 uv,vec3 src) {
	vec2 p = (uv-src.xy)*vec2(1.77778,1.);
	float r2 = dot(p,p);
	float aura = .00021/(.00021+r2)+.198*.0023/(.0023+r2);
	float thin = beam(p.y-.027*p.x,.0000029)*beam(p.x,.005);
	float star = beam(p.x+.116*p.y,.000005)*beam(p.y,.00076);
	return (.592*aura+.481*thin+.215*star)*src.z;
}

// 钟线上的日珥。离开窄缝以后不取丝线噪声，不为火星申请独立的屏幕纹理。
vec3 prominence(vec2 at,int i,float across,float overlap,float life){
	float gap=abs(across); // 沿法线量到真实受压边界的距离。
	float along=dot(at,vec2(-meridians[i].y,meridians[i].x)); // 沿刃口量到食心的距离。
	float t=division[i]; // 自己的十二秒时钟。
	float flow=effects?t:.0; // 精简设置下保留连续的日冕。
	float hot_side=smoothstep(-1.8,2.4,across); // 强侧覆盖宽的热焰，弱侧只有薄冷光。
	float hit=1.-smoothstep(.0,.62,t); // 首拍扩张一次，之后沉下。
	float glow=1.3+.97*overlap+hit*3.54; // 主光缝的半宽。
	float core=edge_lens(gap,glow*.62); // 锋面在近景的白金色发丝。
	float corona=edge_lens(gap,glow*3.51); // 比中心宽的散射。
	float fire=.0; // 沿热侧竖起的细丝。
	if(effects && gap<28. && across>.0){
		float u=along*.000613+flow*.0113; // 纵向熔流只跟随这一条钟线。
		float braid=.63*shaft(u*.521)+.37*shaft(3.4*u-.053*flow); // 大簇绒毛与短散发。
		float wing=braid*braid*(9.+19.*overlap+12.*hit); // 急侧相交以后日珥才攀高。
		fire=edge_lens(gap,1.3+wing)*(.32+.94*braid)*(1.-smoothstep(17.,28.,gap));
	}
	vec3 molten=mix(vec3(1.,.453,.104),vec3(1.27,.054,.019),overlap); // 双急侧的光组合为朱红。
	vec3 tint=mix(vec3(.341,.569,.976),molten,hot_side); // 暗侧的细银边和受压侧的热色分开。
	float fracture=edge_lens(across-2.81-.98*overlap,.69); // 棱镜错开的第二条光谱。
	float shoulder=1.-smoothstep(27.,49.,gap); // 只在实际作用面上显影。
	return life*shoulder*(vec3(1.08,.834,.593)*core+tint*(.315*corona+.536*fire)+molten*fracture*.37);
}

// 两声钟的交会处发生微型日食。最亮的钻石环永远朝向两个急侧的夹角。
vec3 occult(vec3 c,vec3 light,vec2 local,float both,float cover){
	float r=length(local); // 钟线交点在镜头中的实际距离。
	float t=division.y; // 单声时不出现第二个光源。
	float bloom=chime_light.w; // 开始的一次日冕呼吸。
	float radius=chime_light.z; // 从钟线中合拢。
	float gap=r-radius; // 日面内外分开收光。
	vec2 radial=local/max(.001,r); // 从交点射向本像素。
	vec2 normal=normalize(meridians[0].xy+meridians[1].xy); // 急侧夹角的平分线。
	float sun=clamp(.5+.5*dot(radial,normal),.0,1.); // 尖芒在背面熄灭。
	float ray=.0; // 糙面形成的短焰。
	if(effects && gap>-.8){
		float a=atan(local.y,local.x+.0001); // 只在食心周围计算极角。
		// 在极角接缝处收拢发丝，避免高频锯齿。
		float hair=shaft(.053*a+.029*t)*.55+shaft(a*.17-.037*t)*.28+shaft(.014*t+.019*a)*.17;
		hair=mix(hair,.412,smoothstep(2.96,3.14,abs(a)));
		ray=hair*hair*1.19;
	}
	float glow=edge_lens(gap,3.+(ray+sun*.311)*24.); // 由琥珀光丝叠出的外冕。
	float ring=edge_lens(gap,1.26+sun*.67); // 透过日面的白热弧。
	float ember=edge_lens(gap-3.91,.72); // 表镜里的绯红复像。
	vec2 gem=local-normal*radius; // 钻石环位置。
	float glint=edge_lens(length(gem),4.7)+.53*edge_lens(gem.y,1.36)*edge_lens(gem.x,26.); // 一处水平眩光。
	vec3 fire=mix(vec3(.999,.094,.037),vec3(1.19,.522,.12),sun*sun); // 从背光弧到钻石环逐级升温。
	vec3 shade=c*mix(vec3(.095,.073,.143),vec3(.756,.751,.832),cover)+vec3(.009,.004,.016); // 角色与弹道合成后，月面只轻压综合色。
	vec3 result=mix(shade,c,smoothstep(-1.71,.38,gap)); // 月面内保留植株的剪影与弹道。
	result+=fire*((.321+ray+.327*bloom)*glow*smoothstep(-3.,.0,gap)+.31*ember);
	result+=light*smoothstep(-.4,4.77,gap); // 两侧锋面在金环处汇合，不能把圆心照成白斑。
	result+=vec3(1.22,.995,.73)*(ring*(.65+.45*sun)+glint);
	return mix(c+light,result,both*(1.-smoothstep(63.,93.,r)));
}

void fragment() {
	vec2 uv = UV;
	vec2 p = uv-.5;
	vec2 gravity=vec2(.5,.291);
	vec2 optical=uv-gravity;
	vec2 axis_uv=uv;
	vec4 front=vec4(.0); // 零冲击时的默认折射和双色亮度。
	bool present=effects && (wave_count>0 || compression.x+compression.z+compression.w>.001); // 只在蓄力或冲击时对井壁追加取样。
	if(present){
		front=transmission(uv);
		axis_uv+=front.xy;
		vec2 inward=uv-fulcrum; // 相对焦点的径向偏移。
		axis_uv+=inward*compression.w*(.019+.037*dot(p,p));
	}
	if (vespers.z+vespers.w>.001) {
		// 只有远井发生视差与玻璃折射；攻击判定用的七行与 UI 不做采样偏移。
		float sweep=sin(beat*1.68+optical.y*7.22);
		axis_uv+=vec2(-optical.y*.5625,optical.x*1.77778)*(.019*vespers.z*sweep*(1.-benediction.x)+.011*vespers.w);
	}
	vec3 parting=vec3(.0); // 余光沿分区先后抵达。前两项为暮色、日光，末项为穿过机芯的侧光。
	vec3 opening=vec3(.0); // 裂隙内部从天空漏下来的日光，只进入井筒。
	if(effects && ((division.x>=.0 && division.x<1.84) || (division.y>=.0 && division.y<1.84))){
		vec2 site=bounds.xy+uv*bounds.zw; // 映射到落钟的同一平面。
		for(int i=0;i<2;i++){ // 交点附近保留两次夹角。
			if(division[i]<.0 || division[i]>1.84) continue;
			vec4 cut=incision(site,i); // 落钟冲击在井筒上的延长。
			float r=abs(cut.x); // 横过井壁的距离。
			float spring=cleft(cut.z); // 深处的梁随声张开，让出一道天光。
			float flap=smoothstep(-.012,.086,cut.z)*(1.-smoothstep(.43,1.264,cut.z)); // 短暂错开后归拢。
			vec2 n=meridians[i].xy; // 投影法线。
			vec2 d=vec2(-n.y,n.x); // 两半齿圈沿不同时间方向运动。
			float signed_load=sign(cut.x)*flap; // 锁止时不改变原景透视。
			axis_uv+=signed_load*(n*(27.*spring+3.7)+d*35.*log2(cut.w))/bounds.zw;
			float wedge=edge_lens(r,1.78+8.2*spring)+.297*edge_lens(r,63.); // 从井底到视线的漏光。
			float sun=step(.0,cut.x); // 走得更快的半侧先接通日照。
			float event=smoothstep(-.026,.142,cut.z)*(1.-smoothstep(.218,1.119,cut.z)); // 铺满两侧后退回本层时刻。
			parting+=vec3(1.-sun,sun,edge_lens(r,42.)*event)*event;
			opening+=mix(vec3(.423,.739,1.),vec3(1.,.711,.311),sun)*flap*wedge*(.364+1.661*spring);
		}
	}
	vec4 gust=vec4(.0); // 双翼两侧卷入的空气，先改变井壁的视差。
	if(effects && sweep_time.w>.001){
		gust=downwash(bounds.xy+uv*bounds.zw,axis_uv);
	}
	vec3 bg = texture(nave,axis_uv).rgb;
	// 近景清楚，后景轻微离焦。轮齿和吊轨在小屏幕上不与格线争夺焦点。
	if (effects) {
		vec2 d = vec2(.00067,.001184)*(1.+1.41*unfold);
		vec3 soft = texture(nave,axis_uv+d).rgb+texture(nave,axis_uv-d).rgb;
		soft += texture(nave,axis_uv+vec2(d.x,-d.y)).rgb+texture(nave,axis_uv-vec2(d.x,-d.y)).rgb;
		bg = mix(bg,soft*.25,.39+.39*smoothstep(.3,.62,uv.y));
	}
	if (effects && vespers.x>.001) {
		float force=vespers.z*(1.-benediction.x);
		if (force>.003) {
			vec2 pull=optical*.011*force;
			vec3 streak=texture(nave,axis_uv-pull).rgb+texture(nave,axis_uv-pull*2.).rgb;
			streak+=texture(nave,axis_uv-pull*3.).rgb+texture(nave,axis_uv-pull*4.).rgb;
			bg=mix(bg,streak*.25,.411*force);
			bg.r=mix(bg.r,texture(nave,axis_uv+pull*.46).r,.44*force);
			bg.b=mix(bg.b,texture(nave,axis_uv-pull*.51).b,.49*force);
		}
	}
	vec4 deck = texture(engine,uv);
	if (empty) { deck = vec4(0.); }
	vec2 axis = vec2(.37 + drift*.5 + .049*sin(beat*.082),-.61);
	float a = (uv.x-axis.x)/(uv.y-axis.y);
	vec3 air = mix(vec3(.193,.514,.71),vec3(1.,.355,.107),heat);
	air = mix(air,vec3(.47,.13,.961),dusk*.813);
	air = mix(air,vec3(.574,.221,.347),astral*.744);
	air = mix(air,vec3(1.,.772,.46),zenith*.84);
	if (effects) {
		float dust = .19*shaft(a*1.72)+.32*shaft(a*.42)+.49*shaft(a*.16);
		float ray = beam(a-.183,.061)*(.37+.81*dust*dust);
		bg += air*(.481*ray+.046*dust)*pow(1.-uv.y,2.);
	}
	if (effects && astral>.002) {
		vec2 bias = (uv-sun_disc.xy)*vec2(1.77778,1.)/max(.002,sun_disc.z);
		float radius = length(bias);
		float fire = smoothstep(.842,.976,radius);
		float flash = pow(1.-fract(beat),4.);
		bg += radiance(uv,sun_disc,1.)*(.33*astral+eclipse*(.773+flash*.284))*fire;
		float flare = beam(bias.y-.165*bias.x,.0014)*beam(abs(bias.x)-1.003,1.26);
		bg += vec3(.611,.774,1.)*eclipse*eclipse*flare*.487*fire;
	}
	if (effects && zenith>.002) {
		float rim = length((uv-solar_glass.xy)*vec2(1.77778,1.))/max(.002,solar_glass.z);
		bg += radiance(uv,solar_glass,1.032)*zenith*.429*smoothstep(.91,1.129,rim);
	}
	if (vespers.x>.001) {
		vec3 glass_color=mix(vec3(.26,.073,.777),vec3(.911,.619,.37),vespers.y);
		float vault=length(optical*vec2(1.77778,1.));
		bg*=mix(vec3(.838,.815,1.064),vec3(.963,.967,.991),vespers.y);
		bg+=glass_color*(.075+.166*vespers.w)*exp(-2.347*vault);
		bg+=vec3(.003,.011,.027)*vespers.z;
		if(effects && vespers.z>.0){
			// 几何环和每一次反射都是井筒的采样，不能与近台上的指针一起扭曲。
			deck.r=mix(deck.r,texture(engine,uv+optical*.0054).r,vespers.z*.277);
			deck.b=mix(deck.b,texture(engine,uv-optical*.0059).b,vespers.z*.279);
		}
	}
	float vg = dot(p,p);
	bg *= (1.-.92*vg)*(1.-.492*unfold);
	// 变形时收暗井壁，托盘的阴影面衬出冷色逆光，底部机架仍在原处。
	vec2 center = (uv-vec2(.482,.463))*vec2(1.778,1.);
	bg += unfold*vec3(.042,.109,.17)*beam(length(center)-.277,.01);
	vec3 shafts=vec3(.0);
	if(heavens.z>.0){
		vec4 cloud=texture(mist,uv+.613*front.xy); // 前方空气使雾柱偏移小于远处井壁。
		float rise=heavens.z;
		float down=heavens.w;
		vec2 delta=(uv-heavens.xy)*vec2(1.7775,1.);
		float rad=length(delta);
		float cover=smoothstep(.093,.34,rad);
		float flare=(1.-smoothstep(1.17,2.216,summons.x))+.211*summons.y+.431*summons.z;
		float body=rise*(1.-.884*down)*(.569+.177*flare);
		float intensity=clamp(.412+.447*cover+.099*flare,.0,1.);
		vec3 whiten=vec3(.981,.871,.747);
		// 远景尚可辨识出钟面、廊柱和机械层，不让云遮住时间预告。
		vec3 skyline=mix(bg,vec3(dot(bg,vec3(.237,.664,.099))),.312);
		skyline=skyline*(1.-cloud.a*intensity)+cloud.rgb*intensity;
		skyline+=whiten*exp(-rad*2.92)*.117;
		bg=mix(bg,skyline,clamp(body*smoothstep(.039,.231,rad),.0,1.));
		vec3 low=vec3(.058,.064,.123);
		deck.rgb=mix(deck.rgb,deck.rgb*vec3(.969,.977,1.021)+low*.167*deck.a,rise*(1.-down*.713));
		if(effects){
			// 沿入射光心回看真实的遮挡物；主翼张开时光柱会被长羽分开。
			float jitter=grain(floor(uv*vec2(1422.,800.)));
			vec2 to_source=heavens.xy-uv;
			float rays=.0;
			for(int j=0;j<15;j++){
				float u=(float(j)+jitter)*.042;
				vec2 tap=uv+to_source*u;
				rays+=(1.-texture(engine,tap).a)*(.63+u);
			}
			rays*=.072;
			shafts=rise*mix(whiten,vec3(1.,.758,.436),down)*exp(-rad*2.157)*(.199+.228*flare)*rays;
		}
	}
	// 环窗和层云先失去直射光，能量沿轮齿、翼隙泄回。暗部留出棋盘边界。
	if(present){
		vec2 toward=(uv-fulcrum)*vec2(1.7775,1.); // 瞳心到当前片元的同尺度方向。
		float reach=length(toward); // 距瞳心的投影距离。
		float side=clamp(vg*3.64,.0,1.); // 边缘受暗角影响的程度。
		float curtain=compression.x+.427*compression.z; // 收翼和凝视时被挡住的日光。
		float airlight=front.z+front.w; // 光在空气中散射的总强度。
		float dusk_weight=curtain*(.29+.424*side); // 井缘比画面中心压暗更多。
		float withdrawal=.441*compression.w; // 回拨时短暂收走背景亮度。
		bg*=max(.154,1.-dusk_weight-withdrawal);
		shafts*=1.-.613*compression.x+.924*compression.y+1.31*compression.z;
		vec3 gold=vec3(1.,.694,.393); // 沿铜壁返回的暖光。
		vec3 silver=vec3(.46,.739,1.); // 从深井迎上的冷光。
		vec3 lit=gold*front.z+silver*front.w; // 当前位置混合后的色光。
		if(airlight>.002){
			// 经压缩空气看向另一侧的拱架。仅沿压力梯度分裂远端高光。
			vec2 slip=front.xy*1.147; // 压缩造成的视差。
			vec3 refraction=texture(nave,axis_uv+slip).rgb; // 沿正向位移取样的远景。
			vec3 shadow=texture(nave,axis_uv-slip*.683).rgb; // 反向稀疏带里的远景。
			bg+=max(refraction-shadow*.72,vec3(.0))*lit*.49;
			bg+=lit*(.073+.338*bg);
		}
		if(compression.w>.001){
			vec2 pull=(uv-fulcrum)*compression.w*.026; // 回拨时从两侧向瞳心收拢。
			vec3 before=texture(nave,axis_uv+pull).rgb; // 向外侧采样的前影。
			vec3 after=texture(nave,axis_uv-pull).rgb; // 向内侧采样的后影。
			bg+=silver*compression.w*(.297*before+.207*after+.033);
		}
		float arc=atan(toward.y,toward.x+.00001); // 绕瞳心的方位角。
		float scatter=.183*shaft(.038*arc)+.487*shaft(.13*arc)+.33*shaft(.517*arc); // 不同宽度的翼隙漏光。
		float passing=smoothstep(.026,.193,reach)/(1.+reach*1.61); // 抑制瞳面中心和极远边缘。
		float radiance=pow(scatter+.062,3.)*passing; // 羽隙中较窄的直射光。
		float beam_light=compression.z*(.579+.863*radiance); // 三束光持续照射时的亮度。
		float surge=compression.y; // 冲击瞬间的全局亮度包络。
		vec3 temperature=mix(vec3(.986,.842,.693),silver,clamp(front.w+.63*compression.w,.0,1.)); // 冷光随倒转和坠落加强。
		bg+=temperature*(.074+.173*side)*surge+gold*beam_light*.094;
		shafts+=temperature*(.391*surge+.223*compression.z)*radiance*(1.-.783*deck.a);
		deck.rgb*=1.-(.076+.131*side)*curtain+.117*surge;
		deck.rgb+=deck.a*(.021*surge*temperature+.019*lit);
	}
	if(benediction.x>.0) {
		vec2 q=(uv-heavens.xy)*vec2(1.7775,1.);
		float distance_to_sun=length(q);
		float sky=exp(-3.56*distance_to_sun);
		float light=benediction.x;
		float air=light*benediction.y;
		vec3 sun=vec3(.989,.846,.713);
		bg=mix(bg,bg*vec3(.861,.931,1.023)+vec3(.048,.066,.099),light);
		bg+=sun*(.047*light+.376*air)*sky;
		shafts*=1.-.936*light+1.09*air;
		// 只在和太阳重合的翼面上包入眩光，台面与 HUD 仍能读出明暗。
		shafts+=sun*air*(.075*sky+.563*exp(-49.*distance_to_sun*distance_to_sun));
		shafts+=sun*.27*light*exp(-2208.*distance_to_sun*distance_to_sun);
	}
	if(parting.x+parting.y>.001){
		// 两侧的空气分别进入暮色与白昼。甲板和羽毛仍保留本身的受光与遮蔽。
		vec3 daylight=mix(vec3(.411,.601,.921),vec3(1.212,.852,.573),parting.y/(parting.x+parting.y)); // 同一像素处按抵达时间加权。
		float travel=min(1.,parting.x+parting.y); // 两条分界的重叠处不过曝。
		bg*=mix(vec3(1.),daylight,travel);
		shafts*=mix(vec3(1.),daylight*daylight,travel);
		deck.rgb*=mix(vec3(1.),daylight,.432*travel);
		deck.rgb+=daylight*parting.z*deck.a*(.128+.396*deck.rgb);
	}
	if(effects && rosette.w>.0){
		vec2 gap=bounds.xy+uv*bounds.zw-rosette.xy; // 由锁石所在的破口向外投射。
		float radius=length(gap); // 相对破口的距离。
		float angle=atan(gap.y,gap.x+.0001); // 夕阳穿过窗棂的方向。
		float surge=exp(-4.43*abs(rosette.z-.117)); // 首次断裂后短暂的强曝光。
		float blast=rosette.w*exp(-radius*.00221); // 逆光穿过井内悬尘。
		float spoke=.235*shaft(angle*.321)+.332*shaft(angle*.81)+.433*shaft(angle*.096); // 细密的尘雾透光层。
		vec2 source=(rosette.xy-bounds.xy)/bounds.zw; // 与后拱同一视锥中的光源。
		float visibility=.0; // 在落石和破裂的尖券之间采样实际空隙。
		for(int j=0;j<9;j++){ // 稍微偏移采样间距，避免空隙产生相等宽度的条纹。
			float u=(float(j)+.52)/9.; // 向光源移动的比例。
			vec4 occluder=texture(engine,mix(uv,source,u*(1.56-.56*u))); // 透明部分为天光通道。
			visibility+=(1.-occluder.a)/9.;
		}
		vec3 sun=mix(vec3(.988,.871,.611),vec3(1.,.615,.341),vespers.z); // 金色破口在失速时转向炽铜。
		float beam_width=1.+.367*spoke+.452*sin(13.*angle+.369); // 经过十三道放射肋后的角度分布。
		float caustic=blast*visibility*beam_width*(.216+.632*surge); // 光束被悬空碎片逐一挡住。
		float leak=blast*(.26+.548*surge)*exp(-.000016*radius*radius); // 最靠近拱心的焦散。
		bg*=1.-rosette.w*(.176+.217*(1.-visibility));
		bg+=sun*(leak+.13*blast);
		deck.rgb*=1.-rosette.w*.183*(1.-visibility);
		shafts+=sun*(caustic*(1.-deck.a*.712)+leak*(.226+.196*surge));
	}
	if(effects && objective.w>.0){
		vec2 local=(uv-objective.xy)*vec2(1.7778,1.); // 以垂直画幅为单位的真实镜像距离。
		float pupil=length(local)/max(.0001,objective.z); // 光阑接近以后从中心向外合焦。
		float focal=objective.w*(1.-smoothstep(.713,1.423,pupil)); // 井壁继续保留运动拖影。
		vec3 glass=texture(nave,axis_uv).rgb; // 移动快门后方的角膜进入清晰焦平面。
		bg=mix(bg,glass*vec3(1.067,1.053,1.031),.923*focal);
		bg*=1.-objective.w*(.434*(1.-focal));
		shafts*=1.-.944*focal;
		deck.rgb*=1.-.126*objective.w;
	}
	if(gust.w>.0 || gust.x>.0){
		bg*=1.-gust.w; // 翼影先过天井。
		deck.rgb*=1.-.732*gust.w; // 台面只受反光，不让判定脚点错位。
		shafts=shafts*(1.-.681*gust.w)+gust.rgb*(1.-.293*deck.a);
	}
	// 阴影跨过井筒、远钟和高窗时，借用当前的合成层。引擎纹理中还含有角色，不做整体滤色。
	bool sounding=chime_light.x+chime_light.y>.0; // 没有鸣钟时整段跳过。
	vec2 anchor=bounds.xy+uv*bounds.zw; // 还原战场像素，镜头震动与手势不影响脚点判定。
	vec2 cuts=vec2(.0); // 只在钟声中求值。
	vec2 life=vec2(.0); // 两片阴影独立消退。
	float both=.0; // 两个黑体同时遮住光源的时段。
	float border=1.; // 受影响的实际边界。
	if(sounding){
		cuts=field_distance(anchor);
		life=chime_light.xy;
		both=life.x*life.y;
		border=field_border(anchor);
		vec2 night=life*smoothstep(vec2(-41.),vec2(29.),cuts); // 背景隔着空气形成半影。
		float black=night.x*night.y; // 双重阴影向远井延伸。
		float veil_strength=.12*max(life.x,life.y)+.41*max(night.x,night.y)+.383*black;
		float grey=dot(bg,vec3(.246,.679,.075)); // 熄灭的是环境中的暖色光源。
		vec3 cold=grey*vec3(.796,.84,.963); // 钟楼原有线条仍然可见。
		bg=mix(bg,cold,veil_strength)*(1.-.65*veil_strength);
		bg+=black*vec3(.109,.006,.008)*(.27+grey);
		shafts*=1.-.774*veil_strength;
	}
	vec3 c = (bg+opening)*(1.-deck.a)+deck.rgb+shafts; // 裂隙只穿过井壁，台面和飞翼按真实覆盖率遮住开口。
	if (effects) {
		vec3 scatter = texture(halo,uv).rgb;
		vec3 wide = texture(veil,uv).rgb;
		c += (.242*scatter+.397*wide) * (1.-deck.a*.62)*(1.-unfold*.364)*(1.-.836*objective.w);
		c += air*.036*beam(a-.18,.016)*pow(1.-uv.y,2.);
		if (!empty && drive_left.z+drive_right.z>.015) {
			c += signal_tint*(catch_glow(uv,drive_left)+catch_glow(uv,drive_right));
		}
	}
	if(effects && winding.z>.0){
		c=reverse_light(c,uv,deck.a);
	}
	c = max(c-vec3(.015,.025,.026),vec3(0.));
	c = pow(c,vec3(1.033,1.064,1.047));
	c *= mix(vec3(1.,1.015,1.024),vec3(1.021,.992,1.),heat);
	c += vec3(.008,.014,.032);
	c *= 1.-.82*vg;
	c = mix(c,vec3(dot(c,vec3(.265,.68,.055))),.036);
	c *= mix(vec3(.976,1.,1.),vec3(1.,.975,.951),heat);
	c += (grain(floor(uv*vec2(1920.,1080.)))-.5)*.016;
	if(benediction.x>.0){
		// 眼睛适应强光后逐渐看清底面的刻痕。压暗的是远端高光，不影响棋盘和角色的颜色。
		vec3 bright=max(c-.763,vec3(.0));
		vec3 detail=min(c,vec3(.763))+.236*(1.-exp(-bright*4.154));
		c=mix(c,detail,(1.-deck.a)*benediction.x*(1.-benediction.y));
	}
	float hot=max(present?compression.y:.0,rosette.w); // 强光穿过破窗时也压住高光，保留碎片的暗色。
	if(hot>.0){
		// 闪光穿过纹饰时只收高光肩部，保留拱心石和日蚀边缘的综合色温。
		float high=max(max(c.r,c.g),c.b); // 最亮通道决定肩部压缩幅度。
		float excess=max(.0,high-.723); // 只压缩超过阈值的高光。
		float shoulder=.723+.297*(1.-exp(-3.37*excess)); // 连续收束高光，保留明暗层次。
		c*=mix(1.,shoulder/(.723+excess),smoothstep(.0,.711,hot));
	}
	if(sounding && border<.0){
		vec2 local=anchor-division.zw; // 交点无需对齐棋盘中心。
		float seal=1.-smoothstep(-19.,.0,border); // 受力边界内收，止于实际接驳处。
		vec3 light=vec3(.0); // 仅向切面投射薄光，避开全屏叠图和屏幕抓取。
		for(int i=0;i<2;i++){
			if(life[i]>.0 && abs(cuts[i])<49.){
				float peer=life[1-i]*smoothstep(-5.,5.,cuts[1-i]); // 面向两道急侧的两条半线。
				light+=prominence(local,i,cuts[i],peer,life[i]);
			}
		}
		light*=seal;
		if(both>.0 && dot(local,local)<8649.){
			c=occult(c,light,local,both,deck.a);
		}else{
			c+=light;
		}
	}
	COLOR = vec4(c,1.);
}
