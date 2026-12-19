// 金丝、瓦蓝铁和玻璃珐琅。表面各自雕好倒角和遮蔽，反光栏杆随刚体的法线转动。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

uniform float seconds;
uniform float pressure;
uniform float night;
uniform float plunge;
uniform bool sanctum; // 井壁的冷珐琅与天象只染本层，不波及游戏中的机械构件。
uniform float freefall;
uniform float strike;
uniform bool falling_debris; // 前拱坠落的断口掠过高空日照，带着表面红热。
uniform vec2 shear; // 第十三枚锁石的破断时钟和开关，只给后拱材质。
varying flat float lag; // 从锁石到各拱肩的传力延迟。
uniform float dying;
uniform float distant;
uniform vec2 concussion; // 碰撞方向与钟舌触壁后的秒数。其余构件使用零。
varying vec3 local_pos;
varying vec3 world_pos;
varying vec3 view_n;
varying flat int tint;

void vertex() {
	lag=abs(MODEL_MATRIX[3].x-.289)*.01059;
	tint = int(UV.x+.5);
	local_pos = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	view_n = mat3(VIEW_MATRIX)*MODEL_NORMAL_MATRIX*NORMAL;
}

float dust(vec2 pt) {
	vec3 p = fract(pt.xyx*vec3(.1031,.11369,.13787));
	p += dot(p,p.yzx+19.19);
	return fract((p.x+p.y)*p.z);
}

float glint(float x, float w) {
	return exp2(-x*x/w);
}

// 楔石凿口比烤漆更能吸光。只在断裂拱顶的石面上求连续纹理。
float strata(vec2 p){
	vec2 v=floor(p);
	vec2 w=smoothstep(vec2(.0),vec2(1.),fract(p));
	return mix(mix(dust(v),dust(v+vec2(1.,0.)),w.x),
		mix(dust(v+vec2(.0,1.)),dust(v+1.),w.x),w.y);
}

