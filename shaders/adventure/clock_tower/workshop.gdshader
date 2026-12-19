// 加工件统一材质。UV.x 为离线构件材料序号，UV.y 为倒角和夹缝处的遮蔽值。
// 在兼容渲染器内直接用显示空间设计反射带，远景雾、热工反光和蓝色散射共享高度。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

#include "res://shaders/adventure/clock_tower/pressure.gdshaderinc"

uniform float beat;
uniform int lamp_count;
#include "res://shaders/adventure/clock_tower/meridian.gdshaderinc"
#include "res://shaders/adventure/clock_tower/division.gdshaderinc"
#include "res://shaders/adventure/clock_tower/escapement.gdshaderinc"
uniform vec4 spots[3]; // 两道扫光、一枚跟随视线的光斑。三道均由实战落点投影。
uniform vec4 iris_light; // 井下光阑的中心、口径和开度，未启用时为零。
uniform vec4 etching[49]; // 各个盘面上光心行程的局部起点和终点。
uniform vec4 temper[49]; // 最后接触时刻、热度、色温与光源编号。
uniform float embers=-.1; // 镀层退火时钟，负数时没有未冷的余光。
uniform vec4 aircut; // 翼影的落点、飞行方向角、离地造成的软化量。
uniform sampler2D pinions : filter_linear, repeat_disable;
uniform vec4 frame_rect = vec4(.0,.0,1422.,800.);
uniform vec4 plumage_origin; // 投影瞳心、相机纵深、当前近翼画幅的权重。
uniform vec4 casing; // 悬置右舷的时计为命中提供实体受光面。
uniform vec4 emitters[8];
uniform vec4 optics[8];
uniform float radii[8];
#include "res://shaders/adventure/clock_tower/lancet.gdshaderinc"
uniform vec4 vespers; // 祷钟入场、全食、落井与撞击。普通关卡保持零。
uniform vec2 transit=vec2(0.,1.); // 花窗食分、圆心距。与天体合相的进给器共用。
uniform float astral;
uniform float eclipse;
uniform float dusk;
uniform float heat;
uniform float zenith;
uniform bool carriage;
uniform float charge;
uniform float following = -1.0; // 锁止前指向的托盘在本轮的起始序号。
uniform float changeover; // 换相轴的真实水平行程比例，驱动两枚固定的珐琅轨号与针环。
uniform float phase; // 十五秒轮次中的拍位。
uniform vec4 drive_left;
uniform vec4 drive_right;
uniform vec3 signal_tint;
uniform float coupled; // 链爪已将力传给输出轮的比例。
uniform float feed; // 本次分度盘过齿数与十二齿的比值。
uniform float unfold; // 主配重两层之间的分离程度。
uniform vec3 warning_dial; // 信号箱的开度、信号阶段与累计秒数。末波令轨边的红光加深。
uniform vec3 travelled; // 三档接料履带累计行程。
uniform vec4 inlets[3]; // 受料斗中心与铁水落下后的秒数。
uniform float inclines[7]; // 每排销座之间的影面斜率。
uniform vec2 lunar; // 上轮已经入齿的偏移和本轮将要压入的偏移，单位为一个齿距。
uniform vec4 bridges[7]; // 上梁的 XZ、半长和台面标高。
uniform bool longitudinal; // 上梁沿 Z 或沿 X 行走。
uniform vec3 occultation; // 以太阳视半径归一的近端星体投影 (x, y, r)。
uniform vec4 seats[49]; // 每块镶嵌的 XYZ 位移和转轴上的折角，轴向相对星图。
uniform vec2 registration; // 铜槽露出的比例与图案实际合拢程度。
uniform bool instrument; // 分度盘与天光接通，色温随两组销排交接。
uniform bool underfeed; // 炉内反向进给，回程走下层。

varying vec3 wpos;
varying vec3 wnorm;
varying vec3 body;
varying vec3 pigment;
varying vec3 socket;
varying float identity;
varying float reflectance;
varying float shade;
varying float alloy;

