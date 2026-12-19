// 沙漏和停针从植株上迸出，回落到根部的十齿小擒纵。所有长度都用战斗场景像素。
shader_type canvas_item;
render_mode unshaded;

uniform bool relay; // 三拍倒拨时让出相邻植株的位置。
uniform float flank=-1.; // 靠左或靠右亮起。沙漏本身不翻转。
uniform vec4 dial; // 实际层数、这一拍正在流逝的刻度、累计观者秒和精简开关。
varying vec2 plane; // 相对根部，投影和遮挡仍按宿主的战斗层处理。
varying float rooted; // 白顶点是随托盘遮挡的常驻刻度，黑顶点是只停留一拍的独立读数。
varying float opacity; // 跟随父节点退场。

void vertex(){
	plane=VERTEX;
	rooted=COLOR.r;
	opacity=COLOR.a;
}

float box(vec2 p,vec2 r){
	vec2 d=abs(p)-r; // 到平口端帽的距离。
	return min(max(d.x,d.y),.0)+length(max(d,vec2(.0)));
}

// 上下金箍与两面收腰的玻璃。同一处腰径用于限制流沙，满十层后换成两枚停针。
float stopped(vec2 p){
	return box(vec2(abs(p.x)-.16,p.y),vec2(.083,.354));
}

float hourglass(vec2 p){
	float cap=box(vec2(p.x,abs(p.y)-.448),vec2(.381,.053)); // 上下两只金色端帽。
	float wall=max(abs(abs(p.x)-(.047+.623*abs(p.y)))-.038,abs(p.y)-.414); // 玻璃的两道斜边。
	return min(cap,wall);
}

float filament(float gap,float width,float pixel){
	return 1.-smoothstep(width-pixel*.54,width+pixel*.54,abs(gap));
}

float diamond(vec2 q,vec2 half_span,float pixel){
	vec2 t=abs(q)/half_span; // 尖端按两个方向的长度单独打磨。
	return 1.-smoothstep(-.56*pixel,.56*pixel,(t.x+t.y-1.)*min(half_span.x,half_span.y));
}

vec4 over(vec4 under,vec3 paint,float amount){
	float cover=clamp(amount,.0,1.); // 在同一块玻璃上先盖深底再镶亮边。
	return under*(1.-cover)+vec4(paint,1.)*cover;
}

// 仅占左侧叶根的窄弧。每被拿走十分之一秒，金针就向上锁进下一枚齿。
vec4 scale_ring(vec2 p,float tier,float struck,float t,float pixel){
	vec2 q=p+vec2(15.7,15.2); // 叶片下方的暗轴。
	float r=length(q); // 以同心圆连接十个位置。
	float angle=atan(q.y,-q.x+.001); // 靠植株外侧的水平半径为零。
	float u=(.658-angle)/.183; // 十枚时齿从下端向上依次落座。
	float ring=1.-smoothstep(5.07,5.47,abs(u-4.5)); // 仅左侧不到三分之一圈。
	float step_id=clamp(round(u),.0,9.); // 玻璃上的静止槽位。
	float delta=(u-step_id)*4.75; // 局部切向坐标，场景像素。
	float index=mix(tier,struck,step(.5,struck)); // 快速连跳只点亮已经落下的齿。
	float drive=step(.5,struck)*(1.-smoothstep(.045,.238,t)); // 顶针撞下的短行程。
	float spent=step(step_id+.5,index); // 已经取走的刻度正面翻成金色。
	float hand=index-1.-drive; // 钢针从上一次的凹槽里弹开。
	float pulse=exp(-3.7*abs(u-hand)); // 接触处被点亮的珐琅。
	float arc=filament(r-23.74,.657,pixel)*ring; // 压低的薄金外框。
	float tooth=filament(delta,1.064,pixel)*(1.-smoothstep(1.31,2.323,abs(r-26.38))); // 手工分开的十个棘齿。
	float blaze=diamond(vec2((u-hand)*4.28,r-26.413),vec2(2.574,4.627),pixel); // 当前锁止的活动针尖。
	float backing=filament(r-25.44,2.94,pixel)*ring; // 只给读数留一条深边。
	float full=step(9.5,index); // 十层金针封死。
	vec3 metal=mix(vec3(.557,.706,.885),vec3(1.,.772,.321),spent); // 剩下的时间为暗银。
	vec4 color=over(vec4(.0),vec3(.062,.063,.119),.573*backing); // 先磨暗环境反光。
	color=over(color,mix(vec3(.638,.794,1.),vec3(1.,.761,.364),full),(.47+.32*full)*arc);
	color=over(color,metal,(.286+.714*spent)*tooth);
	color=over(color,vec3(.297,.126,.067),.893*blaze);
	color=over(color,vec3(1.,.933,.697),max(.937*blaze,.53*arc*pulse));
	if(full>.5){
		vec2 stud=q+vec2(24.,.0); // 最后一齿锁住，针轴上留下两根并列的停针。
		float gem=length(stud); // 终止印只占一枚铆钉的位置。
		float ring_edge=filament(gem-7.765,.771,pixel); // 不封死下方刻度。
		color=over(color,vec3(.078,.042,.074),.936*(1.-smoothstep(6.41,8.69,gem)));
		color=over(color,vec3(1.,.652,.237),ring_edge*.853);
		float x=stopped(stud/11.4)*11.4; // 近看时可由停针认出第十层。
		color=over(color,vec3(1.,.964,.763),1.-smoothstep(-.384,.744*pixel,x));
	}
	return color;
}

