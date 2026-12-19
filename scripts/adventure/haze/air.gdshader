// 只取战场和角色的画面。近爆引发瞬时失焦，远侧雾墙折射微弱轮廓，种子卡在此层之后绘制。
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D frame : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float clock;
uniform float front;
uniform float whiten;
uniform float concussion;
uniform float veil;
uniform float toxic;
uniform float ember;
uniform float playing;
uniform float reduced;
uniform float redout;
uniform float sortie;
uniform int openings;
uniform vec4 lanes[8];
uniform vec4 incursion;
uniform int pieces;
uniform vec4 lamps[3];
uniform float opening;
uniform vec4 bed;
uniform int leaves[5];
uniform vec2 canopy_light;
uniform float story;
uniform sampler2D lens : filter_linear, repeat_disable;
uniform bool fouled;
uniform vec4 jolt;
uniform vec2 streak;
uniform vec4 burn;
uniform vec2 glare;
uniform int impacts;
uniform vec4 pressure[6];
uniform vec2 recoil;
uniform vec4 beacons[8];
uniform int signals;
// xy 为三叶草吹风的起点，z 为瞬时风力，w 为吹风经过的秒数。
uniform vec4 breeze;
#include "res://scripts/adventure/haze/lantern.gdshaderinc"

// 手摇探照灯在雨里截出真实方向的光柱。横向看清射手和掩体，前方烟尘较厚。
float searchlight(vec2 p,vec2 source,vec2 dest,float density,float width){
	vec2 along=dest-source;
	float u=dot(p-source,along)/max(.001,dot(along,along));
	float r=length(p-source-u*along);
	float span=.003+max(.0,u)*width;
	float core=1.-smoothstep(.19,1.,r/span);
	float edge=1.-smoothstep(.0,1.4,r/span);
	return (core*.39+.61*edge)*smoothstep(-.042,.021,u)*(1.-smoothstep(.862,1.153,u))*(.39+.86*density)*(.36+.64*exp(-u*2.7));
}
float luma(vec3 v){
	return dot(v,vec3(.259,.657,.084));
}

// 斜掠过头顶的机群。轴向的长影带过地表、植被和钢盔，暗处的雾和枪口留在光路前方。
float cast_plane(vec2 p, float lag, float h, float scale){
	float age=sortie-lag;
	vec2 q=(p-vec2(2.23-1.28*age,h+.465*age))/scale;
	float v=dot(q,vec2(-.94,.341));
	float u=abs(dot(q,vec2(.341,.94)));
	float fuselage=max(u-.031-.022*v,abs(v)-.31+u*.5);
	float wing=max(u-.439,abs(v-.079+.13*u)-.079+.093*u);
	float props=max(abs(min(abs(u-.124),abs(u-.249)))-.018,abs(v-.114+.149*u)-.084);
	float tail=max(u-.17,abs(v+.253+.11*u)-.038+.09*u);
	float edge=min(min(fuselage,wing),min(props,tail));
	return 1.-smoothstep(-.043,.049,edge);
}