void fragment(){
	vec3 v = normalize(VIEW);
	vec3 n = normalize(view_n);
	if(dot(v,n)<.0){n=-n;}
	vec3 r = reflect(-v,n);
	float edge = 1.-clamp(dot(n,v),.0,1.);
	vec3 sky = normalize(vec3(-.41,.77,.603));
	vec3 light = mix(vec3(1.,.91,.751),vec3(.929,.765,1.05),night);
	vec3 moon = mix(vec3(.33,.669,1.12),vec3(1.1,.315,.399),plunge);
	if(sanctum){
		moon=mix(moon,vec3(1.162,.937,.646),plunge);
		moon=mix(moon,vec3(.623,.764,1.164),freefall);
		light=mix(light,vec3(1.012,.927,.847),plunge);
	}
	vec3 c = vec3(.092,.119,.179);
	float metal = .84;
	float emit = .0;
	if (tint==1) c=vec3(.257,.342,.464);
	else if(tint==2) c=vec3(.743,.423,.126);
	else if(tint==3) c=vec3(1.,.762,.357);
	else if(tint==4) c=vec3(.027,.167,.244);
	else if(tint==5) c=vec3(.508,.227,.121);
	else if(tint==6){c=vec3(.042,.02,.046);metal=.24;}
	else if(tint==7){c=vec3(.918,.813,.618);metal=.43;}
	else if(tint==8){c=vec3(.844,.039,.084);emit=.197;}
	else if(tint==9) c=vec3(.274,.033,.091);
	else if(tint==10){c=vec3(1.4,.192,.054);emit=.66+.24*cos(seconds*TAU)+.86*pressure;}
	else if(tint==11){c=vec3(.08,.91,1.3);emit=.77;}
	else if(tint==12){c=vec3(1.24,1.12,.723);emit=.72;}
	else if(tint==13){c=vec3(1.,.92,.736);metal=.29;}
	else if(tint==14){c=vec3(1.,.62,.176);emit=.76;}
	else if(tint==15){c=vec3(.557,.245,1.);emit=.58;}
	else if(tint==16){c=vec3(.982,.918,.832);metal=.294;}
	else if(tint==17){c=vec3(.826,.647,.358);metal=.67;}
	else if(tint==18){c=vec3(.713,.765,.846);metal=.363;}
	else if(tint==19){c=vec3(.116,.077,.224);metal=.43;}
	else if(tint==20){c=vec3(.087,.37,.611);emit=.43;}
	else if(tint==21){c=vec3(1.2,.877,.51);emit=.47;}
	else if(tint==22){c=vec3(.308,.858,1.2);emit=.89;}
	else if(tint==23){c=vec3(.41,.068,.269);emit=.19;}
	if(tint==28){
		// 铸铜钟的车纹沿腹部回转，氧化层在凹处堆积；下缘保留钟锤擦出的亮铜。
		float angle=atan(local_pos.y,local_pos.x); // 沿钟身的周向角。
		float z=local_pos.z; // 从铜钟腰部量起的高度。
		vec2 uv=vec2(angle*1.59155,z); // 把车纹绕回钟腹。
		float oxide=strata(uv*2.71+strata(uv*7.135)); // 凹处不均匀的铜绿。
		float lathe=strata(uv*vec2(.783,63.17)); // 横向车刀痕。
		float dirt=.56*oxide+.218*lathe+.222*strata(uv*21.287); // 氧化与磨损的交界。
		float wear=smoothstep(.407,.823,dirt); // 露出铜质的比例。
		c=mix(vec3(.246,.123,.075),vec3(.849,.555,.208),.414*wear+.481*lathe);
		c=mix(c,vec3(.096,.22,.201),.67*smoothstep(.634,.774,dirt));
		metal=.761-.39*wear;
		float time=concussion.y; // 钟锤触壁后经过的秒数。
		if(time>=.0 && time<.659 && abs(concussion.x)>.1){
			float along=acos(clamp(cos(angle)*concussion.x,-1.,1.)); // 从撞点沿短弧传播的夹角。
			float wave=(along*.469+.191*abs(z+1.486))-time*6.737; // 同时沿钟腰和上下壁传播的波峰。
			float glimmer=exp2(-39.*wave*wave)*exp(-4.184*time); // 铜壁余振的镜面亮带。
			c+=vec3(1.,.668,.298)*glimmer;
			emit+=glimmer*.369;
		}
	}
	if(tint==24 || tint==25){
		vec2 grain_uv=local_pos.xy+vec2(.451,-.793)*local_pos.z;
		float plate=strata(grain_uv*vec2(4.857,10.763));
		float chip=strata(grain_uv*31.461+2.43*plate);
		float pit=smoothstep(.119,.419,chip);
		vec3 base=mix(vec3(.29,.221,.226),vec3(.892,.739,.611),.52*plate+.48*chip);
		c=base*mix(.493,1.,pit)*(tint==24?1.14:.768);
		metal=.128;
	}
	if(tint==11 || tint==22 || tint==12 || tint==21){
		vec3 lamp=sanctum?mix(vec3(1.496,.911,.452),vec3(1.441,.677,.211),freefall):vec3(1.418,.249,.074);
		c=mix(c,lamp,plunge*.92);
		emit += .37*pressure+.1*sin(seconds*TAU);
	}
	// 三段不同宽度的反光带揭示断面，暗部保留井壁的深蓝天光。
	float sun = max(.0,dot(n,sky));
	float rim = max(.0,dot(n,normalize(vec3(.713,.411,-.397))));
	float rail = r.y+.178*r.x-.14*r.z;
	float longitudinal = .5+.5*cos(atan(r.x,r.z)*14.+world_pos.y*.09);
	float high = pow(max(.0,dot(r,sky)),27.)+.366*pow(max(.0,dot(r,sky)),5.);
	float windows = glint(rail-.46,.0143)*(.45+.62*longitudinal)+.867*glint(rail+.66,.0037);
	float roll = glint(rail-.006,.00181)*.327+.38*max(.0,r.y);
	vec3 reflection = (light*high+moon*windows*.49+light*roll)*metal;
	float occ = clamp(UV.y,.22,1.22);
	float grain = dust(floor(local_pos.xy*201.+local_pos.z*15.))-.5;
	vec3 color = (vec3(.359,.352,.434)+light*sun*.651+moon*.36*rim)*c*occ;
	color += reflection * mix(vec3(.42),c,.745)*occ;
	color += high*vec3(.271,.235,.209)*metal+moon*pow(rim,3.)*.59;
	color += c*emit+grain*.024;
	color *= 1.-.56*pow(edge,3.);
	color += edge*edge*moon*.13;
	if(sanctum && freefall>.001){
		// 深井里交替掠过的金廊与淬蓝井壁只在近处有硬光，远端在井心层层融入空气。
		float range=length(VERTEX);
		vec3 haze=mix(vec3(.049,.068,.124),vec3(1.,.547,.226),smoothstep(124.,301.,range));
		float breeze=.5+.5*cos(atan(world_pos.x,world_pos.z+27.)*13.+.114*seconds);
		float band=.417+.561*breeze;
		vec3 facing=mix(vec3(.434,.496,.653),vec3(1.,.784,.647),metal*.69);
		vec3 cool=color*facing*band+(.135+.361*high)*moon*edge*rim;
		cool+=vec3(.967,.663,.391)*max(.0,emit*.461+.319*high);
		// 远处的采光窗逐层埋进井底的日晕，近处保留铅框投下的窄阴影。
		if(tint==26){
			float elevation=clamp(-local_pos.z*.04,.0,1.);
			float a=atan(world_pos.z+27.,world_pos.x);
			float sunward=.5+.5*cos(a*3.+.069);
			float lamps=.28+.716*pow(.5+.5*cos(a*5.-.187),2.);
			vec3 pane=mix(vec3(.177,.409,.854),vec3(1.177,.726,.293),sunward);
			float shadow=.47+.532*sin(elevation*2.947);
			cool=pane*lamps*shadow;
			cool+=vec3(.475,.359,.226)*lamps*(.177+.357*sunward);
		}
		cool=mix(cool,haze,.708*smoothstep(32.,248.,range));
		color=mix(color,cool,freefall);
	}
	if(falling_debris){
		vec3 facets=vec3(.684,-.477,.451); // 切面以碎块自身为基准，经过转动依然贴着真实棱角。
		float height=smoothstep(.121,6.14,world_pos.y); // 接近托盘时从红热转为反照。
		float line=dot(facets,local_pos)+.317*strata(local_pos.xy*7.33+local_pos.z); // 破裂沿金属纹理的偏折。
		float seam=glint(fract(line*1.33)-.5,.001647); // 红铜内部露出的熔线。
		float incidence=max(.0,-dot(n,vec3(.0,.775,.632))); // 朝落下方向的前缘。
		float ember=(.117+.759*edge*edge+.241*seam)*(.271+.967*incidence); // 强受光处保留断裂纹理。
		color+=vec3(1.,.327,.043)*height*ember+vec3(1.,.872,.583)*high*height*.388;
		color+=vec3(.104,.31,.513)*rim*height*.416; // 玻璃爆裂后仍在背面映出冷光。
	}
	if(shear.y>.5){
		float age=shear.x-lag; // 从锁石向两侧逐个松脱。
		vec2 p=local_pos.xy+vec2(.079,.031)*local_pos.z; // 受力的楔形槽口随构件一起翻转。
		float offset=strata(vec2(p.y*9.73,lag*43.))*2.-1.; // 细小断口。
		float contour=abs(p.x)-1.468+.086*p.y+.041*offset+.083*sin(p.y*4.681+32.*lag); // 两条割裂的包金边。
		float split=glint(contour,.000891)+.531*glint(contour+.187*sin(p.y*5.73),.000739); // 烫金烧穿的分支。
		float ring=glint(age+.024*p.y,.013); // 载荷从拱顶依次到达上下两弦。
		float glow=glint(age-.076,.063); // 裂口透光后的余热。
		float near_edge=smoothstep(1.117,1.721,abs(p.x)); // 构件结合面受光。
		vec3 burn=vec3(1.14,.497,.094)*(.756+.392*offset); // 铜色热斑。
		color+=glow*burn*(.453*near_edge+.492*edge*edge+.238*high);
		color+=ring*(burn*1.154+vec3(1.,.835,.617))*(split+glint(contour,.0364)*.294+.088*edge);
	}
	// 齿槽蓄积冲击的短暂回火。玻璃灯独立于机壳。
	color += pressure*vec3(.374,.086,.019)*(.31+.42*edge+.27*high);
	color = mix(color,vec3(1.29,1.12,.823),strike*.527);
	color *= 1.-dying*.734;
	color = mix(color,vec3(.033,.022,.116)+moon*.097,distant);
	ALBEDO = min(color,.79) + .209*(1.-exp(-max(color-.79,vec3(.0))*4.87));
}