void vertex() {
	int m = int(UV.x + .5);
	body = VERTEX;
	if (m==53 && INSTANCE_CUSTOM.a<.5) { VERTEX.z -= .169; }
	if (m>=48 && m<=52) {
		// 加工时已把每条刻线沿框缝裁断。每片都跟随自己的万向托架，镜头和屏幕分辨率不会影响对缝。
		ivec2 bay = ivec2(round(VERTEX.xy / vec2(2.588,1.77)));
		int seat = (3+bay.y)*7+3-bay.x;
		vec4 carrier = seats[seat];
		vec3 origin = vec3(vec2(bay)*vec2(2.588,1.77),.0);
		VERTEX -= origin;
		VERTEX.z -= .08*(1.-registration.x);
		float a = longitudinal ? -carrier.w : carrier.w;
		mat2 tilt = mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
		if (longitudinal) {
			VERTEX.yz = tilt*VERTEX.yz;
			NORMAL.yz = tilt*NORMAL.yz;
		} else {
			VERTEX.xz = tilt*VERTEX.xz;
			NORMAL.xz = tilt*NORMAL.xz;
		}
		VERTEX += carrier.xyz+origin;
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	alloy = UV.x;
	socket = INSTANCE_CUSTOM.rgb;
	identity = INSTANCE_CUSTOM.a;
	shade = UV.y;
	reflectance = 0.64;
	pigment = vec3(.176,.232,.292); // 发蓝的铁
	if (m == 1) { pigment = vec3(.39,.47,.54); reflectance = .92; }
	if (m == 2) { pigment = vec3(.078,.131,.178); reflectance = .59; }
	if (m == 3) { pigment = vec3(.72,.435,.193); reflectance = .9; }
	if (m == 4) { pigment = vec3(.99,.762,.422); reflectance = .87; }
	if (m == 5) { pigment = vec3(.401,.206,.108); reflectance = .82; }
	if (m == 6) { pigment = vec3(.943,.846,.64); reflectance = .25; }
	if (m == 7) { pigment = vec3(.04,.054,.076); reflectance = .24; }
	if (m == 8) { pigment = vec3(.036,.172,.206); reflectance = .36; }
	if (m == 18) { pigment = vec3(.168,.313,.359); reflectance = .205; }
	if (m == 19) { pigment = vec3(.205,.376,.413); reflectance = .204; }
	if (m == 20) { pigment = vec3(.42,.554,.53); reflectance = .238; }
	if (m == 26) { pigment = vec3(.102,.108,.131); reflectance = .194; }
	if (m == 32) { pigment = vec3(.981,.672,.247); reflectance = .99; }
	if (m == 33) { pigment = vec3(.2,.366,.415); reflectance = .216; }
}

float hash31(vec3 p) {
	vec3 h = fract(p * vec3(.1031,.11369,.13787));
	h += dot(h,h.yzx+19.19);
	return fract((h.x+h.y)*h.z);
}
float ore(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f*f*(3.0-2.0*f);
	vec2 lo = mix(vec2(hash31(i),hash31(i+vec3(0,1,0))),
		vec2(hash31(i+vec3(1,0,0)),hash31(i+vec3(1,1,0))), f.x);
	vec2 hi = mix(vec2(hash31(i+vec3(0,0,1)),hash31(i+vec3(0,1,1))),
		vec2(hash31(i+vec3(1,0,1)),hash31(i+vec3(1,1,1))), f.x);
	return mix(dot(lo,vec2(1.-f.y,f.y)),dot(hi,vec2(1.-f.y,f.y)),f.z);
}
float sat(float x) { return clamp(x,0.,1.); }
float sq(float x) {return x*x;}
float band(float x, float width) { return width/(width+x*x); }

// 用实际传力位置在黄铜倒角上打出一束细反光。
float catch_light(vec4 src, vec3 n, vec3 r) {
	vec3 delta = src.xyz-wpos;
	float dist2 = max(dot(delta,delta),.001);
	vec3 ray = delta*inversesqrt(dist2);
	float incidence = max(.0,dot(ray,n));
	float spec = pow(max(.0,dot(ray,r)),18.);
	return src.w*(.128+.58*incidence+1.394*spec)/(1.+.437*dist2);
}

// 从料斗到桥下的反照。远端的受料沟先亮，热金属再沿桥底的三条通道流到近侧。
// 每个光源都取实际浇注口位置与首滴到达时刻，停炉后底面仍有余热。
vec3 casting_light(vec3 n, vec3 r, float polish) {
	vec3 energy = vec3(0.);
	for (int i=0;i<3;i++) {
		vec4 well = inlets[i];
		float age = well.w;
		if (age<-.04) { continue; }
		vec3 local = wpos-well.xyz;
		float spark = smoothstep(-.04,.129,age)*(1.-smoothstep(1.816,2.749,age));
		float noise = .938+.041*sin(23.47*age)+.021*sin(39.211*age);
		float reflection = catch_light(vec4(well.xyz+vec3(-.118,.824,-.213),1.),n,r);
		float rim = 1./(1.+dot(local,local)*.312);
		energy += vec3(1.41,.553,.092)*spark*noise*(.161*rim+reflection*(1.123+.832*polish));
		float along = local.z;
		float travel = age-.074*max(.0,along);
		float film = smoothstep(.01,.34,travel)*(1.-smoothstep(1.241,3.383,travel));
		float u = local.x-.893*smoothstep(.0,2.117,along);
		float path = band(u,1.863)+.224*band(u,.057);
		float trough = smoothstep(-.61,1.382,along)*(1.-smoothstep(12.644,14.713,along));
		float under = 1.-smoothstep(-3.795,.37,wpos.y);
		float shine = (.14+.519*under)*(.52+polish*.597+.17*noise);
		energy += vec3(1.136,.355,.037)*film*path*trough*shine;
	}
	return energy;
}

// 金丝和錾槽分别抗锯齿。细刻线在斜视、缩放时按屏幕足迹积分。
float etch(float d, float width, float aa) {
	return (1.-smoothstep(max(width-aa,.0),width+aa,abs(d)))*min(1.,width/aa*1.53);
}

// 信号盘仅在窗后内壁显影。前两拍逐盏通电，第三拍发芽。敌袭时窗内的脉冲与轨灯一同朝场内走。
vec3 panel_signal(vec2 p, vec3 base, vec3 lamp) {
	float signal_phase=warning_dial.y; // 预备、就位、种植、大波、末波的原生顺序。
	float age=warning_dial.z; // 每次换灯从零起计。
	float aa=clamp(.56*max(fwidth(p.x),fwidth(p.y)),.008,.057); // 留一圈透镜的磨边。
	vec2 a=abs(p); // 关于门轴对称的窗饰。
	float glyph=1.; // 到亮面边缘的距离。
	float chase=.0; // 侧列的反光。
	if (signal_phase<-.25) {
		float i=clamp(round(p.x/.88),-1.,1.); // 三只同径的孔，末孔留给发芽信号。
		float d=length(vec2(p.x-i*.88,p.y)); // 孔心到玻璃的半径。
		float lit=step(i,signal_phase*2.+1.1); // 从左到右先亮一枚，再亮两枚。
		base+=vec3(.72,.53,.23)*etch(d-.333,.023,aa);
		glyph=d-.239+.77*(1.-lit);
		chase=.68*etch(a.y,.035,aa)*smoothstep(1.28,1.42,a.x)*(1.-smoothstep(1.8,1.98,a.x));
	} else if (signal_phase<.25) {
		lamp=vec3(.41,1.538,.577);
		vec2 leaf=vec2(a.x-.245,p.y-.169-.049*sign(p.x)); // 两枚错高的嫩叶。
		float blade=length(vec2(dot(leaf,vec2(.819,.574)),dot(leaf,vec2(-.574,.819))*2.04))-.303; // 斜切的椭圆叶片。
		float stem=max(a.x-.047,abs(p.y+.157)-.233); // 两片叶子共用的短茎。
		glyph=min(blade,stem);
		float rim=abs(length(p)-.547); // 发芽时两道金弧向外展开。
		chase=etch(rim,.022,aa)*smoothstep(.28,.46,a.x);
		chase+=etch(p.y+.277-.102*sin(3.29*a.x),.027,aa)*smoothstep(.61,.78,a.x)*(1.-smoothstep(1.78,2.,a.x));
	} else {
		// 颅骨的眼窝和门牙挖空。末波升起两面向外飘动的赤旗。
		float dome=length(p-vec2(.0,.082))-.325; // 圆弧颅顶。
		float teeth=max(max(a.x-.204,abs(p.y+.241)-.145),min(.027-abs(a.x-.073),-.252-p.y)); // 两道暗槽隔开三枚门牙。
		float signal_socket=length(vec2(a.x-.142,p.y-.071-.28*(a.x-.142)))-.086; // 眼窝向外上挑。
		glyph=max(min(dome,teeth),-min(signal_socket,length(p+vec2(.0,.103))-.047));
		if (signal_phase>.75) {
			vec2 flag=vec2(a.x-.527+.334*p.y,p.y); // 向两侧展开，避开颅骨和窗铰。
			float pole=max(abs(flag.x)-.033,a.y-.393); // 旗杆。
			float hem=abs(flag.y-.162+.27*flag.x-.039*sin(9.11*flag.x+3.4*age)); // 绸边随轨道灯起伏。
			float cloth=max(max(-flag.x,flag.x+.72*(.193-hem)-.676),hem-.193); // 外端开一个燕尾。
			glyph=min(glyph,min(pole,cloth));
		}
		float u=fract(p.x*.677+age); // 整条灯管向场内送出一轮高光，不再叠加方向符号。
		float flank=smoothstep(signal_phase>.75?1.18:.52,signal_phase>.75?1.32:.66,a.x)*(1.-smoothstep(1.92,2.04,a.x)); // 末波给双旗留空。
		float rod=etch(p.y,.041,aa)+.38*etch(a.y-.128,.018,aa); // 主光管上下各镶一条细丝。
		chase=rod*flank*(.24+1.08*band(u-.5,.037));
	}
	float face=1.-smoothstep(-aa,aa,glyph); // 白热的芯与有色釉沿同一刀口过渡。
	float lip=1.-smoothstep(.023,.074+aa,glyph); // 暗色镶边。
	vec3 color=base*(1.-.77*lip)+lamp*(.32*exp(-15.*abs(glyph))+.97*chase); // 烧色向玻璃深处消散。
	return color+mix(lamp,vec3(1.36,1.34,1.13),.59)*face;
}

// 一块整石切成七行七列。天球仪和风玫瑰用稳定座号展开，随每个真实承台分离和复原。
vec3 pietra(vec2 p, vec3 stone, float veins, float shine, float bright) {
	float r = max(.0001,length(p));
	float a = atan(p.y,p.x);
	float px = clamp(length(fwidth(p))*.432,.004,.045);
	float eight = mod(a+PI*.125,PI*.25)-PI*.125;
	vec2 h = vec2(cos(eight),abs(sin(eight)))*r;
	float long_ray = step(.0,cos(4.*a));
	float tip = 2.255+.676*long_ray;
	float nib = max(h.y-.286*(tip-h.x)/(tip-.612),.545-h.x);
	float compass = etch(nib,.014,px);
	float crown = etch(h.y,.011,px)*step(h.x,tip)*step(.531,h.x);
	float shadow = smoothstep(-px,px,nib);
	// 双面阴阳向，朝向高窗的一半用浅石，背面为深青金石。
	stone *= mix(mix(.746,1.284,smoothstep(-px,px,eight*r)),1.,shadow);
	vec3 foil = vec3(.808,.554,.241)*(.692+.297*veins+.318*shine+.91*bright);
	vec3 wire = vec3(.926,.761,.459)*(.641+.386*shine);
	float outer = etch(r-3.207,.021,px) + etch(r-3.134,.009,px);
	float inner = etch(r-2.983,.009,px) + etch(r-.608,.015,px) + etch(r-.475,.009,px);
	float minor = etch(r-1.937,.009,px)*shadow + etch(r-1.99,.012,px)*shadow;
	float mark = abs(fract(a*112./TAU+.5)-.5)*r*TAU/112.;
	float major = step(.921,cos(16.*a));
	float tick = etch(mark,.009+.007*major,px)*step(3.074-.084*major,r)*step(r,3.157);
	// 相切内弧终止在星尖两侧；最外围留下大片未刻的天然纹带。
	float lace = etch(length(h-vec2(1.184,.0))-1.386,.012,px)*shadow;
	float rail = max(h.y*.338+h.x,0.);
	float vertex = etch(rail-3.381,.016,px);
	float indent = max(compass,max(outer,inner));
	stone *= 1.-.172*etch(nib+.028,.021,px)-.17*etch(r-3.253,.016,px);
	stone = mix(stone,foil,.646*sat(indent+minor*.7+vertex*.46+lace*.49));
	stone = mix(stone,wire,.794*sat(tick+crown*.72+etch(r-.157,.033,px)+etch(r-.273,.014,px)));
	return stone;
}

// 以实际箱梁对下层所张的角度近似面积光。投影总在世界坐标计算，视点改变时仍贴在接收面上。
float bridge_shadow(vec3 pos) {
	vec2 p = pos.xz-vec2(-.62,2.88);
	float occlusion = .0;
	for (int j=0; j<7; j++) {
		vec4 span = bridges[j];
		if (span.z<.1) { continue; }
		vec2 ray = vec2(-.215,-.314);
		float slope = inclines[j];
		float distance_along = longitudinal ? p.y-span.y : p.x-span.x;
		// 平行光射线与斜桥所在平面相交，阴影沿下层真实表面行进。
		float height = (span.w-pos.y+slope*distance_along)/(1.-slope*(longitudinal?ray.y:ray.x));
		vec2 shift = ray*height;
		vec2 half_width = longitudinal ? vec2(1.168,span.z-.066) : vec2(span.z-.083,.809);
		vec2 q = abs(p-span.xy+shift)-half_width;
		float d = length(max(q,vec2(0.)))+min(max(q.x,q.y),.0);
		float feather = .071+.134*max(.0,height);
		float mask = 1.-smoothstep(-feather,feather,d);
		occlusion = max(occlusion,mask*smoothstep(.071,.435,height)*step(.1,span.z));
	}
	return occlusion;
}

void fragment() {
	int m = int(alloy+.5);
	vec3 n = normalize(wnorm);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wpos);
	n *= dot(n,v) < 0. ? -1. : 1.;
	vec3 r = reflect(-v,n);
	float dist = length(wpos-CAMERA_POSITION_WORLD);
	float face = sat(dot(n,v));
	float rim = pow(1.-face,3.);
	// 在构件本地坐标中取拉丝、磨痕与珐琅云纹，旋转时随表面走。
	vec3 q = body * (carriage ? 1. : 1.56);
	float cloud = ore(q*3.39);
	float grain = hash31(floor(q*153.52));
	float brush = sin(q.x*2.4+q.y*542.+cloud*5.7+q.z*32.) * .5+.5;
	float wear = (.5-cloud)*.22 + (grain-.5)*.095 + (brush-.5)*.064;
	vec3 key = normalize(vec3(-.36,.8,.46));
	vec3 cold = vec3(.43,.77,1.06);
	vec3 warm = vec3(1.32,.79,.395);
	vec3 fire = vec3(1.44,.384,.132);
	float s = sin(beat*.163);
	float zen = (.52+.48*sin(wpos.x*.075+wpos.y*.033+beat*.32));
	float pane = wpos.x*.389-wpos.y*.184 - wpos.z*.129;
	float canopy = smoothstep(-.37,.71,sin(pane)+.22*sin(pane*4.+.61));
	float shadow = .58+.42*canopy;
	float upper = sat(n.y*.5+.5);
	float lamp = sat(dot(n,key)*.7+.33);
	float ambient = .162+.18*upper+.24*lamp;
	// 高窗、下方炉口和仪表灯带分别在黄铜上形成大面积软反射与锐利的掠射高光。
	float curtain = r.x + .175*r.y + .07*r.z + .052*s + wpos.x*(carriage?.024:.006);
	float sky = band(curtain+.29,.014)*.74 + band(curtain-.51,.004)*.5;
	float stripe = band(curtain+.148,.00031) + band(curtain-.624,.0007);
	float bar = r.y-.27*r.x+.076*cos(wpos.y*.12+beat*.19) + .078*sin(wpos.y*.039);
	float spec = .82*band(bar-.36,.007) + .67*band(bar+.49,.0068) + .69*band(bar-.529,.00064);
	float edge_light = pow(sat(dot(r, normalize(vec3(.64,.56,-.54)))),14.);
	float spec_lamp = pow(sat(dot(r, normalize(vec3(-.31,.74,.593)))),42.);
	vec3 shine = cold*(.066+.47*sky+.31*stripe+rim*.81) + vec3(1.,.887,.686)*(spec*.76+spec_lamp*.987);
	shine += vec3(.89,.89,1.)*edge_light*.86;
	vec3 metal = pigment * (1.+wear);
	vec3 c = metal * (ambient * mix(vec3(.535,.68,.851),vec3(1.3,1.076,.842),lamp));
	c += reflectance*shine*mix(metal,vec3(.908,.931,1.),.10+rim*.43);
	c *= mix(.62,1.08,zen) * (carriage ? .83 : shadow);
	if (!carriage) {
		float blaze = band(dot(n,normalize(vec3(-.17,.49,.863)))-.902,.174);
		float flash = band(wpos.x*.057 - wpos.y*.054 + beat*.12 + r.x*1.8 - 1.,.067);
		float guild = band(curtain*.62+.039*sin(wpos.y*.282)+.48*r.z-.496,.086);
		c += (metal+.05)*vec3(1.3,.851,.448)*(blaze*.22+flash*.65)*(.23+guild);
		if (m==3 || m==4 || m==5 || m==32) {
			c += metal*(.104+.181*canopy+.271*guild) * (m==5?.692:1.);
			c += vec3(.18,.115,.047)*rim;
		}
		c += vec3(.281,.079,.439)*dusk*(rim+.22*lamp);
	}
	float reflect_heat = sat(.51-n.y*.48) + .32*band(bar+.31,.08);
	float furnace = band( abs(mod(wpos.x+9.5,19.)-9.5)-.3,15.);
	c += fire*heat*(metal+.048) * reflect_heat * (carriage ? .49 : (.21 + furnace*.98));
	c += metal*warm*(.058+zenith*.127);
	if (carriage) {
		float y = wpos.z;
		float u = wpos.x;
		float inset = max(abs(body.x),abs(body.y));
		float edge = smoothstep(.64,.91,inset);
		if (m==18 || m==19 || m==20 || m==33) {
			float id = floor(socket.b*48.+.5);
			float original = floor(identity*48.+.5);
			vec2 cell = vec2(mod(original,7.),floor(original/7.))-3.;
			vec2 local = vec2(body.x,-body.y);
			vec2 p = cell+vec2(.518,.515)*local;
			float speed = socket.r*2.-1.;
			float intensity = abs(speed);
			// 五档共用一块青金石。同一扇高窗在慢区散成银雾，在快区凝为窄而明亮的金箔。
			float fast = max(.0,speed); // 行列乘积为两倍或四倍，刻度分别是半档和满档。
			float slow = max(.0,-speed); // 半速与四分之一速，沿相同的对数间距过渡。
			float seams = ore(vec3(1.94*p+vec2(cloud,.36*cloud),3.746)); // 石纹固定在原来的材料坐标。
			float rift = abs(sin(4.32*p.x+1.73*p.y+seams*6.6+cloud*.942)); // 细小的矿脉分岔。
			float marble = 1.-smoothstep(.0,.095,rift); // 露出金云母的断口。
			float bare = step(.752,seams)*.7+.38*cloud; // 高处的抛光层先磨穿。
			float contrast = 1.+.45*fast-.35*slow; // 只推开石面明暗，不锐化整张画面。
			float detail = 1.+.86*fast-.68*slow; // 慢区保留大纹理，快区显出拉丝。
			vec3 stone = vec3(.112,.307,.329); // 中央常速区保留原矿的青色。
			stone *= (m==19?1.146:.946)*(.746+.368*seams+.287*cloud+.061*grain);
			stone += detail*(vec3(.06,.071,.061)*(marble*bare+.19*brush)+vec3(.057,.033,.016)*band(seams-.648,.0018));
			stone = pietra(p,stone,seams,sky+.3*cloud,fast);
			float vault = sin(wpos.x*.519-wpos.z*.537+beat*.098); // 高窗随升降掠过石面。
			stone *= .798+.202*smoothstep(-.889,.571,vault+.168*cloud);
			stone += vec3(.076,.095,.097)*band(u+y*.615-2.-4.9*s,16.)*seams;
			stone += heat*vec3(.119,.014,-.041)+dusk*vec3(.041,-.035,.047)+zenith*vec3(.079,.053,-.008);
			float grey = dot(stone,vec3(.25,.68,.07)); // 按釉面的原亮度分离颜色和细节。
			stone = grey+(stone-grey)*(1.+.30*fast-.55*slow);
			stone = max(vec3(.0),.245+(stone-.245)*contrast+slow*vec3(.063,.084,.135)-fast*vec3(.0,.049,.073));
			// 反照横跨整块甲板。同一簇窗棂只改变光缝宽度、亮度和反射层的粗糙度。
			vec2 glass = (wpos.xz-vec2(-.62,2.88))/vec2(2.588,1.77); // 光学中心不跟随托盘的原始编号。
			float arc = length(glass+vec2(.69*s,.41*vault))+.024*(cloud-.5); // 影像在细微的不平处弯折。
			float fresnel = abs(fract(arc*.83+.097*s)-.5); // 一圈内主反光和它的内侧复像。
			float width = .041+.152*slow-.029*fast; // 银雾比金线宽一个数量级。
			float highlight = band(fresnel,width*width); // 主镜面。
			float caustic = band(fresnel-.087,.28*width*width); // 第二层薄釉将高窗分成两线。
			float rail = band(inset-.793,.00051); // 旧铜框内侧的接缝。
			float border = band(inset-.701,.00086); // 角钉压出的细槽。
			vec3 leaf = mix(vec3(.793,.87,.949),vec3(1.27,.793,.251),min(1.,fast*1.75)); // 斜切面分出银色与黄铜色。
			float glint = (.109+.613*fast+.037*slow)*(.638+.471*seams+.245*cloud); // 宽反射的峰值较低。
			stone += leaf*intensity*glint*(highlight+caustic*(.27+.46*fast));
			stone += fast*vec3(.489,.241,.039)*band(seams+.078*cloud-.692,.00101); // 金脉只在高光下显色。
			c = stone*(1.-.213*edge-.122*border);
			if (m==20) { c = mix(vec3(.28,.231,.143),leaf,intensity*.72); }
			if (m==33) { c *= vec3(.511,.69,.653); }
			float glancing = abs(local.x+.37*local.y-.41*vault); // 铜条上的同向亮斑，满排种植后仍能识别。
			float polish = band(glancing,.009+.114*slow-.006*fast); // 窄带在快区收紧。
			c += leaf*intensity*((.153+.66*fast+.27*slow)*rail+edge*(.073+.34*polish));
			float foil_edge = band(inset-.735,.00069); // 末端两档在陡斜面上形成两层不同宽度的反照。
			c += leaf*(fast*(.826+.291*fast)*foil_edge+slow*.182*border);
			// 轨道即将开动时，一束倒影沿承台的侧梁滑向真实的进给方向。
			if (phase>6.91 && phase<13.83) {
				vec2 origin = vec2(mod(id,7.),floor(id/7.))-3.;
				bool vertical = phase<10.48;
				float row = mod(origin.x+origin.y-lunar.x+3.,7.)-3.;
				float delta = vertical ? row-origin.y : mod(origin.x+row-lunar.x+lunar.y+3.,7.)-3.-origin.x;
				float start = vertical ? 6.91 : 10.48;
				float stop = vertical ? 10.48 : 13.83;
				float pilot = smoothstep(start,start+.408,phase)*(1.-smoothstep(stop-.441,stop,phase));
				float across = abs(vertical ? local.x : local.y);
				float along = (vertical ? local.y : local.x)*sign(delta);
				float channel = abs(across-.649);
				float sweep = (phase-start)/(stop-start); // 光斑在每次交接中沿轨道通过两遍。
				float spot = along-(fract(2.*sweep)-.5)*2.41; // 过了止点才折回另一侧。
				float upper_rail = step(3.5,abs(delta)); // 进给与回程分属光泽不同的两片轨面。
				if (underfeed) { upper_rail = 1.-upper_rail; }
				vec3 lamp_color = mix(vec3(.676,.823,1.),vec3(1.12,.811,.411),upper_rail); // 保留双梁的金属差别。
				float beam = band(channel,.00091)*band(spot,.043)+.131*rail; // 折返时的细线反射。
				c += lamp_color*step(.5,abs(delta))*pilot*beam*(.814+.327*charge);
			}
			if (socket.g>.5 && phase<14.36) {
				// 两排钢齿嵌在相对的铜边。由实际即将被压的承台携带，即使换向、换轨也不脱离。
				float close = smoothstep(3.9,8.,phase); // 合闸前先露出齿面。
				float bite = smoothstep(13.81,14.36,phase); // 闩靴落下时才伸向格心。
				vec2 jaw = abs(local); // 压头始终在前后两条梁上。
				float serration = abs(fract(local.x*3.92+.5)-.5)*2.; // 单齿的两块斜面。
				float seat = .724-.046*close-.187*bite; // 连续的钢制齿根。
				float blade = jaw.y-seat+(.247+.054*close+.087*bite)*(1.-serration); // 朝格心伸出的金属刀口。
				float strip = 1.-smoothstep(.629,.69,jaw.x); // 两只角钉之间的开槽。
				float steel = smoothstep(-.026,.026,blade)*strip; // 有厚度的齿尖。
				float slot = band(blade+.043,.0023)*strip; // 刃口下方的炽红反光。
				float heatline = (.73+.17*charge+.28*close)*band(jaw.y-.705,.014); // 槽口始终亮着。
				c = mix(c,c*vec3(.76,.32,.26)+vec3(.193,.012,.004),.84);
				c += vec3(1.27,.103,.019)*(heatline+.431*rail+.472*slot);
				vec3 iron = mix(vec3(.164,.059,.031),vec3(1.,.711,.336),serration); // 两侧迎光程度不同。
				iron += vec3(1.281,1.08,.657)*band(blade-.039,.00166);
				c = mix(c,iron,steel*(1.-smoothstep(.732,.794,jaw.y)));
			}
			if (abs(socket.b*48.-following)<.392) {
				// 每次只选一枚，发光珐琅沿托盘的真实倒角折走，红色警示仍留在中央。
				vec2 corners = abs(body.xy);
				float bevel = max(inset,(corners.x+corners.y)*.54);
				float line = band(bevel-.803,.00153);
				float locked = smoothstep(7.49,8.326,phase);
				float glint = .28+.72*smoothstep(.34,.77,min(corners.x,corners.y));
				vec3 mark = mix(vec3(.085,1.26,.765),vec3(.86,1.466,1.077),glint*line);
				c += mark*(line*(1.32+.85*locked+charge*.747)+(.35+.52*locked)*glint*edge);
			}
			// 两组承台的受光面分开。上层收天光，下桥有工序反射。
			c += vec3(.124,.124,.104)*smoothstep(.11,2.81,wpos.y);
			c *= 1.-.286*smoothstep(.0,1.435,-wpos.y);
		} else {
			float spill = band(y-8.,1.) + band(y+4.1,.64) + band(u+10.2,.94);
			c += cold*spill*(.022+metal*.12) + warm*spec*.02;
			c *= .94+.31*band(u+3.5+4.*s,15.);
			if (m==3 || m==4) { c += metal*(.133+.21*band(u+10.,4.)); }
			if (wpos.y<-.05) { c *= .83; }
		}
	}
	c *= shade;
	float tick = pow(1.-fract(beat),5.);
	if (m==9) { c = vec3(.117,.772,1.176)*(.78+.171*tick+.16*charge); }
	if (m==10) { c = vec3(1.38,.735,.213)*(.82+.14*cloud); }
	if (m==11) { c = vec3(1.77,1.41,.816); }
	if (m==12 || m==14) {
		// 矿脉内部折射、晶尖和沿切面的二次像。矿浆用相同晶格。
		float streak = sin(body.x*14.+body.y*.97+body.z*3.4+cloud*1.8);
		float shards = sin(dot(body, normalize(n.yzx+vec3(.34,.65,.81)))*6.+beat*.5);
		float echo = abs(sin(body.y*1.97-body.x*1.6+.6*cloud));
		float facets = .48*dot(n,vec3(.82,.34,.21))+.68*(1.-face);
		float base = .05+.36*sq(1.-face)+.26*sat(dot(n,vec3(.176,.876,.384)))+.12*cloud;
		base += .05*sq(streak)+.13*band(body.y-.75*sin(beat*.74),.22)+.06*tick+facets;
		c = mix(vec3(.006,.095,.312),vec3(.024,.87,1.35),max(.0,base))*shade;
		c += vec3(.0,.175,.22)*max(.0,shards)*echo+vec3(.14,.52,.603)*band(echo-.18,.006);
		c += vec3(.391,.928,1.229)*pow(sat(shine.r),4.);
		if (m==14) { c = mix(vec3(.79,.092,.013),vec3(1.8,1.1,.417),base); }
		c += vec3(.027,.091,.061)*shine;
	}
	if (m==13) {
		float flow = ore(vec3(q.x*4.,(wpos.y+beat*9.)*.54,q.z*5.));
		if (carriage) { flow = .261+ore(vec3(wpos.x*5.29,(wpos.y+beat*4.63)*2.831,wpos.z*4.13))*.78+.281*rim; }
		c = mix(vec3(.731,.061,.008),vec3(1.728,.937,.207),.05+flow*.86+tick*.1);
	}
	if (m==15) {
		float rad = length(body.xy);
		float polar = atan(body.y,body.x);
		c = mix(vec3(.793,.402,.133),vec3(1.49,1.138,.692), .29+.432*cloud+.27*sin(polar*3.+beat*.13));
		c += vec3(.086,.085,.087)*band(rad-.846,.0043);
		c *= 1.-.13*sat(sin(polar*6.+1.3));
		c *= .75+.25*pow(abs(sin(polar*30.)),.046);
	}
	if (m==16 || m==22) {
		float led = (.5+.5*sin(wpos.x*.239+wpos.z*.26+beat*.036));
		float portion = .14+.49*led+.26*cloud;
		c = mix(vec3(.041,.128,.257),vec3(.318,.816,1.116),portion);
		if (m==16) {
			float streak = .21*ore(body*12.4)+.34*ore(body*5.3);
			c = mix(vec3(.013,.035,.134),vec3(.044,.373,.623),streak);
			c *= .714+.248*sin(body.x*8.+body.y*6.);
		} else {
			float plume = .618+.269*cloud+.114*sat(3.*abs(sin(wpos.x*.29)));
			c *= .92+.24*plume;
			c = mix(c,vec3(.33,.12,.64)*plume,dusk);
		}
		c = mix(c, vec3(.836,.276,.096)*portion,heat*.71);
		if (m==22) { c = mix(c, vec3(1.,.764,.458)*portion,zenith*.68); }
	}
	if (m==29 || m==30 || m==31) {
		// 球面投影使用顶点坐标。经纬纹理随球体转动，光照与背光保持世界方向。
		vec3 sphere = normalize(body);
		float marble = .53*ore(sphere*3.61)+.27*ore(sphere*8.41)+.14*ore(sphere*22.8)+.06*ore(sphere*42.);
		float lat = sphere.y*37.7+marble*12.3;
		float daylight = sat(dot(n,normalize(vec3(-.71,.6,.39)))*.77+.42);
		vec3 desert = mix(vec3(.138,.41,.691),vec3(.325,.926,.985),sat(.5+.288*sin(lat)+.17*sin(lat*2.4)));
		c = desert*(.17+daylight*.926)+vec3(.113,.46,.76)*pow(1.-face,1.7);
		c += vec3(1.,.845,.47)*spec_lamp*1.066;
		if (m==30) {
			float plumes = sin(lat*.844+marble*35.);
			c = mix(vec3(.852,.196,.021),vec3(1.595,1.088,.52),.147+.353*plumes+.571*marble);
			c += vec3(.252,.531,.416)*pow(1.-face,1.5);
		}
		if (m==31) {
			c = vec3(.992,.787,.565)*(.135+daylight*.898)*(.433+marble);
			c += cold*rim*.448;
		}
	}
	if (m==39) {
		// 整段同色的细金嵌丝由榫缝出槽。下梁蓝钢，上梁象牙，与石板两端的行进标记相呼应。
		vec3 wire = mix(vec3(.097,.527,.861),vec3(1.127,.678,.218),socket.r);
		c = wire*(.671+.251*face+.246*coupled)+vec3(.763,.597,.389)*(.233*rim+.582*spec);
	}
	if (m==38) {
		// 倾斜浇包中的矿液薄膜，边缘凝出氧化壳，白热处留在涡心。
		float radius = length(body.xy);
		vec2 flow = body.xy;
		float twist = beat*.43+radius*1.56;
		flow = mat2(vec2(cos(twist),sin(twist)),vec2(-sin(twist),cos(twist)))*flow;
		float lode = ore(vec3(flow*3.01,beat*.511))+.24*ore(vec3(flow*9.33,beat*.39));
		float crust = smoothstep(.736,.916,lode)*smoothstep(.13,1.,radius);
		c = mix(vec3(1.387,.359,.037),vec3(1.991,1.186,.543),lode);
		c *= 1.-.741*crust;
	}
	if (m==37) {
		float fill = smoothstep(6.78,9.24,phase)*(1.-smoothstep(13.34,14.85,phase));
		float lode = ore(vec3(wpos.x*1.89,wpos.y*.66+beat*1.018,wpos.z*1.217));
		c = mix(vec3(.199,.042,.009),vec3(1.57,.269,.113)+vec3(.481,.816,.276)*lode,fill*.771+.228);
	}
	if (m==36) {
		vec3 light = mix(vec3(.16,.815,1.373),vec3(1.442,.482,.073),smoothstep(.03,.34,heat));
		c = light*(.397+shade*.51+charge*.25+rim*.33)+.711*vec3(1.,.931,.816)*pow(sat(shine.r),2.4);
	}
	if (m==35) {
		vec3 tint = mix(vec3(.06,.671,1.42),vec3(1.43,.41,.039),heat);
		tint = mix(tint,vec3(.631,.735,1.48),max(astral,dusk));
		tint = mix(tint,vec3(1.42,.822,.27),zenith);
		float progress = .5+.5*cos(87.9646*feed+atan(wpos.y-.22,wpos.x+.56)*7.);
		c = tint*(.444+.311*face+.174*charge+coupled*(.369+.576*progress));
		c += vec3(.658,.523,.308)*(rim+spec*.37);
	}
	if (m==17) { c = vec3(.249,.986,1.224)*(1.+.49*charge); }
	if (m==28) { c = vec3(.91,.657,.31); }
	if (m==21 || m==27) { c = vec3(1.245,.203,.073); }
	if (instrument && coupled>.0 && wpos.z>-5.196 && wpos.z<9.676 && abs(wpos.x+.62)<9.43) {
		// 日轮的斜光沿升起的立柱推动一道窄亮边。翻面后透过蓝珐琅的光从相邻轴射出。
		float transfer = smoothstep(10.399,11.541,phase);
		float radial = mix(wpos.x+.62,wpos.z-2.88,transfer);
		float crest = 1.-smoothstep(.0,2.94,abs(radial)-unfold*4.173);
		float height = smoothstep(-1.56,2.75,wpos.y);
		float shine = smoothstep(.718,1.,height);
		vec3 light = mix(vec3(.162,.587,1.058),vec3(1.17,.562,.153),transfer);
		vec3 low = mix(vec3(.013,.153,.287),vec3(.039,.093,.165),transfer);
		if (m==18 || m==19 || m==33) {
			// 釉面保留倍率底色。高处镀金，背光处透出深蓝色横断面。
			float edge = max(abs(body.x),abs(body.y));
			vec3 incidence = vec3(.264,.153,.043)*shine+low*(1.-height)*.453;
			vec3 limb = band(edge-.803,.00054)*light*.269;
			float aperture = band(wpos.x+.431*wpos.z-6.59*cos(PI*feed),1.071);
			float call = 1.-step(.48,abs(socket.b*48.-following));
			c += coupled*(incidence*unfold+limb*crest+aperture*light*.094+.276*call*vec3(.32,.927,1.));
		} else if (m<9 && m!=7) {
			c += coupled*unfold*(light*.119+height*vec3(.182,.119,.042))*(.204+reflectance)*(.532+.6*rim);
		}
	}
	if (m>=48 && m<=52) {
		float radius = length(body.xy);
		float tooth = sin(7.*atan(body.y,body.x)+beat*.277);
		float open = registration.y;
		float focus = band(radius-(14.46-phase)*5.53,.34)*step(13.36,phase);
		float gleam = (.21+.86*open)*(.883+.127*tooth)+.881*focus+.68*eclipse;
		vec3 brass = vec3(.91,.482,.109);
		vec3 pearl = vec3(1.21,.949,.563);
		vec3 opal = vec3(.164,.743,1.31);
		if (m==48) { c = .165*c+brass*(.189+.386*gleam); }
		if (m==49) { c = .217*c+brass*(.264+.659*gleam); }
		if (m==50) { c = .183*c+pearl*(.252+.892*gleam); }
		if (m==51) { c = c*.187+vec3(.012,.036,.088); }
		if (m==52) { c = .17*c+opal*(.247+.779*gleam); }
		c *= .724+.279*shade;
	}
	if (instrument && registration.y>.001 && (m==18 || m==19 || m==33 || (m>=48 && m<=52))) {
		// 拼合后才接通反射镜。截影的前进方向、半径、食甚都取自真实的日轮与近星。
		vec2 solar = vec2(wpos.x+.62-2.588*max(lunar.x,lunar.y),wpos.z-2.88)/4.827;
		float rdisc = length(solar);
		float rplanet = length(solar-occultation.xy)-occultation.z;
		float aperture = (1.-smoothstep(.982,1.021,rdisc))*registration.y;
		float occlusion = 1.-smoothstep(-.102,.111,rplanet);
		float limb = band(rplanet,.000339);
		float corona = band(rdisc-.99,.000141);
		float penumbra = 1.-smoothstep(.107,.867,abs(rplanet));
		vec3 aureole = vec3(1.46,.781,.263);
		vec3 glaze = c*vec3(.508,.604,.779)+vec3(.012,.044,.091);
		if (m>=48) {
			c += aperture*(.637*limb+.156*penumbra)*aureole;
		} else if (socket.g<.4) {
			c = mix(c,glaze,aperture*occlusion);
			c += aperture*(aureole*(.087*(1.-occlusion)+.288*limb)+vec3(.041,.106,.239)*penumbra);
		}
		c += aureole*corona*eclipse*.656*registration.y;
	}
	if (m==53) {
		c = mix(vec3(.298,.691,.932),vec3(1.136,.739,.262),socket.g)*(.624+.28*charge);
	}
	if (m==45) {
		// 星盘上的每一个活动销编码到一只实物承座，选中时孔和板同亮。
		float guide = 1.-step(.44,abs(socket.b*48.-following));
		vec3 enamel = mix(vec3(.062,.624,1.233),vec3(1.44,.759,.18),socket.g);
		c = vec3(.016,.037,.059)+.036*c+socket.r*enamel*(.817+.29*charge+1.603*guide+.481*face);
	}
	if (m==46) {
		vec3 tint = mix(vec3(.057,.538,1.21),vec3(1.32,.725,.264),.094+.772*smoothstep(10.48,11.51,phase));
		c = c*.156+tint*(.739+.322*charge)*(.437+.563*face);
	}
	if (m==47) {
		float field = sat(1.-length(body.xy));
		c = c*vec3(.091,.156,.272)+vec3(.012,.038,.082)+vec3(.029,.097,.153)*(rim+.754*field);
	}
	if (m>=42 && m<=44) {
		// II、V 的光从固定扇面透出，读数环经过刻度桥中点时会遮住两侧的光路。
		float travel = m==42 ? changeover : (m==43 ? 1.-changeover : min(changeover,1.-changeover));
		float home = 1.-smoothstep(.003,.138,travel);
		float color_index = m==44 ? smoothstep(.34,.66,changeover) : (m==43 ? 1. : 0.);
		vec3 glass = mix(vec3(1.41,.651,.129),vec3(.114,.801,1.348),color_index);
		float shine_pin = pow(sat(dot(r,normalize(vec3(.57,.55,-.64)))),14.);
		float intensity = m==44 ? .589+.24*home : .285+.77*home;
		c = glass*(intensity+.116*charge*home)+vec3(1.,.951,.79)*(.13+.413*shine_pin+.257*rim);
	}
	if (m==40 || m==41) {
		// 厚透镜和窗后灯箱共用电源。最后一响换到朱红滤片。
		vec3 tone = mix(vec3(.147,.944,1.551),vec3(1.671,.424,.058),smoothstep(.09,.47,warning_dial.y));
		tone = mix(tone,vec3(1.844,.178,.047),smoothstep(.6,.89,warning_dial.y));
		float open_lamp = warning_dial.x;
		if (m==40) {
			float focus = pow(face,4.91);
			float ray = pow(sat(dot(r,normalize(vec3(.0,.93,.239)))),17.);
			c = vec3(.142,.032,.018)*(.49+.93*focus)+vec3(.32,.335,.372)*(rim+.37*spec);
			c += tone*open_lamp*(.337+.647*focus+.328*tick)+vec3(1.,.86,.64)*(.594*ray+.47*open_lamp*focus*focus);
		} else {
			float lip = smoothstep(.399,.588,abs(body.y));
			float side = smoothstep(1.661,2.198,abs(body.x));
			c = vec3(.057,.071,.097) + open_lamp*tone*(.183+.074*side+.056*charge)*(.985-.45*lip);
			c *= .982+.018*cos(166.*body.y);
			if (open_lamp>.001) { c = mix(c,panel_signal(body.xy,c,tone),open_lamp); }
		}
	}
	if (m==23) {
		// 暗色百叶由长边连续进料。七条线分三档，端部包胶辊与这道花纹等线速滚动。
		float row = (wpos.z-2.88)/1.77;
		float dist_run = row< -1.5 ? travelled.x : (row>1.5 ? travelled.z : travelled.y);
		float link = fract((wpos.x+dist_run)*2.317);
		float slat = smoothstep(.0,.132,link)*(1.-smoothstep(.866,.971,link));
		float lip = band(link-.164,.0018)+.35*band(link-.839,.0018);
		float edge_band = abs(body.y);
		float ridge = smoothstep(.522,.657,edge_band);
		float slit = band(edge_band-.497,.00044);
		float nib = band(link-.447,.0031)*band(edge_band-.582,.0037);
		float light = .134+.616*band(wpos.x-11.16,2.376);
		c = vec3(.029,.042,.054)+vec3(.077,.094,.124)*slat;
		c += vec3(.038,.042,.052)*lip+vec3(.142,.091,.052)*ridge*slat;
		c += vec3(.457,.279,.112)*slit*.681+vec3(.484,.381,.194)*nib;
		c += vec3(.054,.062,.064)*(.56*cloud+.31*grain);
		c *= .532+.72*light;
		c += heat*vec3(.094,.028,.011)*ridge;
		// 每拍从远端沿来敌方向逐段点亮两根导轨。保留暗色行走面，敌人和弹道不会被盖住。
		if (warning_dial.x>.0 && warning_dial.y>.1) {
			float wave = fract(warning_dial.z+.132*(wpos.x-16.21));
			float head = smoothstep(.0,.157,wave)*(1.-smoothstep(.17,.517,wave));
			vec3 tint = mix(vec3(1.67,.496,.064),vec3(1.63,.108,.04),smoothstep(.61,.847,warning_dial.y));
			c += tint*warning_dial.x*(.132+.769*head)*(.62*slit+.761*nib+.096*ridge*slat+.107*band(edge_band-.491,.019));
		}
	}
	if (m==24) { c = vec3(1.04,.713,.263) * (.74+tick*.236); }
	if (!carriage) {
		// 近井壁保留黑位，中远景在背光里逐段散开。
		float mist = 1.-exp2(-max(dist-23.,0.)*.0161);
		float skylight = band(wpos.x/max(-wpos.z,1.)-.06,.19);
		vec3 air = vec3(.004,.037,.073) + vec3(.043,.162,.217)*skylight;
		air = mix(air,vec3(.108,.036,.032)+vec3(.181,.078,.035)*skylight,heat);
		air = mix(air,vec3(.044,.03,.108)+vec3(.125,.044,.208)*skylight,dusk);
		air = mix(air,vec3(.016,.032,.116)+vec3(.085,.043,.116)*skylight,astral);
		air = mix(air,vec3(.098,.104,.147)+vec3(.174,.176,.174)*skylight,zenith*.719);
		if (m==29 || m==30 || m==31 || m==32) { mist*=.36; }
		if (m==7 || m==2 || m==16) { mist*=.59; }
		if (m==16 || m==22 || m==15 || m==9 || m==12 || m==13 || m==14 || m==11 || m==10) {
			mist *= .36;
		}
		c = mix(c,air,clamp(mist*.773+smoothstep(77.,122.,dist)*.084,0.,.92));
		// 避免热工层的漫反射覆盖远井背景。
		if (m!=13 && m!=14) {
			c *= 1.-.21*heat;
		}
		// 让前层读得出轮廓，弱化远处差速机，不让重复的亮齿抢走球心。
		c *= 1.-(.27+.344*astral+.142*dusk)*smoothstep(50.,84.,dist);
		c *= 1.-.57*smoothstep(.28,.676,v.y);
	}
	if (eclipse>.001) {
		float dark = carriage ? .204 : .748;
		if (m==29) {
			// 行星挡住光源时只留下外缘透光，反射带被太阳的暖色背光取代。
			vec3 edge = vec3(.179,.738,1.39)*pow(1.-face,1.859);
			edge += vec3(1.,.556,.166)*pow(1.-face,4.54);
			c = mix(c,vec3(.014,.032,.088)+c*.069+edge,eclipse);
		} else if (m!=30 && m!=11 && m!=9 && m!=17) {
			c = mix(c,c*vec3(.13,.34,.654)+vec3(.055,.116,.138)*rim,eclipse*dark);
		}
	}
	if (carriage && drive_left.w+drive_right.w>.015) {
		float source = catch_light(drive_left,n,r)+catch_light(drive_right,n,r);
		c += source*signal_tint*(.319+reflectance*.71);
	}
	if (carriage && underfeed && coupled>.001 && phase>8. && wpos.y<4.5 && wpos.z>-8. && wpos.z<10.) {
		c += casting_light(n,r,reflectance)*coupled;
	}
	if (carriage && unfold>.003 && abs(wpos.x+.62)<9.354 && abs(wpos.z-2.88)<6.341 && wpos.y<3.6) {
		float shade_cast = bridge_shadow(wpos)*unfold;
		c *= mix(vec3(1.),vec3(.527,.604,.713),shade_cast);
	}
	if (carriage && wpos.y<-.1) {
		// 桥下的光由埋在十字槽内的传动轴反射，不改变两边的天光。
		float recess = 1.-smoothstep(-2.37,-.18,wpos.y);
		float groove = max(band(sin((wpos.x+.62)*PI/2.588),.053),band(sin((wpos.z-2.88)*PI/1.77),.054));
		float kiln = smoothstep(.0,.52,heat)*coupled;
		vec3 under = mix(vec3(.034,.312,.455),vec3(1.061,.252,.041),kiln);
		c += under*(.143+groove*.363)*(1.-.63*kiln)*recess*unfold*(.51+.437*reflectance);
	}
	if (vespers.x>.0){
		float lord=vespers.y;
		float falling=vespers.z;
		vec3 edge=mix(vec3(.244,.296,1.),mix(vec3(.967,.739,.493),vec3(1.,.588,.317),falling),lord);
		if(carriage){
			// 两个世界的受光面都是塔上刻面。红齿继续使用原本的高危色。
			if(m!=21 && m!=27){
				c *= mix(vec3(.674,.755,1.137),mix(vec3(.954,.919,.981),vec3(.828,.893,1.051),falling),lord);
				c += edge*(.075+.049*falling)*(lamp+2.1*rim)*mix(.4,1.,reflectance);
				if(m==18 || m==19 || m==33){
					float ice=sin(1.17*wpos.x-1.745*wpos.z+beat*.513);
					c += (.68+.17*ice)*mix(vec3(.037,.012,.092),mix(vec3(.044,.031,.053),vec3(.014,.031,.054),falling),lord);
				}
				if(oculus.y>.0){
					vec4 pane=lancet(wpos);
					c*=1.-.069*oculus.y+.138*pane.a;
					c+=pane.rgb*pane.a*(.044+.137*lamp+.217*rim)*(.659+.341*reflectance);
				}
			}
		} else {
			float weight=smoothstep(12.,117.,-wpos.z);
			c=c*mix(vec3(.674,.558,.913),vec3(.843,.724,.692),lord)*(1.-.391*weight);
			c+=edge*(.184*rim+.036*lamp)+vec3(.011,.016,.046)*weight;
		}
		// 沿花窗的轴线投到承台。托盘抬高时光斑会先爬过铜边，右侧最后保留窄窄的蓝光。
		float closing=transit.x*(1.-lord);
		if(closing>.0001 && m!=21 && m!=27){
			if(carriage){
				vec2 pane=(wpos.xz-vec2(-.62,2.88)-wpos.y*vec2(-.317,-1.197))*vec2(.0794,.0441);
				float umbra=length(pane+vec2(1.865,-.723)*transit.y)-1.;
				float nightshade=1.-smoothstep(-.21,.152,umbra);
				float grazing=exp2(-umbra*umbra*133.);
				float pale=pow(1.-abs(wnorm.y),2.);
				float late=smoothstep(.57,.96,transit.x);
				vec3 fringe=mix(vec3(.221,.639,1.007),vec3(.976,.742,.594),late);
				c*=1.-closing*nightshade*vec3(.183,.232,.108);
				c+=fringe*smoothstep(.0,.19,closing)*grazing*
					(.034+.072*rim+.128*reflectance+.11*pale);
				c+=closing*late*vec3(.118,.041,.009)*(.343+rim+reflectance)*lamp;
			} else {
				c*=1.-closing*vec3(.039,.171,.095);
				c+=rim*closing*vec3(.087,.039,.067);
			}
		}
		c+=vespers.w*edge*.098;
	}
	if (carriage && vespers.y>.0 && (wave_count>0 || (chime_light.x+chime_light.y+spots[0].w+winding.z+iris_light.w+max(.0,embers)+aircut.w+casing.w+compression.x+compression.z+compression.w)>.001)) {
		// 以甲板镜头的固定标定反投影。兼容渲染的翻转帧缓冲不能拿来判定钟线左右。
		vec3 ray=wpos-CAMERA_POSITION_WORLD;
		vec2 px=vec2(711.,400.)+vec2(ray.x,-dot(ray,vec3(.0,.7749445,-.6320293)))*2150./max(.1,-dot(ray,vec3(.0,.6320293,.7749445)));
		float on_deck=smoothstep(-.936,.018,wpos.y); // 高处承台和脚点仍使用相同半平面。
		if (chime_light.x+chime_light.y>.0 && on_deck>.0) {
			float mask=1.-smoothstep(-2.,2.,field_border(px)); // 与判定同步，未过桥的敌人不受光。
			if(mask>.0) {
				bool anvil=(m==18 || m==19 || m==20 || m==33) && socket.g>.5 && phase<14.36; // 齿口需与暗区区分。
				c=mix(c,divide_metal(c,px,reflectance,anvil),on_deck*mask);
			}
		}
		if(iris_light.w>.0){
			// 映在珐琅上的虹膜随投影口径接近。法线一转，光就从托盘沿边滑走。
			vec3 port=normalize(vec3((iris_light.x-.5)*.81,.57-(iris_light.y-.31)*.253,-.817)); // 与破口对应的仰角。
			float angle=length(r-port)/max(.021,.561*iris_light.z); // 瞳心反射与真实视线的夹角。
			float ring=angle+.103*wear; // 漆釉内的冷却纹打断轮廓。
			float glare=exp(-6.13*abs(ring-.779))+.422*exp(-3.237*abs(ring-1.023)); // 低清倒影，留出脚下刻线。
			float spread=exp(-.917*ring*ring); // 同轴散射。
			float caustic=.149+.521*reflectance+.476*rim; // 表镜和弧面优先受光。
			vec3 shine=vec3(1.,.573,.216)*glare+vec3(.467,.352,.251)*spread; // 从白金降到琥珀色。
			float roll=smoothstep(.146,.937,dot(n,port)); // 竖起的盘背收不到直射。
			c+=iris_light.w*shine*(caustic*(.317+.299*roll)*(.416+.43*cloud+.154*grain));
		}
		if(winding.z>.0){
			vec2 ray_to_eye=px-winding.xy; // 各实体倒映主眼的位置。
			vec4 back=recoil_fan(ray_to_eye); // 向内收的三次反光。
			float lip=clamp(.167+.591*reflectance+.634*rim,.0,1.); // 金轨和高起的棱边接收更强的反光。
			float tooth=cos(atan(ray_to_eye.y,ray_to_eye.x+.001)*60.+TAU*winding.w); // 被拨过的六十个刻痕。
			float trail=.236+.764*pow(max(.0,tooth),5.); // 只有金属边缘接到分度的侧光。
			c*=1.-back.w*(.319*back.z+.261*(1.-lip));
			c+=back.w*lip*(back.y*vec3(.096,.449,.779)*(.193+.762*trail)+back.x*vec3(.792,.871,.927));
		}
		if (aircut.w>.001) {
			vec2 dir=vec2(cos(aircut.z),sin(aircut.z));
			vec2 diff=px-aircut.xy;
			vec2 fan=vec2(dot(diff,dir),dot(diff,vec2(-dir.y,dir.x)));
			// 由真实投影视口取当前六翼的轮廓。悬在空中的桥面先截到这束光，羽尖的暗部更锐。
			float altitude=clamp((plumage_origin.z-32.)*.077,.0,1.);
			float rise=clamp(wpos.y*.071,-.186,.376);
			// 视锥外仍未入镜的羽梢不会突然拖出方边。焦影先导，真正的翼影随离地高度靠近身体。
			vec2 shade_origin=mix(plumage_origin.xy,aircut.xy,.369+.211*altitude-rise*.67);
			vec2 local=plumage_origin.xy+(px-shade_origin)*(.912+rise*.089);
			vec2 pane=(local-frame_rect.xy)/frame_rect.zw;
			float visibility=max(.0,min(min(pane.x,1.-pane.x),min(pane.y,1.-pane.y)));
			float inside=smoothstep(.008,.166,visibility)*plumage_origin.w;
			float umbra=.0;
			if (inside>.002){
				vec2 reach=vec2(6.81+9.28*altitude-6.41*rise)/frame_rect.zw;
				umbra=texture(pinions,pane).a*.237;
				for(int j=0;j<8;j++){
					float a=float(j)*2.39996323;
					vec2 tap=vec2(cos(a),sin(a))*sqrt(.114*float(j)+.068);
					umbra+=texture(pinions,pane+reach*tap).a*.095375;
				}
			}
			// 主眼的焦影早于前翼越过桥面，给下一次掠过留出不挡屏的先兆。
			float tube=length(fan*vec2(.841,1.));
			float focus=1.-smoothstep(19.,115.+7.*altitude,tube);
			float lead=exp(-.034*abs(tube-86.))*smoothstep(.0,71.,fan.x);
			float mantle=max(focus*.611,umbra*inside*(.397+.181*rise));
			c*=1.-aircut.w*mantle;
			c+=vec3(.978,.751,.446)*aircut.w*lead*.318;
		}
		if(embers>=.0 && (m==18 || m==19 || m==20 || m==33)){
			int id=clamp(int(identity*48.+.5),0,48); // 在自己的机座内查找烫痕。
			vec4 trace=temper[id]; // 当前这块表镜上最后一次接触的光束。
			float age=clamp((embers-trace.x)/.783,.0,1.); // 热痕依次由白炽降至琥珀，再沉入釉面。
			if(age<1. && trace.y>.001){
				vec4 span=etching[id]; // 两端均随托盘的局部坐标旋转。
				vec2 offset=vec2(body.x,-body.y)-span.xy; // 沿玻璃面的平面坐标。
				vec2 segment=span.zw-span.xy; // 当时照射路径的最后一段。
				float s=clamp(dot(offset,segment)/max(.00001,dot(segment,segment)),.0,1.); // 垂足落在两端之外时截回端点。
				float gap=length(offset-segment*s); // 最短退火距离。
				float bleed=.61+.43*cloud+.166*grain; // 金箔不平整处先冷却。
				float band=gap*bleed/(.813+.163*age); // 细小色散向外发展。
				float pool=.277*exp(-2.28*band*band)+.469*exp(-11.*band*band); // 表镜的余温。
				float seam=exp(-54.*abs(band-.288-.433*age)); // 浅层釉折射形成的一线熔边。
				vec3 coals=mix(vec3(1.,.258,.035),vec3(.087,.461,1.),trace.z); // 金属轨道暖，追随光沿途冷。
				c+=coals*(pool+.296*seam)*trace.y*(.381+.619*s)*(1.-smoothstep(.0,1.,age))*(.54+rim+.36*bleed);
			}
		}
		if (spots[0].w>.001){
			for(int i=0; i<3; i++) {
				vec4 spot=spots[i];
				float d=length((spot.xy-px)*vec2(1.,1.237))/max(1.,spot.z);
				float flux=.73*(1.-smoothstep(.09,1.17,d))+.217*exp(-8.87*abs(d-.957))+.211*exp(-.92*d); // 镜背受热，表面刻纹仍在。
				vec3 spectrum=i==2?vec3(.067,.47,1.):vec3(1.,.321,.057); // 追随光的冷色只在最内层趋白。
				c+=mix(spectrum,vec3(1.,.961,.811),exp(-6.72*d))*flux*spot.w*(.828+.51*rim);
			}
		}
		// 随每块机件的现时姿态反光，台面判定和丝毫未动的轮座都不作折射偏移。
		if (wave_count>0 || compression.x+compression.z+compression.w>.001){
			vec2 site=(px-frame_rect.xy)/frame_rect.zw; // 落点在战场画幅中的位置。
			vec4 front=transmission(site); // 取样该处接收到的波。
			float gloss=smoothstep(.247,.937,reflectance); // 铜面受光比例。
			float skim=pow(max(.0,1.-abs(wnorm.y)),2.); // 近竖直的倒角更容易接住掠射光。
			float metal=.081+.276*rim+.294*gloss*gloss+.477*skim*gloss; // 折边比正面接收更多光。
			vec3 incident=vec3(1.,.689,.327)*front.z+vec3(.473,.788,1.)*front.w; // 混合钟体暖光和井内冷光。
			float occluded=(.31+.69*lamp)*(.23+.77*gloss); // 保留承台梁下的遮挡。
			c*=1.-(.236*compression.x+.133*compression.z+.147*compression.w)*(.59+.41*lamp);
			c+=incident*metal*(.591+.409*lamp)+c*incident*.281*occluded;
			vec2 axis=(fulcrum-site)*vec2(1.7775,1.); // 片元到瞳心的方向，横纵同尺度。
			float r=length(axis); // 沿投影面的散射距离。
			vec3 illumination=normalize(vec3(axis.x,.471,-axis.y)); // 机台上方光源的入射方向。
			float facet=pow(max(.0,dot(n,illumination)),4.); // 面对主眼的棱面才会突然亮起。
			c+=vec3(1.,.685,.354)*compression.z*(facet+.531*rim+.411*skim)*(.063+.19*gloss)/(1.+r);
			c+=vec3(.161,.589,.964)*compression.w*(.074+.174*gloss)*(.376+skim+rim);
		}
		vec2 measure=abs(px-casing.xy);
		c+=casing.w*vec3(.993,.647,.37)*exp(-measure.x*.026-measure.y*.0057)*(.258+.426*rim);
	}
	if (carriage && lamp_count>0) {
		// 织布机投射的棱镜红光。坡度、明暗和入射角都由实际翻动中的受光面决定。
		float red = .0;
		for(int i=0; i<8; i++){
			if(i>=lamp_count) break;
			vec3 delta = wpos-emitters[i].xyz;
			float along = dot(delta,optics[i].xyz);
			float radius = max(.117,along*optics[i].w);
			float distance_to_axis = length(delta-optics[i].xyz*along);
			float d = distance_to_axis/radius;
			float footprint = (1.-smoothstep(.568,1.085,d))+.53*exp2(-7.89*d*d);
			footprint += .253*(1.-smoothstep(.0,1.861,d));
			red += footprint*(1.-smoothstep(radii[i],radii[i]+1.71,along))*emitters[i].w*(.32+.68*max(.0,dot(n,-optics[i].xyz)))*step(.0,along);
		}
		c = c*(1.-vec3(.0,.516,.56)*min(1.,red))+vec3(.981,.033,.026)*red;
	}
	vec3 vcol = max(c,vec3(.0));
	ALBEDO = min(vcol,.69) + .303*(1.-exp(-max(vcol-.69,vec3(.0))*3.16));
}