// 玻璃上的泥水位于焦平面之前。按不规则的光圈采样，画面本身不做水波形变。
vec3 smear(vec2 p, vec2 radius) {
	vec3 c=texture(lens,p).rgb*1.6;
	c+=texture(lens,p+radius*vec2(.16,-.52)).rgb;
	c+=texture(lens,p+radius*vec2(-.34,.47)).rgb;
	c+=texture(lens,p+radius*vec2(-.49,-.31)).rgb;
	c+=texture(lens,p+radius*vec2(.51,.23)).rgb;
	c+=texture(lens,p+radius*vec2(-.24,-.912)).rgb;
	c+=texture(lens,p+radius*vec2(.883,-.53)).rgb;
	c+=texture(lens,p+radius*vec2(.32,.792)).rgb;
	c+=texture(lens,p+radius*vec2(-.92,.22)).rgb;
	return c/9.6;
}
void fragment(){
	vec2 glass=SCREEN_UV;
	float response=1.-reduced*.87;
	float alarm=smoothstep(-5.68,-5.015,sortie)*(1.-smoothstep(1.94,4.211,sortie));
	float engine=smoothstep(-2.34,2.496,sortie)*(1.-smoothstep(2.513,4.76,sortie));
	float passing=exp(-abs(sortie-2.58)*6.14);
	vec2 rumble=vec2(sin(clock*74.6)+sin(clock*32.)*.35,cos(clock*57.)+cos(clock*31.)*.46);
	rumble*=.00191*engine+.00623*passing;
	float angle=jolt.z*response;
	vec2 shake=(glass-.5)*vec2(1.77778,1.);
	float zoom=1.+response*(jolt.w+length(jolt.xy)*.93+abs(jolt.z)*.68);
	shake=mat2(vec2(cos(angle),sin(angle)),vec2(-sin(angle),cos(angle)))*shake/zoom;
	vec2 uv=.5+shake*vec2(.5625,1.)+response*(jolt.xy+recoil+rumble);
	uv=1.-abs(1.-abs(uv));
	vec2 p=vec2(uv.x*1.77778,uv.y);
	float t=clock*.0176;
	vec2 a=vec2(p.x,1.96*p.y);
	float cut=0.;
	float ridge=0.;
	float lightwave=.0;
	float eddy=texture(grain,p*2.21+vec2(t*3.1,-t)).r-.5;
	for(int i=0;i<impacts;i++){
		vec4 wave=pressure[i];
		float age=wave.w;
		float size=clamp(wave.z,.016,.67);
		// 爆风扯碎贴地雾，风口随横向气流向左拖长。仅移动雾的密度坐标。
		float gust=1.-exp(-age*11.3);
		vec2 d=(p-wave.xy)/size+vec2(.46*gust+.37*age,.121+.106*age);
		d.y*=1.63;
		d.y+=d.x*.229;
		float shear=texture(grain,p*4.48+vec2(t*6.7,age*-.064)).r-.5;
		float reach=length(d)+.69*eddy+.39*shear+.18*sin(6.71*d.y+age*3.);
		float fade=1.-smoothstep(.52,2.79,age);
		float gap=(1.-smoothstep(.38,1.81,reach/max(.07,gust)))*fade;
		cut=max(cut,gap);
		ridge+=gap*(.41+.84*abs(shear))*(1.-gap);
		a-=size*gap*gust*(vec2(-.82,-.28)+d*.69+vec2(shear,eddy)*.88);
		lightwave+=exp(-dot(d,d)*1.32-age*12.)*.74;
	}
	// 先从叶片附近抬起贴地湿雾，靠近风口的细丝被加速拉走，远处的雾墙随后退出。
	float gust_edge=.0;
	if(breeze.z>.0){
		vec2 delta=p-breeze.xy;
		float travel=max(.0,delta.x)*.29+abs(delta.y)*.24;
		float surge=breeze.w-travel+.071*eddy;
		float force=breeze.z*smoothstep(.0,.22,surge);
		float wisp=texture(grain,vec2(p.x*.93-breeze.w*2.81,p.y*9.32+eddy*.43)).r;
		a.x-=force*(.69+.32*wisp+.18*eddy);
		a.y+=force*(.11+.16*wisp-.28*delta.y);
		cut=max(cut,force*(.67+.32*wisp));
		gust_edge=force*(1.-smoothstep(.17,.42,surge))*smoothstep(.39,.81,wisp);
	}
	// 同一股风分三层通过阵地，大涡决定雾墙的推进位置，小涡只破开边缘。
	float coarse=texture(grain,a*.182+vec2(t,.17*t)).r;
	float medium=texture(grain,a*.515+vec2(t*2.33,-.19*t)+coarse*.144).r;
	float fine=texture(grain,a*1.59+vec2(t*3.2,.03*t)+medium*.091).r;
	float density=coarse*.54+medium*.33+fine*.13;
	float wall=smoothstep(front-.193,front+.191,p.x+(.54-density)*.68);
	float billow=smoothstep(.17,.81,density);
	float screen=smoothstep(.029,.326,p.y)*wall;
	float overrun=smoothstep(2.27,4.35,sortie)*(1.-smoothstep(6.87,9.86,sortie));
	float cover=clamp((.697+.49*billow)*screen,0.,.987)*veil;
	cover*=1.-alarm*(.48+.31*(1.-smoothstep(.146,.385,p.y)));
	cover*=1.-overrun*(.113+.52*(1.-smoothstep(.136,.481,p.y)));
	cover=clamp(cover*(1.-cut)+veil*ridge*billow*.41,.0,.996);
	cover=min(1.,cover+gust_edge*screen*veil*.36);
	// 湿雾沿灯光边缘回卷。由烟丝接住少量光，保留灯罩与背光士兵之间的反差。
	float curls=(medium-.5)*1.62+(fine-.5)*1.17+eddy*.88;
	vec2 glow=lantern_light(uv*vec2(1066.,600.),curls);
	float lamp_glow=glow.y*(.72+.34*billow)+cover*glow.x*(1.-glow.x)*(.22+.58*billow);
	cover*=1.-glow.x;
	float fire_signal=.0;
	for(int i=0;i<signals;i++){
		vec2 toward=(p-beacons[i].xy/600.)*vec2(1.,.761);
		float proximity=1.-smoothstep(.018,.148,length(toward));
		fire_signal+=proximity*cover;
		cover*=1.-.77*proximity;
	}
	// 喷流和履带只把本路的雾冲散，避免相邻未参战的枪手一并暴露。
	float jet_heat=.0;
	float clear_lane=.0;
	for(int i=0;i<openings;i++){
		vec4 src=lanes[i];
		vec2 d=(p*600.-src.xy)/vec2(src.z,src.w<.0?109.:92.);
		float beam=1.-smoothstep(.32,1.21,length(d)+.29*(density-.49));
		float cutout=beam*abs(src.w);
		clear_lane=max(clear_lane,cutout);
		if(src.w>.0)jet_heat=max(jet_heat,cutout*src.w);
	}
	cover*=1.-.979*clear_lane;
	// 爆炸后队列从冲开的雾墙里露出来，留着阵地两侧的烟。
	cover*=1.-incursion.x*(.69+.21*billow);
	float moment=clamp(concussion,0.,1.)*response;
	vec4 hit=burn*response;
	float depth=opening*smoothstep(.68,1.,p.y)*1.56;
	vec2 uv2=uv;
	float focus=depth+max(hit.y*2.41,moment*.93)+cover*1.46;
	vec3 rgb=textureLod(frame,uv2,focus).rgb;
	if(dot(streak,streak)>.00000026 && reduced<.5){
		// 压力方向上的短曝光拖影，回摆时反向，背景也沿真实运动方向失焦。
		vec2 delta=streak*(.76+.83*length(uv-.5));
		vec3 tow=textureLod(frame,uv2-delta*.21,focus).rgb;
		tow+=textureLod(frame,uv2-delta*.42,focus+.22).rgb;
		tow+=textureLod(frame,uv2-delta*.675,focus+.34).rgb;
		tow+=textureLod(frame,uv2-delta,focus+.52).rgb;
		rgb=rgb*.363+tow*.15925;
		rgb.r=mix(rgb.r,textureLod(frame,uv2+delta*.17,focus).r,.45*hit.w);
		rgb.b=mix(rgb.b,textureLod(frame,uv2-delta*.86,focus).b,.54*hit.w);
	}
	vec3 bloom=textureLod(frame,uv,3.6).rgb;
	vec3 scatter=textureLod(frame,uv,5.54).rgb;
	float value=luma(rgb);
	float shine=luma(scatter);
	// 乳剂暗部偏青，皮革和血保留红色；皮肤、植物、地表在同一束冷光下才变白。
	float foliage=smoothstep(.055,.283,rgb.g-rgb.b)*smoothstep(.25,.49,rgb.g);
	vec3 shade=mix(rgb,vec3(value),playing*(.146+foliage*.26));
	shade*=mix(vec3(1.),vec3(.783,.865,.881),playing*foliage*(1.-whiten*.52));
	shade+=vec3(.013,.033,.043)*(1.-smoothstep(.03,.27,value))*(.48+.62*playing);
	shade+=vec3(.028,.033,.041)*playing;
	shade+=vec3(.135,.026,.005)*ember*smoothstep(.061,.82,value);
	vec3 pale=mix(vec3(value),rgb,.62)*vec3(.98,1.065,1.098);
	vec3 col=mix(shade,pale,whiten*(.42+.22*playing));
	col+=vec3(.018,.027,.027)*whiten;
	// 以实际种植脚点确定湿泥高度，向伞灯方向取样得到窄亮边，保留原作眼睛的亮度。
	if(playing>.0 && bed.z>.0){
		vec2 pos=uv2*vec2(1066.,600.);
		vec2 grid=(pos-bed.xy)/bed.zw;
		ivec2 cell=ivec2(floor(grid+vec2(.5,.857)));
		if(cell.x>=0 && cell.x<11 && cell.y>=0 && cell.y<5 && (leaves[cell.y] & (1<<cell.x))!=0){
			vec2 plant=grid-vec2(cell);
			float size=1.-smoothstep(.76,1.,length((plant+vec2(.0,.353))*vec2(1.98,2.)));
			float saturation=max(max(rgb.g,rgb.r),rgb.b)-min(min(rgb.g,rgb.r),rgb.b);
			float pigment=smoothstep(.094,.294,saturation)*smoothstep(.126,.407,value);
			float leaf=playing*size*pigment;
			vec2 light=normalize(canopy_light-pos+vec2(.0,-.005));
			vec3 toward=textureLod(frame,uv2+light*vec2(.00207,.00378),.18).rgb;
			float edge_light=smoothstep(.135,.39,length(toward-rgb));
			float base=smoothstep(-.316,.031,plant.y+.135*(fine-.5));
			float top=clamp(-plant.y,0.,.87);
			vec3 leaf_color=mix(rgb,vec3(.899,1.,1.045)*value,.293+.15*whiten);
			leaf_color*=vec3(.776,.811,.844)*(.763+.47*top+.063*medium);
			leaf_color*=1.-.267*base;
			leaf_color=mix(leaf_color,vec3(.169,.131,.094)*(.62+fine),.41*base);
			leaf_color+=vec3(.81,.912,.932)*(.062+.18*whiten)*top;
			leaf_color+=edge_light*vec3(.78,.894,.98)*(.167+.34*whiten)*(.16+.97*top);
			leaf_color+=vec3(.233,.061,.024)*(fire_signal+ember*.24)*(.81+.62*plant.x);
			col=mix(col,leaf_color,leaf);
		}
	}
	float crush=1.-smoothstep(.084,.49,value);
	float red_heat=redout*(.76+.36*medium)*(1.-.39*smoothstep(.47,.95,p.y));
	float charcoal=smoothstep(.099,.411,value);
	float heat_mask=red_heat*(.52+.49*charcoal)*(1.-.59*smoothstep(.41,1.04,rgb.r-rgb.b));
	col*=mix(vec3(1.),vec3(1.12,.562,.469),heat_mask*.94);
	col+=vec3(.24,.026,.009)*heat_mask*(.86-.79*crush);
	// 强光只在亮物和雾中扩散，暗剪影保留黑位。
	col+=max(vec3(.0),bloom-.45)*(.22+.23*whiten);
	col+=scatter*smoothstep(.296,.89,shine)*(.163+.198*moment);
	if(sortie>.25 && sortie<8.2){
		float umbra=cast_plane(p,.421,-.19,1.16);
		umbra=max(umbra,cast_plane(p,1.51,.011,1.963));
		umbra=max(umbra,cast_plane(p,2.674,-.27,1.27));
		umbra=max(umbra,cast_plane(p,3.845,-.03,1.38));
		umbra=max(umbra,cast_plane(p,5.016,.06,1.31));
		col*=1.-umbra*(.491+.079*medium)*smoothstep(.159,.33,p.y);
	}
	float fumes=exp(-abs(uv.y-.273)*12.)*(.31+.8*medium)*playing;
	col+=vec3(.122,.175,.187)*fumes+vec3(.194,.057,.016)*ember*fumes;
	float glint=exp(-length((p-vec2(1.38,.215))*vec2(4.2,4.4)));
	float bank_light=1.-smoothstep(.178,.93,uv.y);
	vec3 cloud=mix(vec3(.054,.117,.153),vec3(.334,.439,.486),billow*.86+bank_light*.22);
	cloud+=vec3(.427,.195,.129)*glint*(.36+ember)*(.32+billow);
	cloud+=vec3(.181,.035,.009)*ember*(.49+.73*coarse);
	cloud+=vec3(.177,.189,.192)*min(1.,ridge)*(.49+fine);
	cloud+=scatter*.161+vec3(.361,.019,.006)*redout*billow;
	cloud=mix(cloud,cloud*vec3(.99,1.09,.62),toxic);
	col=mix(col,cloud,cover);
	if(jet_heat>.01){
		vec3 heat=vec3(.981,.239,.028)*jet_heat;
		col+=heat*(.12*.74*billow+.135*(1.-jet_heat));
		col.g+=.05*jet_heat*max(.0,bloom.r-bloom.g);
	}
	if(incursion.x>.0){
		float fireline=exp(-abs(.278+.039*eddy-p.y)*10.)*(.29+.71*billow);
		col+=incursion.x*(vec3(.392,.103,.017)*fireline+vec3(.17,.04,.005)*max(.0,bloom.r-.39)*playing);
	}
	// 镁弹先在探照灯之间炸开。架好的枪在实际瞄准方向上有独立的雨幕亮线。
	if(incursion.y>.0 && incursion.y<12.84){
		float sec=incursion.y;
		float starburst=smoothstep(.992,1.18,sec)*(1.-smoothstep(1.193,1.67,sec));
		float pulse=smoothstep(.119,.61,sec)*(1.-smoothstep(7.86,10.94,sec));
		float motor=sin(sec*.834);
		float top_beam=searchlight(p,vec2(1.49,.273),vec2(.741+.381*motor,.012),density,.192);
		top_beam+=searchlight(p,vec2(.47,.266),vec2(.945-.321*motor,-.047),density,.216);
		float brackets=.0;
		for(int i=0;i<pieces;i++){
			vec4 barrels=lamps[i]/600.;
			brackets+=searchlight(p,barrels.xy,barrels.zw,density,.108);
			brackets+=exp(-length((p-barrels.xy)*vec2(42.,36.)));
			brackets+=.517*exp(-length((p-barrels.zw)*vec2(6.9,17.)));
		}
		col=mix(col,col*vec3(.844,.938,1.07),pulse);
		col*=1.-.169*pulse*smoothstep(.261,.714,p.y);
		col+=vec3(.592,.832,1.)*pulse*(.647*top_beam+.537*brackets);
		col+=response*starburst*(vec3(.342,.428,.461)+bloom*.36);
	}
	if(incursion.z>.0 && incursion.z<11.){
		float sec=incursion.z;
		float code=(.639+.361*cos(15.03*sec))*(1.-smoothstep(3.28,6.14,sec));
		float rim=exp(-abs(p.y-.248+.047*eddy)*12.);
		col*=mix(vec3(1.),vec3(.78,.867,.861),code);
		col+=vec3(.436,.075,.024)*rim*code*(.446+billow);
	}
	if(incursion.w>.0 && incursion.w<7.93){
		float sec=incursion.w;
		float sail=smoothstep(.0,.467,sec)*(1.-smoothstep(4.58,7.93,sec));
		float shaft=searchlight(p,vec2(1.613,.164),vec2(.159+.619*cos(.617*sec),.49),density,.339);
		shaft+=searchlight(p,vec2(.16,.2),vec2(1.46-.466*cos(.796*sec),.663),density,.332);
		col*=mix(vec3(1.),vec3(.678,.785,.89),sail);
		col+=vec3(.227,.349,.474)*shaft*sail*(.8+.318*billow);
	}
	// 警报一响冷光被机群遮住，远壕火线在雾里充当背光，近处短暂失去色彩。
	if(alarm+overrun>.0){
		float far=1.-smoothstep(.142,.421,p.y+.074*eddy);
		float arc=exp(-abs(p.y-.226+eddy*.036)*16.);
		float search=1.-smoothstep(.0,.56,abs(p.x-1.813+(sortie<0.?(-sortie*.36):sortie*.643)+.216*p.y));
		float cold=alarm*(.71+.31*medium);
		col*=vec3(1.)-vec3(.526,.438,.38)*cold;
		col=mix(col,vec3(luma(col))*vec3(.74,.917,1.06),alarm*.42);
		col+=vec3(.173,.253,.321)*cold*far*search*(.184+.94*billow);
		col+=vec3(.411,.082,.026)*arc*(.26*cold+.64*overrun)*billow;
		col*=1.-passing*(.223+.13*medium)*smoothstep(.142,.415,p.y);
		vec2 drag=vec2(.019,.0015)*passing*response;
		if(passing>.096 && p.y<.468){
			vec3 blur=textureLod(frame,uv2+drag,1.16).rgb+textureLod(frame,uv2+drag*.44,1.).rgb;
			col=mix(col,blur*vec3(.49,.483,.484),.38*passing*(1.-smoothstep(.21,.468,p.y)));
		}
	}
	col+=vec3(.385,.233,.075)*lamp_glow*(1.-.68*whiten)+vec3(.375,.058,.012)*fire_signal;
	col+=vec3(.81,.598,.371)*lightwave*(1.-reduced*.7);
	// 近爆之前的短暂压暗留给下坠的尖啸，闪光后几帧只能辨认逆光中的黑物体。
	float brace=smoothstep(11.94,12.53,story)*(1.-step(12.55,story));
	col*=1.-.446*brace;
	float vig=dot(glass-.5,glass-.5);
	float hot=exp(-length((uv-glare)*vec2(2.38,1.59)));
	float bright=hit.x*mix(.71+.64*hot,.421+.94*hot*hot,playing);
	col*=1.+bright*1.78;
	col+=vec3(1.18,.913,.632)*bright*(.34+.66*hot)+scatter*bright*.36;
	col+=vec3(.48,.196,.094)*hit.w*hot*(.38+shine);
	col*=1.-(.54-.13*playing)*vig;
	col*=1.-hit.z*(.33+.58*smoothstep(.047,.387,vig));
	col=mix(col,vec3(luma(col)) * vec3(.91,1.,1.075),.31*hit.z);
	if(fouled){
		vec2 q=glass*vec2(1.77778,1.);
		vec2 wet=vec2(texture(grain,q*3.17).r,texture(grain,q*4.21+.428).r)-.5;
		vec2 loc=glass+wet*vec2(.009,.015);
		vec2 iris=vec2(.0082,.01458)*(1.+.58*hit.z+.34*wet.x);
		vec3 grime=smear(loc,iris);
		float thick=clamp(.896*grime.r+.877*grime.g,.0,1.);
		float damp=smoothstep(.013,.54,grime.b);
		float tint=smoothstep(.009,.24,grime.g);
		vec3 dirt=mix(vec3(.064,.039,.024),vec3(.287,.007,.004),tint);
		dirt*=.53+.65*(1.-thick)+.71*shine+wet.y*.437;
		vec3 stain=mix(vec3(.201,.129,.082),vec3(.435,.039,.012),tint);
		vec3 defocus=textureLod(frame,uv2+wet*.027,4.76).rgb;
		col=mix(col,defocus*(vec3(.453)+stain)+stain*.18,damp*.41);
		col=mix(col,dirt+stain*defocus*(1.-thick),pow(thick,.763)*1.02);
		col+=vec3(.083,.049,.031)*damp*(1.-thick)*shine;
	}
	float grainy=fract(52.982*fract(dot(FRAGCOORD.xy+floor(clock*23.),vec2(.06711056,.00583715))));
	col+=(grainy-.5)*(.024+.012*opening+.034*hit.z);
	COLOR=vec4(col,1.);
}