// 时标撑开一层有刻齿的薄轮，碎金沿径向飞出。外围没有常驻的底板或文字。
vec4 burst(vec4 old,vec2 p,float s,int n,float t,float pixel,bool plain){
	t/=relay?.66:1.; // 倒拨时三段时间都保持完整的入射和收束。
	float final_mark=n==10?1.:.0; // 十点是整只机芯唯一一次完全闭锁。
	float enter=smoothstep(.0,.073,t); // 从针尖撑开沙漏。
	float flare=exp(-10.4*abs(t-.079)); // 一次闪光，避免持续频闪。
	float drift=smoothstep(.088,.659,t); // 加速向上抽走。
	float release=smoothstep(.428+.217*final_mark,.716+.296*final_mark,t); // 基础持续不到一拍，停摆时整拍驻留。
	float fade=(1.-release)*smoothstep(-.012,.037,t); // 主体可见度。
	float pressure=pow(max(.0,1.-enter),2.); // 最初一瞬更接近根部。
	float size=31.+6.*final_mark; // 沙漏始终等高，停摆时两枚锁销略微放大。
	size*=relay?.823:1.;
	float kick=exp(-15.*max(t-.073,.0)); // 过冲只保留一次向下的回力。
	float height=size*(.493+.507*enter+.293*enter*kick-.159*release); // 标记的实际高度。
	vec2 anchor=vec2(flank*(33.1-24.*pressure),-36.7+16.*pressure-8.7*drift-6.77*release); // 从株心往左肩飞，避开右侧发射点。
	vec2 q=p-anchor; // 所有流沙、轮齿与余光都从这根轴量取。
	float r=length(q); // 时标平面半径。
	float a=atan(q.y,q.x+.001); // 尖芒和刻度的共同角度。
	float spread=1.-exp(-11.47*t); // 机械轮圈在首拍的扩张。
	float rim=(13.8+16.9*spread+3.48*final_mark)*(relay?.817:1.); // 齿轮亮边。
	float tail=1.-smoothstep(.164,.576+.258*final_mark,t); // 围圈先于沙漏消隐。
	float halo=exp(-dot(q,q*vec2(.00152,.00217))); // 暗蓝背光只压暗漏壶下方。
	vec4 skin=over(old,vec3(.034,.046,.102),halo*(.767+.212*flare)*fade); // 保持植物轮廓在两侧可见。
	vec3 warm=mix(vec3(1.,.559,.128),vec3(1.,.351,.061),max(final_mark,.42*step(7.5,s))); // 十层时钨金转到红金。
	vec3 cold=vec3(.582,.866,1.); // 逆行针尖的银蓝光。
	if(final_mark>.5){
		// 十层只发生一次微型日食。月影封住轴孔，余光沿十枚齿的缝隙透出。
		float eclipse=(relay?18.47:23.9)*(.76+.24*spread); // 终点的视圆半径。
		float line=r-eclipse; // 锐利的内缘与松散的外冕分开。
		float latch=pow(max(.0,.5+.5*cos(10.*a)),13.); // 十个停止位置。
		float fringes=pow(.5+.5*sin(a*21.+sin(11.*a)+.38),3.); // 薄云遮住外冕。
		float glint=pow(.5+.5*cos(a+1.969-4.73*spread),9.); // 一道金斑沿弧扣合。
		float bay=exp(-abs(line)*.14); // 轴心的漫反射。
		float crown=bay*(.327+.491*fringes+.624*latch+.815*glint); // 日食冠。
		skin=over(skin,warm,crown*fade);
		skin=over(skin,vec3(.058,.041,.087),fade*(1.-smoothstep(-1.1,.83,line))*.91);
		skin=over(skin,vec3(1.,.939,.757),filament(line,.761+glint*1.15,pixel)*fade);
	}
	if(!plain){
		float rays=pow(abs(cos(2.*a)),19.); // 四条短主芒。
		float sweep=pow(.5+.5*cos(10.*a-.8*spread),7.); // 擒纵轮十根辐条受到的斜射光。
		float wing=exp(-abs(q.y)*.39-r*.028)*(1.-smoothstep(36.,58.,r)); // 左右两端低悬的闪光。
		float fan=(.312*rays+.29*sweep+.157)*exp(-.039*abs(r-14.)); // 每一根都随距离衰减。
		float coronet=filament(r-rim,.588,pixel); // 扣出时薄金圈显形。
		float ticks=pow(.5+.5*cos(50.*a),3.)*filament(r-rim+2.47,1.42,pixel); // 十个大格各有五个小齿。
		float steel=filament(r-rim-.374,1.247,pixel); // 金圈后的深色切面。
		float occlusion=smoothstep(.139,.653,abs(q.y)/max(1.,r)); // 只在上下两边显露盘缘。
		float edge=fade*tail*occlusion; // 回收刻度的亮度。
		skin=over(skin,vec3(.119,.066,.071),.619*steel*edge);
		skin=over(skin,mix(warm,cold,.567+.361*sin(a)),(.95*coronet+.854*ticks)*edge);
		skin=over(skin,warm+vec3(.0,.32,.19),flare*fade*(1.24*wing+1.51*fan));
		float sector=round(a*2.864788976); // 十八条打磨方向，各自保留独立的弹射距离。
		float random_length=fract(sin(74.341*sector+31.13*s)*771.735); // 只随层数变化。
		float ang=sector*.34906585; // 碎屑沿虚齿切面向外。
		float life=1.-smoothstep(.137,.417+random_length*.257,t); // 短芒先烧尽，长芒最后脱离。
		float range=(31.+random_length*25.+5.*final_mark)*(relay?.774:1.); // 顶端在本格和上方缝隙之间。
		vec2 pin=vec2(dot(q,vec2(cos(ang),sin(ang)))-range*spread,dot(q,vec2(-sin(ang),cos(ang)))); // 尖粒的纵向与横向半径。
		float fleck=diamond(pin,vec2(1.624+life*(8.42-4.41*spread),.872+random_length*.878),pixel); // 飞离过程由拉丝变作细粒。
		skin=over(skin,mix(vec3(1.,.986,.766),cold,step(.678,random_length)),fleck*life*fade);
	}
	// 沙漏和停针共用带白釉的金边。砂面按上下两锥的截面积换算，越靠近停摆，上部越空。
	vec2 glyph=q/height; // 以漏壶高度为单位。
	float px=max(.798,pixel); // 尖角缩小时仍保留边缘。
	float d=height*(n==10?stopped(glyph):hourglass(glyph)); // 轮廓内为负。
	if(n<10){
		float loss=.1*(s-1.+smoothstep(.034,.241,t)); // 每一拍恰好漏走一成。
		float chamber=max(abs(glyph.x)-.047-.623*abs(glyph.y),abs(glyph.y)-.428); // 只在瓶腹内显影。
		float seal=fade*(1.-smoothstep(-.51*px,.51*px,chamber*height)); // 玻璃边缘独立于画布缩放。
		float surface=glyph.y<.0?-sqrt(1.-loss):sqrt(1.-loss); // 上球剩余和下球空出的面积相同。
		float dust=smoothstep(-px*.48,px*.48,q.y-.408*surface*height); // 两个水平砂面。
		float stream=filament(q.x,.781,pixel)*step(.0,q.y); // 细沙落向下半球。
		skin=over(skin,vec3(.021,.084,.165),seal*.956);
		skin=over(skin,mix(warm,vec3(1.,.938,.512),.36+stream*.54),seal*max(dust,stream));
	}
	float outline=1.-smoothstep(1.39,1.39+1.14*px,d); // 炭青色内阴线，在白釉和圣光上保持清晰。
	float aura=exp(-.376*max(d,.0)); // 溢光紧贴金边。
	float gold=1.-smoothstep(.124,.124+px,d); // 正面周围的金色镶口。
	float face=1.-smoothstep(-.75*px,.27*px,d); // 正面最亮的表面。
	float carve=smoothstep(-1.624,-.164,d); // 被斜面切走的高度。
	float lash=exp(-14.*abs(glyph.y+.221*glyph.x+.88-3.753*t)); // 掠过端帽的高光。
	float incline=.57+.43*cos(6.8*(glyph.y+.449)+.739*glyph.x); // 来自井筒的分段反光。
	vec3 plate=mix(vec3(.745,.309,.074),vec3(1.,.882,.463),incline); // 深金和亮金。
	vec3 pearl=mix(vec3(1.,.743,.321),vec3(.98,1.,1.),.408+incline*.583); // 尖口上挂霜的高光。
	float surface=smoothstep(.12,.44,t); // 刚弹出时全部高亮，接着露出金色斜面。
	pearl=mix(pearl,mix(vec3(1.,.869,.571),vec3(1.,.997,.937),incline),surface);
	vec3 enamel=mix(pearl,plate,carve*.539)+lash*.284+flare*.163; // 冲压时的正面白热仅维持几帧。
	float breakup=.128*sin(q.x*1.483)+.13*sin(q.x*.617+q.y*.409); // 沿纵向金丝先后解体。
	float trace=1.-smoothstep(.0,.23,glyph.y+release*1.828-1.038+breakup); // 回收时从底部收起沙漏。
	float strength=fade*trace; // 脱离的时标不遮挡下一轮打击。
	skin=over(skin,warm,(.46+.515*flare)*aura*strength);
	skin=over(skin,vec3(.033,.026,.059),.974*outline*strength);
	skin=over(skin,plate,gold*strength);
	skin=over(skin,enamel,face*strength);
	return skin;
}

void fragment(){
	float pixel=max(.53,.5*(length(dFdx(plane))+length(dFdy(plane)))); // 同一场景在不同分辨率下保留一像素轮廓。
	vec4 ink=vec4(.0); // 预乘颜色，最后只在这里还原一次。
	if(rooted>.0){
		ink=scale_ring(plane,dial.x,dial.y,dial.z,pixel);
	}else if(dial.y>.5){
		ink=burst(ink,plane,dial.y,int(dial.y+.5),dial.z,pixel,dial.w>.5);
	}
	COLOR=vec4(ink.rgb/max(.0001,ink.a),ink.a*opacity);
}
