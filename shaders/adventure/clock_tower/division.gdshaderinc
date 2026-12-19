// 日蚀落在真实金属上。保留高光的宽窄和矿脉起伏，人物、弹体及近场辉光由别层绘制。
uniform bool spare_marks; // 精简模式保留投影、日轮和内外半影，省去进场的大齿圈与金屑。

vec3 brass_dial(vec2 p,float rate,float gate){
	vec2 v=(p-division.zw)*vec2(1.,1.475); // 转成水平钟盘的局部平面。
	float radius=length(v); // 交点向外展开的径向行程。
	float age=division.y-length(division.zw-strikers.zw)/4770.; // 第二道刀口抵达真实交点时才张开。
	float stroke=smoothstep(-.015,.334,age)*(1.-smoothstep(.773,1.613,age)); // 先啮合、再落入板面。
	float extent=22.+189.*stroke; // 外缘每次经过托盘时截取刻度的一部分。
	if(age<-.02 || radius>extent+38.) return vec3(.0);
	float a=atan(v.y,v.x+.00021); // 沿圆周排布六十齿。
	float h=a*.159154943+age*rate*.0381; // 各区的齿面跟随各自的时间积。
	float d=radius-extent; // 与外圈的间距。
	float inner=radius-extent*.764; // 内圈反向运行。
	float m=tooth(60.*h,abs(d+6.))*(1.-step(.0,d)); // 外圈刻度。
	float cogs=smoothstep(-.27,.17,cos(39.*a-age*rate*2.56)); // 指向十三根塔肋的三组啮齿。
	float pend=cos(a*2.-1.313-.857*age*rate); // 较快分区内表针向前错开。
	float hands=edge_lens((1.-pend)*max(radius*radius*.025,1.),1.1)*(1.-smoothstep(-3.,1.,d)); // 受盘径限制的双端指针。
	float ring=edge_lens(d,1.02)+.69*edge_lens(d-6.,.57)+.715*m+.59*edge_lens(inner+cogs*5.,.813); // 深浅两层齿面。
	float heart=edge_lens(radius,17.)+edge_lens(radius-12.,1.54); // 齿条交接的镀金心轴。
	float charge=edge_lens(d,12.)*.327+edge_lens(inner,11.)*.218; // 交接时的少量外溢。
	return gate*vec3(1.,.76,.393)*((.1+.764*stroke)*(ring+hands*.63)+stroke*charge+heart*(.271+stroke*.86));
}

// 金屑沿天球的经线倒流进食心。只为双重急侧的一小段弧面求局部坐标。
float cinder(vec2 p,float t){
	vec2 cell=floor(p/vec2(32.,19.)); // 将受光区分为细条，避免为每颗火星发射粒子。
	float seed=fract(dot(fract(cell*vec2(.1437,.1761)),cell.yx+23.37)); // 单条内稳定的偏移。
	vec2 q=fract(p/vec2(32.,19.))-vec2(.25+.49*seed,.21+.55*fract(seed*12.79)); // 光心不越过本格。
	q*=vec2(10.,14.);
	return (.25+.75*seed)*(1.-smoothstep(.14,1.54,dot(q,q)))*(.63+.37*sin(t*3.+seed*24.));
}

// 远侧昼光先转冷，急侧的高窗熄灭。两声同时命中的扇面才露出黑釉下的红热金箔。
vec3 divide_metal(vec3 base,vec2 p,float gloss,bool anvil) {
	vec2 d=field_distance(p); // 两个正半平面的方向与战斗判定相同。
	vec2 life=chime_light.xy; // 两口钟分别到时，第一声消失后余下单层。
	vec2 side=step(vec2(.0),d); // 对应各自的急侧。
	vec2 stops=mix(vec2(ratios[0].z,ratios[1].z),vec2(ratios[0].w,ratios[1].w),side); // 乘积的光照级差可直接相加。
	vec2 umbra=life*side; // 只按活跃的钟线分区。
	float single=max(umbra.x,umbra.y); // 至少一道急侧。
	float total=umbra.x*umbra.y; // 两层同时生效。
	float sustain=max(life.x,life.y); // 最后一声消退的权重。
	float stress=dot(life,stops); // 同一等级的暗部随实际抽走的时间而变化。
	float value=dot(base,vec3(.241,.69,.069)); // 石纹的原始明度。
	vec3 silver=vec3(.714,.853,1.08)*value; // 背向切口的钢蓝反光。
	vec3 metal=mix(base,silver,.23*sustain+.61*single+.15*total);
	metal*=max(.12,1.-.096*sustain-.222*single-.211*stress-.178*total);
	metal+=single*vec3(.067,.026,.027)*(.53+gloss);
	float brilliance=max(.0,value-.316); // 只留下掠射的高窗亮纹，不抬起黑位。
	metal+=vec3(.932,.89,.783)*brilliance*(.32*single+.46*total);
	if(total>.0){
		vec2 local=p-division.zw; // 食心位于实际的钟线交点。
		float r=length(local*vec2(1.,1.24)); // 透视下的光环。
		float t=spare_marks?.0:division.y; // 低特效不需要动态弧光。
		float push=smoothstep(.0,.38,division.y); // 闪白之后才完全进入日食。
		float ring=abs(fract(r*.0077+t*.263)-.5); // 被卷回交点的两层薄光。
		float arc=edge_lens(ring,.013)+.414*edge_lens(ring-.043,.0077); // 双面玻璃的微弱复像。
		float sheen=edge_lens(ring,.116); // 釉面反射铺开，铆钉上更亮。
		vec3 lacquer=metal*vec3(.817,.363,.611)+vec3(.036,.002,.014); // 暗酒红色底漆。
		lacquer+=vec3(.498,.016,.031)*value*(.371+gloss);
		lacquer+=vec3(.823,.069,.051)*(.591*arc+.146*sheen)*(.41+gloss);
		lacquer+=vec3(.235,.029,.016)*edge_lens(r,153.)*(1.-.833*push);
		if(!spare_marks) {
			vec2 axis=normalize(meridians[0].xy+meridians[1].xy); // 朝向最急的一翼。
			vec2 flow=vec2(dot(local,axis)+t*42.,dot(local,vec2(-axis.y,axis.x))); // 逆向飞回的粒子。
			lacquer+=vec3(1.42,.546,.226)*cinder(flow,t);
		}
		metal=mix(metal,lacquer,total);
	}
	// 缝两侧的反照由法线决定。单层是赤铜，双层是绯红。涂在釉层内的磨痕仍可见。
	for(int i=0;i<2;i++) {
		float gap=abs(d[i]); // 相隔过远的金属不计算细槽。
		if(life[i]<=.0 || gap>98.) continue;
		float in_shadow=umbra[1-i]; // 从交点伸向双重压力的两条边。
		float spread=mix(10.,32.-6.*in_shadow,side[i]); // 炽热面向受压区域扩张。
		float bounce=edge_lens(gap,spread)+.33*edge_lens(gap,5.); // 台面渐暗的反射瓣。
		vec3 heat=mix(vec3(.893,.43,.135),vec3(1.064,.047,.038),in_shadow);
		vec3 coat=mix(vec3(.342,.471,.678),heat,side[i]); // 冷侧镀银，热侧红铜。
		float weight=(.182+.227*gloss+.216*value)*(.39+.61*side[i]); // 金属越亮越显出刃光。
		metal+=coat*weight*life[i]*bounce*(1.-smoothstep(64.,98.,gap));
	}
	if(total<1. && single>.0) {
		// 慢区的漫反射不替代快格上原有的细金边，叠上单层阴影时仍能读出格速。
		metal+=max(vec3(.0),base-.437)*.164*single*(1.-total);
	}
	if(anvil) {
		// 高压区内，闩靴的白金刃口和下方的炉缝仍需独立可辨。
		metal=max(metal,base*vec3(.996,1.07,.936));
	}
	if(!spare_marks && division.y>=.0 && division.y<1.97 && life.x>.0) {
		float rate=mix(ratios[0].x,ratios[0].y,side.x)*mix(ratios[1].x,ratios[1].y,side.y); // 分度圈用本区的实际时间积。
		metal+=brass_dial(p,rate,life.x*life.y)*vec3(.95,.762,.632);
	}
	if(life.x*life.y>.0 && !anvil) {
		// 黑色日面只留在铜板上。角色和飞行物绘制在上方，不按贴图颜色推测遮挡。
		vec2 offset=p-division.zw; // 暗面柔化到环的内侧。半径外不再对距离开方。
		float limit=chime_light.z+3.; // 金环外缘。
		if(dot(offset,offset)<limit*limit) {
			float disk=(1.-smoothstep(chime_light.z-5.,limit,length(offset)))*life.x*life.y; // 日面与近景曝光共用半径。
			metal=mix(metal,metal*vec3(.08,.042,.12)+vec3(.008,.004,.018),disk);
		}
	}
	return metal;
}
