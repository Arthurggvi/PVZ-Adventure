// 主眼和翼上群眼共用解剖曲面。眨动改变眼睑在球面上的极角，瞳孔、虹膜和巩膜在后方连续转动。
shader_type spatial;
render_mode cull_disabled, fog_disabled, ambient_light_disabled, specular_disabled;
#include "res://shaders/adventure/clock_tower/lancet.gdshaderinc"

uniform sampler2D letters : filter_linear_mipmap, repeat_enable;
uniform bool colony;
uniform vec4 fixation; // 凝视方向、眨眼、个体差异。群眼由 MultiMesh 分眼输入。
uniform float eclipse;
uniform float breath;
uniform float tension;
uniform float injury;
uniform float decay;
uniform float speculum=-1.; // 坠落时光阑里的角膜反光，仅镜像启用。
uniform float overflight=-1.; // 制动时依次扫过翼眼的天光，负数为停驻。
uniform float consecration=-1.; // 线视相位，负数为空。眨眼使用原来的眼窝骨架。
// 主天窗在世界坐标中的出光方向。每只眼按自身姿态找虹膜里光线汇合的那一侧。
uniform vec3 clerestory=vec3(-.758,.622,.53);
varying flat vec3 incident_axis;
varying vec3 sphere;
varying vec3 normal_view;
varying vec3 local_view;
varying vec2 tissue;
varying float longitude;
varying flat vec4 watch;
varying float wetness;
// 皮下的短羽继续在睑板上采样。露出的羽枝才逐渐接管法线、次表面色和逆光。
varying vec3 follicle;
varying float emerged;

float square(float v){return v*v;}
float hash21(vec2 p){
	vec3 a=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	a+=dot(a,a.yzx+33.33);
	return fract((a.x+a.y)*a.z);
}
float noise(vec2 p){
	vec2 a=floor(p);
	vec2 f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(hash21(a),hash21(a+vec2(1,0)),f.x),mix(hash21(a+vec2(0,1)),hash21(a+1.),f.x),f.y);
}
float bell(float x,float width){return exp(-square(x/width));}

float aperture(float x,float side,float close) {
	// 眼裂不是椭圆。内外眦高低略有不同，上睑承担闭合动作的主要行程。
	float q=pow(max(.0,1.-x*x),.367);
	float oblique=.044*x-.051*x*x+.014+.019*sin(3.*x);
	float meet=oblique-(.154+.034*cos(4.17*x)-.022*sin(6.03*x))*q;
	meet-=.0024*side;
	float arc=side>.0?.652-.041*x+.033*sin(4.213*x+.383):-.542-.029*x-.027*cos(4.174*x+1.033);
	// 外眦在眼球的极点前收束成角。内唇共用闭合线，转到侧面也不会露出方形的眼裂。
	float ring=max(.003,1.-x*x);
	float flare=clamp((1.-1.11386*x*x)/ring,.0,1.);
	float join=flare*pow(ring,.086)*(1.+.161*x*x);
	return mix(meet,oblique+q*arc,join*(1.-close));
}
float crease(float x,float side){
	return (side>.0?.116:.179)-.043*x*x+.012*sin(3.556*x+side)+.006*cos(x*9.311+side);
}
float bulge_at(vec3 g,vec3 axis){
	float plane=dot(g,axis);
	return .058*square(max(.0,1.-(1.-plane*plane)/.218))*step(.0,plane);
}
vec3 lid_point(float x,float u,float side,float close,vec3 axis){
	float s=sqrt(max(.0,1.-x*x));
	float angle=mix(aperture(x,side,close),side*2.169,u);
	float rim=sin(min(u,.5)*3.14159265);
	float pad=smoothstep(.0,.027,u);
	float seam=crease(x,side);
	float thin=1.-.744*close;
	float depth=.008+.027*pad+.028*rim;
	depth+=.0061*bell(u-.013,.009)+.007*bell(u-.048,.032);
	depth+=(side>.0?.022:.013)*bell(u-seam+.046,.043)*(1.-.617*close)*s;
	depth-=.017*bell(u-seam,.019)*thin*s;
	depth+=.028*bell(u-seam-.058,.073)*thin;
	depth+=.012*bell(u-.182,.057)*sin(x*6.28+side*.8)*s;
	// 睑板随眼睑展开拉平。接近外眦处仍有细小褶皱，沿眼裂的切向延伸。
	depth+=.0062*bell(u-.078-.024*cos(4.72*x),.045)*sin(4.911*x+.943*side);
	depth-=.0042*bell(u-.148-.041*x-.009*cos(13.1*x),.011)*x*x;
	depth+=.0067*bell(u-.026,.02)*sin(11.313*x+side)*s;
	float lens=bulge_at(vec3(x,s*sin(angle),s*cos(angle)),axis);
	vec3 pt=vec3(x,s*sin(angle),s*cos(angle))*(1.+depth);
	pt.x*=1.+.147*pow(abs(x),3.);
	pt+=lens*axis;
	pt.z+=.095*pow(abs(x),3.);
	pt.y*=1.+.087*u;
	return pt;
}
// 两侧的膜折并不对称。泪湖取决于眼裂的开口，闭合时退入上下睑的内唇。
float crescent(vec2 p){
	float across=abs(p.x);
	float arch=p.y+.014+.019*sign(p.x);
	return across-.851-.024*sign(p.x)+.592*arch*arch-.089*arch;
}
vec3 lid_normal(float x,float u,float side,float close,vec3 axis){
	if(abs(x)>=.9989)return vec3(sign(x),.0,.0);
	vec3 du=lid_point(x,u+.001,side,close,axis)-lid_point(x,max(.0,u-.001),side,close,axis);
	vec3 dx=lid_point(x+.0008,u,side,close,axis)-lid_point(x-.0008,u,side,close,axis);
	return normalize(cross(dx,du))*side;
}
void vertex(){
	follicle=vec3(.0,.0,1.);
	incident_axis=normalize(transpose(MODEL_NORMAL_MATRIX)*clerestory);
	watch=colony?INSTANCE_CUSTOM:fixation;
	vec3 axis=normalize(vec3(watch.xy,1.));
	float lid=abs(UV.x);
	float u=max(.0,lid-1.);
	float side=sign(UV.x);
	tissue=vec2(u,side);
	longitude=UV.y;
	if(lid>7.){
		// 羽囊位于睑板参数空间，眨眼的皮肤挤压会缩短羽根之间的距离。长羽梢保留自身轮廓。
		float dx=(lid-7.86)/.553;
		float stem=UV.y;
		float x=VERTEX.x;
		float seam=VERTEX.y+watch.z*(.112*max(.0,side)+.031);
		float h=VERTEX.z;
		follicle=vec3(x,seam,side);
		vec3 spot=lid_point(x,seam,side,watch.z,axis);
		vec3 outwards=normalize(spot);
		vec3 tangent=normalize(vec3(.0,side*outwards.z,-side*outwards.y));
		vec3 along=normalize(cross(tangent,outwards))*side;
		VERTEX=spot+outwards*h;
		// 眶上羽簇沿翼骨铺开，打断远处一排过于整齐的圆边。
		if(colony){
			float part=smoothstep(.021,.927,stem);
			VERTEX+=part*(outwards*(.112+.106*abs(x))+tangent*.096+along*(.189*x));
		}
		float lift=smoothstep(.029,.612,stem);
		NORMAL=normalize(outwards+lift*(along*(.197*dx+.048*sign(dx))+tangent*(stem*.291-.117)));
		if(!colony && stem<.672){
			vec3 base=lid_normal(x,seam,side,watch.z,axis);
			NORMAL=normalize(mix(base,NORMAL,smoothstep(.171,.672,stem)));
		}
		tissue=vec2(dx,5.);
	}else if(lid>5.){
		tissue=vec2((lid-5.5)/.443,4.);
	}else if(lid>=2.99){
		tissue=vec2(lid>4.00001?fract(lid):lid-3.,lid>4.00001?3.:2.);
	}else if (lid>.01){
		float x=UV.y;
		VERTEX=lid_point(x,u,side,watch.z,axis);
		// 对实际褶皱曲面求偏导，让亮边跟随挤压的方向。最外侧两端为球极，采用解析极限。
		NORMAL=lid_normal(x,u,side,watch.z,axis);
	}
	sphere=VERTEX;
	if(lid<.01){
		vec3 g=normalize(NORMAL);
		sphere=g;
		vec3 planar=g-axis*dot(g,axis);
		float power=max(.0,1.-dot(planar,planar)/.218)*step(.0,dot(g,axis));
		VERTEX=g+axis*bulge_at(g,axis);
		float rim=pow(abs(g.x),3.);
		VERTEX.x+=.147*rim*g.x;
		VERTEX.z+=.095*rim;
		if(!colony && abs(g.x)>.636 && g.z>.131){
			float a=atan(g.y,g.z);
			float open_eye=min(aperture(g.x,1.,watch.z)-a,a-aperture(g.x,-1.,watch.z));
			float d=crescent(g.xy);
			float fold=.009*bell(d,.017)+.019*bell(d-.047,.039);
			VERTEX+=g*fold*smoothstep(.003,.174,open_eye);
		}
		NORMAL=normalize(g+1.064*power*planar);
	}
	normal_view=MODELVIEW_NORMAL_MATRIX*NORMAL;
	vec3 origin=(MODELVIEW_MATRIX*vec4(VERTEX,1.)).xyz;
	local_view=transpose(MODELVIEW_NORMAL_MATRIX)*(-origin);
}

// 虹膜卷缩轮两侧的基质隐窝。先将角度划成不等宽的拱，再让外围的纤维在拱肩处分成两支。
// 返回窝内透出的暗色、聚在外侧的亮纤维与沿弦的错位量。经线首尾都是窗格的边沿。
vec3 recess(float theta,float radius,float n,float seed,float rough,float twist,float blur){
	float x=theta*n;
	vec2 address=vec2(floor(x),seed*274.+n);
	float size=hash21(address+.317);
	float depth=hash21(address-.735);
	float bend=hash21(address+4.713)-.5;
	float active=smoothstep(.077,.574,size)*(.526+.474*depth);
	float reach=mix(.033,.143,depth);
	float along=(radius-.093*bend-.038*rough)/reach;
	float span=.082+.186*size;
	float arc=fract(x)-.5+bend*.251+.096*rough+(along*.071*twist-.013)*bend;
	float h=arc/span;
	float length2=h*h+along*along+rough*.24;
	float distance_to_rim=sqrt(max(.003,length2));
	float interior=1.-smoothstep(.316,1.03+8.*blur,distance_to_rim);
	float ridge=bell(distance_to_rim-1.081,.237+blur*6.41);
	float pressure=arc*exp2(-.791*length2)*active;
	float seam=1.-smoothstep(.344,.499,abs(fract(x)-.5));
	return vec3(interior*active,ridge*active,pressure)*seam;
}

// 角膜下的彩层随瞳孔张开向外压缩。经线输入沿单位圆取样，避免在两端的接缝拉出直线。
vec3 iris(vec2 point,float beat,float seed,float blur){
	float r=length(point);
	vec2 arm=point/max(.0001,r);
	float openness=1.-smoothstep(4.142,5.537,beat);
	float pupil=.281+.019*sin(.834*beat+.51*seed)+.008*sin(1.108*beat+seed*11.);
	pupil+=.158*openness+.112*injury-.058*tension;
	pupil=mix(pupil,.321+.073*openness+.024*tension,eclipse);
	pupil=clamp(pupil,.181,.567);
	float u=(r-pupil)/max(.001,1.-pupil);
	float d=max(.0,u);
	float low=noise(arm*3.641+seed*42.47);
	float variation=noise(arm*15.8+seed*17.69);
	float fold=.272+.297*(low-.5)+.167*(variation-.5);
	float detail=1.-smoothstep(.003,.021,blur);
	float guided=1.-smoothstep(.012,.079,blur);
	float whirl=.187*(low-.5)*(1.-d)+.054*(variation-.5)*d+.067*(noise(point*7.)-.5);
	float warp=noise(point*vec2(27.,31.)+.721*low+seed*43.);
	float grit=noise(point*73.+seed*94.38);
	float soil=warp-.5+.63*(grit-.5);
	float theta=.5+atan(point.y,point.x)/TAU;
	// 较大的组织孔沿卷缩轮分布。靠近虹膜根部还有尺寸更小、表面更浅的窗。
	float zone=fold+.036*(warp-.5);
	vec3 pit0=vec3(.0);
	vec3 pit1=vec3(.0);
	if(!colony && guided>.0 && r>.15 && r<1.13){
		pit0=recess(theta,d-zone-.085,27.,seed,soil,.873,blur);
		pit1=recess(fract(theta+.131),d-.713+.145*(low-.5),63.,seed+.181,soil,.778,blur);
		whirl-=guided*(.232*pit0.z+.091*pit1.z);
	}
	whirl+=guided*(.017*(warp-.5)+.008*(grit-.5));
	vec2 turns=mat2(vec2(cos(whirl),sin(whirl)),vec2(-sin(whirl),cos(whirl)))*arm;
	// 交缠的放射状基质分成有厚度的大束、细丝和透明层下的色素。小眼及远景逐级合并。
	float bed=noise(turns*(8.41+d*1.622)+63.726*seed);
	float knot=noise(turns*(27.14+d*2.317)+13.479*seed+.516*bed);
	float branch=noise(turns*(48.761+2.073*d)+.447*knot+8.326*seed);
	float thread=noise(turns*(113.8+d*4.967)+branch*.822+bed*1.063+.267*(grit-.5));
	float rete=noise(turns*(47.644+d*8.41)+warp*.369-.681*branch+12.82*seed);
	float haze=.118*noise(turns*19.3+point*6.418)+.21*rete+.18*warp+.162*grit+.33*branch;
	float film=noise(point*96.76+seed*21.38);
	thread=mix(.5,thread,detail);
	branch=mix(.5,branch,guided);
	float cord=mix(.346*knot+.286*branch+.368*thread,.178*knot+.209*branch+.174*thread+.439*haze,guided);
	float tow=(.22*low+.288*bed+.492*cord);
	float border=fold+.169*(knot-.5)+.059*(branch-.5);
	float ridge=bell(u-border-.041*soil,.028+blur*.624);
	float ruff=ridge*(.422+.804*warp)+.483*bell(u-border+.053,.037+blur*.694);
	float valley=bell(u-border+.055,.117);
	// 内圈断续的隐窝，外缘的透明褶沟不共用等距同心圆。
	float cavity0=noise(turns*(8.83+d*2.479)+.317*cord+seed*4.17);
	float cavity1=noise(turns*(15.783+d*3.744)+.286*bed+seed*37.);
	float hole=smoothstep(.497,.833,.718*cavity0+.282*cavity1-.879*abs(d-border-.146));
	float outer=d+.061*(bed-.5)+.026*(knot-.5)+.023*(branch-.5);
	float arcs=bell(outer-.706,.014+blur*.5)*smoothstep(.361,.872,low);
	arcs+=bell(outer-.782,.022+blur*.5)*smoothstep(.281,.756,bed);
	arcs+=bell(outer-.846,.011+blur*.5)*smoothstep(.139,.68,cavity1);
	arcs*=guided;
	float white=bell(outer-.757,.183)*smoothstep(.73,.923,noise(turns*(23.+6.81*d)+.519*knot));
	float lace=exp2(-square((cord-.537)/.041))*detail;
	float deep=.243+.628*clamp(2.341*(tow-.265),.0,1.);
	float scatter=clamp(deep+.226*(cord-.41)-hole*.338+.076*lace,.0,1.);
	vec3 ice=mix(vec3(.102,.192,.206),vec3(.546,.779,.828),scatter);
	ice+=vec3(.162,.164,.134)*smoothstep(.392,.911,tow);
	ice*=.718+.301*smoothstep(-.36,.251,-point.y)+.082*variation;
	vec3 under=mix(vec3(.132,.213,.224),vec3(.681,.739,.686),.11+.78*cord+.103*bed);
	vec3 slate=mix(under,ice,smoothstep(border-.122,border+.174,d));
	slate+=vec3(.142,.073,.017)*smoothstep(.487,.764,knot)*bell(u-.17,.183);
	slate+=vec3(.163,.181,.184)*(ruff*.663+white*.796);
	slate+=vec3(.077,.134,.167)*(thread-.5)-vec3(.057,.081,.047)*valley;
	slate-=vec3(.118,.153,.162)*(arcs+.366*hole);
	// 失速后虹膜保留冷色纤维，瞳缘露出内层的金红色。光线从下方的坠井照入。
	vec3 ember=mix(vec3(.119,.088,.067),vec3(.806,.654,.433),scatter);
	ember+=vec3(.814,.533,.165)*(.649*ruff+.364*white+bell(u-.052,.047)*(.33+.875*cord));
	ember+=vec3(.327,.143,.044)*bell(d,.31);
	ember*=.848+.474*smoothstep(-.043,.675,-point.y);
	vec3 flesh=mix(slate,ember,eclipse);
	float rings=smoothstep(.798,.982,r+.023*(knot-.5));
	flesh=mix(flesh,vec3(.028,.049,.067),rings*.931);
	flesh+=vec3(.063,.078,.082)*detail*(film-.5);
	// 翘起的拱肩让深层色素在背光处透出。更细的一层网状纤维打断会一直伸到瞳孔的放射线。
	if(!colony){
		float wall=.52*pit0.y+.25*pit1.y;
		float chamber=.744*pit0.x+.422*pit1.x;
		float crown=bell(u-border,.081);
		float lacebed=smoothstep(.421,.836,rete*.684+thread*.316);
		float trail=(.27+.73*lacebed)*(.087+.491*crown+.684*wall);
		vec3 tint=mix(vec3(.896,.827,.638),vec3(.861,.982,1.031),d);
		tint=mix(tint,vec3(1.341,.782,.237),eclipse);
		flesh*=1.-guided*(.77*chamber+.131*bell(u-border-.109,.063));
		flesh=mix(flesh,vec3(.201,.128,.092),guided*chamber*.234);
		flesh+=guided*(.394*tint*trail+.206*wall*tint+.127*vec3(soil));
		flesh+=detail*.072*noise(point*142.+tint.xy*51.)*(.3+.7*ridge);
		// 透入角膜的侧光在相反一侧聚焦成不完整的新月。形状由入射角、当前眼轴和睑板遮光决定。
		vec3 forward=normalize(vec3(watch.xy,1.));
		vec3 tangent=normalize(cross(vec3(.0,1.,.0),forward));
		vec2 source=vec2(dot(incident_axis,tangent),dot(incident_axis,cross(forward,tangent)));
		float transverse=length(source);
		float orientation=max(.0,-dot(arm,source)/max(.002,transverse));
		float sidelight=smoothstep(.097,.66,transverse)*smoothstep(-.28,.193,dot(incident_axis,forward));
		float caustic=bell(d-.674-.161*(1.-transverse)-.053*(bed-.5),.214)*pow(orientation,3.64);
		flesh+=sidelight*(.177+.648*scatter)*caustic*(flesh+.084*tint);
	}
	float margin=r-pupil+.019*(knot-.5)+.006*(variation-.5)+.008*soil;
	vec3 pit=vec3(.008,.012,.015)+vec3(.006,.013,.021)*r;
	float soft=.006+blur*.612;
	flesh*=.418+.582*smoothstep(.0,.075,margin);
	flesh+=vec3(.119,.093,.063)*bell(margin-.041,.011+blur*.548)*guided*(.66+.691*grit);
	return mix(pit,flesh,smoothstep(-soft,soft,margin));
}

// 角落的结膜血管。主干递细，在巩膜边缘分流，微小表面只保留血色。
float scleral_veins(vec2 p,float seed,float footprint){
	float x=abs(p.x);
	float side=step(.0,p.x);
	float q=seed+7.131*side;
	float flux=.0;
	for(int i=0;i<5;i++){
		float j=float(i);
		float id=hash21(vec2(q,j+.244));
		float start=.461+.302*id;
		float v=(x-start)/(1.-start);
		float y=(j-1.97)*(.124+.028*id)+.133*(id-.5);
		y+=.043*sin(v*5.116+j*3.98+q)+.022*sin(v*11.183+id*5.701);
		float tilt=(side+id-1.)*.184;
		y+=tilt*(v-.63)+.072*pow(max(x-.41,.0),1.823);
		float trunk=p.y-y-.009*sin(v*19.65+6.11*j);
		float width=.0019+.0042*id+.0017*v;
		float stroke=bell(trunk,max(.002,width)+footprint);
		float branch=(v-.441)*(.123+.163*id)*sign(id-.47);
		float leaf=bell(trunk+branch-.011*sin(v*17.7),.0029+footprint);
		stroke+=.891*(1.-smoothstep(.319,.407,v))*leaf;
		flux+=stroke*smoothstep(.0,.611,v)*(.316+.757*id);
	}
	return flux*(1.-smoothstep(.002,.027,footprint));
}

// 逆照进入球面的视线，取凹虹膜处的交点。反射沿前表面运动，不能跟着彩层一起平移。
vec2 refracted_disc(vec3 g,vec3 direction,vec3 forward,float radius){
	vec3 u=normalize(cross(vec3(0.,1.,0.),forward));
	vec3 v=cross(forward,u);
	vec2 coord=vec2(dot(g,u),dot(g,v));
	float bulge=max(.0,1.-dot(coord,coord)/.218);
	vec3 cap=normalize(g+(u*coord.x+v*coord.y)*(.997*bulge));
	vec3 r=refract(-normalize(direction),cap,.746);
	float gap=.019+.088*bulge*bulge;
	vec2 offset=vec2(dot(r,u),dot(r,v))*gap/max(.192,-dot(forward,r));
	return (coord+offset)*vec2(colony?1.083:1.218,1.)/radius;
}

void fragment(){
	emerged=.0;
	vec3 pos=sphere;
	vec3 n=normalize(normal_view);
	vec3 view=normalize(VIEW);
	if(dot(n,view)<.0) n=-n;
	vec3 incident=reflect(-view,n);
	float t=watch.w;
	float side=tissue.y;
	float u=tissue.x;
	vec3 key=normalize(vec3(-.46,.743,.481));
	float light=.31+.69*max(.0,dot(n,key));
	float falloff=pow(1.-clamp(dot(n,view),.0,1.),2.);
	vec3 gold=mix(vec3(1.,.754,.519),vec3(.975,.278,.129),eclipse);
	vec2 q=pos.xy;
	float pore=noise(q*18.9+t*.147);
	float fine=noise(q*57.2);
	vec3 c=vec3(.0);
	if(abs(side)<.5){
		// 随视轴转动的虹膜在角膜内侧。法线中的穹顶仍留在前面，形成不跟着瞳孔一起走的天光反射。
		vec3 globe=normalize(pos);
		vec3 z=normalize(vec3(watch.xy,1.));
		float size=mix(.444,.453,eclipse)+.014*sin(53.*t);
		if(colony)size+=.032+.03*sin(19.263*t);
		vec2 disk=refracted_disc(globe,local_view,z,size);
		// 虹膜向角膜缘过渡时被细小的角膜褶皱折射，不能在巩膜上画出圆规般的边。
		disk*=1.+smoothstep(.48,1.,length(disk))*(.019*(pore-.5)+.011*(fine-.5));
		float r=length(disk);
		float blur=max(length(dFdx(disk)),length(dFdy(disk)));
		float footprint=max(length(dFdx(q)),length(dFdy(q)));
		float a=atan(globe.y,globe.z);
		float hi=aperture(q.x,1.,watch.z)-a;
		float lo=a-aperture(q.x,-1.,watch.z);
		float shade=mix(.261,1.,smoothstep(-.021,.294,hi));
		shade*=.694+.306*smoothstep(-.033,.161,lo);
		shade*=.812+.188*smoothstep(.0,.519,hi+lo);
		float root=pow(abs(q.x),2.13);
		vec3 white=mix(vec3(.856,.842,.796),vec3(.559,.339,.251),root);
		if(!colony && abs(q.x)>.361 && footprint<.027){
			white-=vec3(.037,.187,.202)*scleral_veins(q,t,footprint);
		}
		white+=vec3(.057,.072,.094)*(pore-.5);
		white+=vec3(.021,.032,.048)*fine;
		white*=.846+.127*light-.218*falloff;
		float corner=smoothstep(.792,.951,abs(q.x)+.039*(pore-.5));
		white=mix(white,vec3(.209,.062,.049)+vec3(.36,.203,.147)*fine,corner);
		float sac=bell(abs(q.x)-.867-.013*(pore-.5),.032)*(.45+.55*fine);
		white+=vec3(.197,.097,.083)*sac;
		vec3 pigment=white;
		if(r<1.17 && dot(globe,z)>.16){
			vec3 pattern=iris(disk,breath,t,blur);
			// 角膜缘有一圈半透明的灰蓝色过渡带。
			float fade=smoothstep(.908-blur,.994+blur,r+.021*(pore-.5));
			vec3 limbus=mix(vec3(.221,.328,.406),vec3(.361,.271,.223),eclipse);
			pigment=mix(pattern,limbus,fade*.659);
			pigment=mix(pigment,white,smoothstep(.96-blur,1.096+blur,r+.014*(fine-.5)));
			// 角膜缘薄弧始终朝向天窗对侧，散焦或眼皮闭合时没有完整的发光圆。
			float grazing=dot(incident_axis,z);
			float reflected=max(.0,-dot(incident_axis,globe-z*dot(globe,z))/.44);
			float arc=pow(reflected,5.)*smoothstep(-.29,.211,grazing)*(1.-smoothstep(.71,1.,grazing));
			arc*=bell(r-1.012,.063+.5*blur)*(.61+.539*pore);
			pigment+=mix(vec3(.519,.727,.916),vec3(.873,.513,.29),eclipse)*.213*arc;
		}
		c=pigment*shade;
		if(speculum>=.0 && dot(globe,z)>.13){
			float quartz=bell(r-.634,.219)*(.133+.411*fine)+bell(r-.355,.049); // 钟口的暖光被肌束分割。
			c+=vec3(1.,.443,.084)*speculum*quartz*(.163+.616*pore)*shade;
		}
		if(overflight>=.0 && dot(globe,z)>.22){
			float transit=overflight-(colony?.367+.516*t:.374); // 掠过天井后由内向外扫过虹膜。
			float urgency=bell(transit,.261); // 仰角的光阑在半途中打开。
			float fibers=bell(r-.518,.189)*(.671+.367*fine)+.643*bell(r-.748,.037+.63*blur); // 只擦亮虹膜，不填平瞳孔。
			vec3 heat=mix(vec3(.397,.706,1.),vec3(1.,.479,.083),eclipse); // 日蚀后由蓝焰转为暖金。
			c+=heat*shade*urgency*(.426+.689*pore)*fibers;
		}
		if(consecration>.0 && dot(globe,z)>.22){
			// 先由翼梢向中央收光。光源在有体积的角膜后面，受上下眼睑遮蔽。
			float when=consecration-(colony?.273+.331*t:.992); // 前翼与主眼让位的时差。
			float sustain=smoothstep(.0,.091,when)*(1.-smoothstep(4.,4.251,when)); // 四秒照射。
			float blaze=bell(when-.078,.089); // 睁眼一击最亮。
			float shutter=colony?(.12*sustain+blaze*.839):(.645*sustain+.825*blaze); // 群眼只维持余光。
			float fiber=pow(max(.0,pore*.6+fine*.4),1.56); // 自虹膜内部透出的纤维。
			float ring_light=bell(r-.474,.147)+.418*bell(r-.321,.043); // 保留瞳孔中的黑色深度。
			float core_light=bell(r,.162)*(.44+.86*blaze); // 接上光锥的角膜反光。
			vec3 heated=mix(vec3(1.,.754,.282),vec3(1.,.426,.099),eclipse); // 两阶段的虹膜分色。
			c+=shutter*shade*(heated*(.128*bell(r,.971)+(fiber+.428)*ring_light)+vec3(1.,.979,.931)*core_light);
		}
		// 反射的是拱形采光窗和一小段逆亮的表圈。光路独立于瞳孔，不会像贴花粘在眼球上。
		vec3 refl=reflect(-view,n);
		vec2 choir=refl.xy/(1.663+.452*refl.z);
		choir+=vec2(.081,-.127);
		choir.x-=.19*choir.y;
		float h=choir.y+.027*smoothstep(.0,.067,abs(choir.x));
		float panes=bell(choir.x,.052)*bell(h,.083);
		float grate=smoothstep(.051,.109,abs(fract(77.*choir.x+.23)-.5));
		float painted=smoothstep(.017,.053,h)*(.427+.573*grate);
		float lightway=bell(choir.x,.021)*bell(h+.007,.031);
		float sky=bell(choir.x-.064,.183)*bell(choir.y,.127);
		// 筒拱中相对的两排长窗。随着透镜接近，反射会扫过不同颜色的基质。
		vec2 dome=vec2(choir.x+.036,choir.y-.027);
		float frame=atan(dome.y,dome.x)+.012;
		float glare=smoothstep(.431,.893,sin(frame*13.+.291));
		float rib=bell(length(dome)-.163,.0237)*smoothstep(.0,.137,dome.y)*(.37+.63*glare);
		float lattice=.18+.82*smoothstep(.018,.061,abs(fract(112.*choir.x+73.*choir.y)-.5));
		float vault=bell(choir.x-.024*choir.y,.082)*bell(choir.y-.11,.015)*lattice;
		float rose=bell(length(choir-vec2(.02,-.013))-.189,.007)*smoothstep(-.021,.041,choir.y);
		float gleam=bell(length(choir-vec2(-.012,.017)),.012)+.713*bell(length(choir-vec2(.023,.014)),.009);
		float tear=bell(choir.x+.199,.026)*bell(-.027+choir.y+choir.x*.26,.009);
		vec3 beam=vec3(.879,.929,.973)*(.084*rose*smoothstep(.0,.061,choir.x)+.154*sky+lightway*.422+panes*painted*.572+gleam*.798);
		beam+=vec3(.859,.911,.959)*(.154*rib+.238*vault);
		if(!colony){
			// 角膜还映入穹顶两侧相对的长窗。按反射方向取圆柱经纬，眼球向下转动时窗格扫过瞳缘。
			float azimuth=atan(refl.x,refl.z);
			float slope=refl.y*inversesqrt(max(.031,1.-refl.y*refl.y));
			float height=slope-.107*sin(azimuth*1.11+.171)-.120;
			float head=.512*azimuth+1.516;
			float arched=fract(head*6.5)-.5;
			float cosine=cos(3.14159*arched);
			float open=1.-smoothstep(.378,.457,abs(arched));
			float jamb=1.-bell(abs(arched)-.158,.024);
			float lane=smoothstep(-.142,-.086,height)*(1.-smoothstep(.092,.166,height-.14*cosine));
			float sill=bell(height+.158,.024)+.62*bell(height-.091,.013);
			float pane=(lane*(.231+.366*cosine*cosine)*jamb+.48*sill)*open;
			float slit=bell(height-.026,.078)*bell(arched-.244,.063);
			float window=bell(azimuth+.871,.478)+.337*bell(azimuth-.637,.299);
			float low=1.-smoothstep(.014,.053,footprint);
			vec3 echo=vec3(.801,.89,1.)*pane+vec3(1.,.958,.853)*slit*1.86;
			beam+=echo*window*(.398+.233*eclipse)*low;
		}
		if(speculum>=.0){
			// 凸面角膜内映着十三枚叶尖。反射随光阑收口，瞳孔转动时反光留在角膜上。
			vec2 lens=refl.xy-vec2(-.091,.173); // 来自机台上缘的倾斜反光。
			float turn=atan(lens.y,lens.x+.0001); // 井口的方位角。
			float serration=cos(13.*turn-.741*speculum); // 相邻叶片的接缝。
			float line=length(lens)-.223-.378*speculum-.009*serration; // 光圈在凸面上压缩成椭圆。
			float glimmer=smoothstep(.251,.613,cos(turn-2.416)); // 仅上侧遇到破窗的白光。
			float glint=bell(line,.009+.953*footprint)*(.71+.269*serration); // 薄弧随接缝明灭。
			float shard=bell(length(lens-vec2(-.361,.302)),.047); // 破口残留的一点高光。
			beam+=vec3(.816,.939,1.)*glimmer*(.561*glint+.379*shard);
		}
		// 远离透镜的翼眼，窗棂小于一个像素时保留整面采光窗的反光。
		if(colony){
			float width=clamp(.76*footprint,.027,.091);
			beam+=vec3(.911,.954,1.)*bell(choir.x+.013,width)*bell(choir.y-.023,width*.794)*.361;
		}
		c+=(beam+vec3(.972,.674,.49)*tear*.617)*(.446+.554*shade)*smoothstep(-.017,.075,hi);
		float bridge=bell(min(hi,lo)-.012,.016);
		c+=vec3(.288,.197,.136)*bridge*max(.0,pore-.261);
		float wet=bell(lo-.016,.0068)*(1.-smoothstep(.643,.815,abs(q.x)));
		c+=vec3(.734,.781,.832)*wet*max(.0,sin(19.*q.x+.34))*max(.0,-refl.y);
		c+=vec3(.134,.173,.231)*falloff+gold*pow(max(.0,-refl.y),7.)*.049;
		if(!colony && abs(q.x)>.69){
			float d=crescent(q)+.0051*(fine-.5)+.0083*(pore-.5);
			float depth=min(hi,lo);
			float warm=smoothstep(-.033,.014,d)*smoothstep(-.011,.077,depth);
			float fold=bell(d,.011+footprint*.76);
			float plump=bell(d-.047,.034);
			vec3 bed=vec3(.382,.211,.193)*(.761+.231*pore+.137*fine);
			bed+=vec3(.187,.148,.134)*plump*shade;
			bed+=vec3(.147,.132,.119)*fold;
			bed*=.518+.483*smoothstep(.0,.143,depth);
			c=mix(c,bed,warm*.677);
			// 眨动挤压泪膜，睑缘细水线汇合成弧面高光。
			float sill=bell(lo-.063,.022)+.292*bell(hi-.097,.048);
			float spec=(fold*.64+bell(d-.035,.009)*.819)*sill;
			spec+=.498*bell(lo-.067+.008*pore,.008)*plump;
			c+=vec3(1.,.887,.813)*spec*(.127+.678*pore)*smoothstep(.0,.03,depth);
		}
		c*=.86+.14*smoothstep(.0,.32,1.-watch.z);
	} else if(side>4.5){
		float v=longitude;
		float taper=abs(u);
		float branch=v-.246*taper+.161*taper*taper+.008*pore;
		float barbs=noise(vec2(branch*72.,u*2.27));
		float height=v-(.071+.067*barbs)*taper;
		float atrium=smoothstep(.147,.753,height);
		float whorl=barbs-.5+.317*(fine-.5);
		emerged=colony?1.:smoothstep(.176,.718,height+.071*whorl);
		float breath_line=smoothstep(.038,.312,height);
		float shaft=bell(u,.141)*smoothstep(.033,.731,v);
		vec3 deep=vec3(.884,.726,.648)*(.93+.104*pore+.029*fine);
		vec3 nacre=mix(vec3(.927,.864,.798),vec3(.793,.816,.893),.163+.516*pore);
		c=mix(deep,nacre,atrium);
		c+=vec3(.17,.122,.05)*max(.0,barbs-.619)*atrium;
		c*=.867+.089*atrium+.061*taper+.126*(barbs-.5)+.043*shaft;
		c*=.917+.083*breath_line;
		c+=vec3(.16,.102,.051)*falloff*max(.0,pore-.328);
	} else if(side>3.5){
		// 每片眶外短羽沿自身的羽轴向后叠压。隆起处呈冷白色，根部能透出温暖的皮下色。
		float v=longitude;
		float h=v-.123*abs(u)+.031*u*u;
		float edge=abs(u);
		float yarn=noise(vec2(h*64.,u*.6));
		float down=smoothstep(.016,.74,v);
		vec3 bed=mix(vec3(.543,.389,.346),vec3(.912,.874,.847),smoothstep(-.11,.293,v));
		c=mix(bed,vec3(.938,.945,.963),down);
		c*=.716+.261*down+.066*edge+.073*(yarn-.5)+.054*bell(u,.093);
		c+=vec3(.181,.133,.087)*pow(falloff,1.3)*down;
	} else if(side>1.5){
		// 从软的眶隔过渡到固定的巩膜外筋。镀金仅在承接翼骨的深处。
		float body=step(2.5,side);
		float rib=.5+.5*cos(longitude*37.699+.74*sin(longitude*12.566));
		float fibres=noise(vec2(longitude*69.361+.863*sin(7.*u),u*3.81+.184*pore));
		float strands=noise(vec2(longitude*281.+u*2.411,u*6.03));
		float foam=.055*(strands-.5)+.061*(fibres-.5);
		float seam=bell(u-.244-.033*fibres,.027);
		float root=smoothstep(.463,.817,u);
		float foil=bell(rib-.71,.059)*root*smoothstep(.366,.646,fibres);
		vec3 warm=vec3(.761,.563,.507)+vec3(.093,.065,.067)*fibres;
		vec3 sheath=mix(vec3(.926,.887,.83),vec3(.801,.813,.837),.617*fibres+.164*strands);
		float tint=clamp(.764*rib+.549*root+.131,0.,1.);
		c=mix(warm,sheath,tint);
		c+=vec3(foam);
		c*=.736+.233*smoothstep(.27,.737,u)-.117*seam;
		c=mix(c,vec3(.95,.733,.441)*(.43+.71*light),foil);
		c*=1.-.209*body-.213*root;
	}
	if((abs(side)>.5 && side<1.5) || (side>4.5 && emerged<1.)){
		vec3 vane=c;
		if(side>4.5){
			u=follicle.y;
			side=follicle.z;
		}
		// 睑板上方是很薄的皮，睑缘与泪液保留柔和的粉红和窄条水光。
		float x=tissue.y>4.5?follicle.x:longitude;
		float corner=smoothstep(.56,.981,abs(x));
		float fold=crease(x,side);
		// 以睑板表面近似等弧长取样，避免闭合时纹理被拉成竖纹。
		float radius=sqrt(max(.11,1.-x*x));
		float span=radius*abs(2.169*side-aperture(x,side,watch.z));
		vec2 skin_uv=vec2(x,u*span);
		float skin=noise(skin_uv*vec2(9.61,11.82)+t*1.81);
		float plait=noise(skin_uv*vec2(38.21,54.61)+vec2(.419*skin,.787*fine));
		float fur=noise(skin_uv*vec2(94.8,87.33)+.76*plait);
		float grain=noise(skin_uv*vec2(211.71,193.81)+vec2(fur,-.848*plait));
		float speckle=(plait-.5)*.022+(fur-.5)*.037+(grain-.5)*.026;
		float roll=u-.0027*plait-.0023*skin-.001*fur;
		float lip=bell(roll-.0057,.0081);
		float crease0=bell(roll-fold,.0103)*(1.-.891*watch.z);
		float crease1=bell(roll-fold-.027,.0043)*(1.-.859*watch.z);
		float stain=.36*bell(u-.016,.027)+.193*corner+.167*skin+.129*plait;
		float blood=.0;
		if(!colony){
			vec2 capillary=vec2(x*1.108,(u-.102)*span+.034*(skin-.5));
			blood=scleral_veins(capillary,t+8.33*side,fwidth(x));
			blood*=smoothstep(.0,.063,u)*(1.-smoothstep(.106,.326,u));
		}
		float warmth=clamp(stain+.057*fur,.0,1.);
		vec3 tissue_base=mix(vec3(.958,.903,.871),vec3(.786,.814,.88),.173*skin+.164*corner);
		vec3 lid_color=mix(tissue_base,vec3(.692,.296,.284),warmth*.418);
		lid_color-=vec3(.019,.071,.089)*blood;
		lid_color*=1.-.142*corner-.041*plait+.034*fur;
		lid_color+=vec3(.991,.846,.801)*speckle;
		lid_color*=1.-.162*crease0-.069*crease1;
		lid_color+=vec3(.069,.051,.042)*bell(roll-fold+.026,.019);
		float crease2=bell(roll-.149-.041*x-.009*cos(13.1*x),.0056);
		lid_color-=vec3(.092,.114,.103)*crease2*x*x;
		c=mix(lid_color,vec3(.293,.073,.066),lip*(.449+.137*watch.z));
		c*=.814+.127*light-.329*exp(-u*76.);
		// 闭眼时露出一段浸在皮下的褪色箴言。自然展开，抬眼时藏回褶皱。
		if(!colony && side>.0){
			float text_line=u+.039*x*x+.006*sin(4.14*x)+.002*plait-.126;
			vec2 ink_uv=vec2(.463+.619*x,.25*(1.51-text_line*14.61));
			float ink=texture(letters,ink_uv).r;
			ink*=1.-smoothstep(.024,.035,abs(text_line));
			ink*=(1.-smoothstep(.618,.91,abs(x)))*smoothstep(.293,.718,.457*skin+.321*fur+.222*plait);
			c=mix(c,vec3(.234,.137,.095),ink*(.103+.421*watch.z));
		}
		float tear=bell(u-.006,.0041)+.162*bell(u-.019,.004);
		float coat=pow(max(.0,incident.y),15.)+.517*pow(max(.0,-incident.y),6.);
		c+=vec3(.98,.874,.74)*tear*(.213+coat*.82)*(.363+.687*fur);
		c=mix(c,vane,emerged);
		side=tissue.y;
		u=tissue.x;
	}
	c=mix(c,c+vec3(.067,.016,.01)*light,eclipse);
	c+=injury*(.128+.14*falloff)*vec3(1.,.6,.282);
	c*=1.-decay*.36;
	wetness=abs(side)<.5?1.:(side>1.5?.163:.233+.681*bell(u-.012,.018));
	if(side>4.5)wetness=mix(.233,.163,emerged);
	float indirect=mix(.369,.683,wetness);
	if(abs(side)>.5 && side<1.5)indirect+=.061;
	if(side>4.5)indirect+=mix(.061,.068+.15*smoothstep(.194,.611,longitude),emerged);
	if(oculus.y>.0){
		vec4 pane=lancet((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz);
		c*=1.-.059*oculus.y+pane.rgb*pane.a*.219;
		float gleam=pow(max(.0,dot(n,normalize(vec3(-.441,.58,.661)))),22.);
		c+=pane.rgb*pane.a*(.036*falloff+wetness*gleam*.369);
	}
	EMISSION=c*mix(vec3(.898,.871,.914),vec3(.949,.941,.967),eclipse)*indirect;
	EMISSION+=vec3(1.179,1.144,1.031)*smoothstep(.507,1.,decay);
	if(speculum>=.0){
		float fade=1.-smoothstep(.53,.973,length(q.xy)); // 镜像沉入护圈内部。
		EMISSION=c*vec3(.964,.946,.956)*(.146+speculum*.657)*fade;
		c*=.162*fade;
	}
	ALBEDO=c;
	ROUGHNESS=1.-.933*wetness;
}

void light(){
	vec3 n=normalize(normal_view);
	if(dot(n,VIEW)<.0)n=-n;
	float living=1.-smoothstep(1.4,1.98,tissue.y)+step(4.5,tissue.y)*(1.-emerged);
	float cornea=1.-smoothstep(.4,.73,abs(tissue.y));
	float along=dot(n,LIGHT);
	float backlight=1.-smoothstep(-.46,.0,dot(LIGHT,VIEW));
	float edge=1.-clamp(dot(n,VIEW),.0,1.);
	vec3 halfway=normalize(VIEW+LIGHT);
	float gleam=pow(max(.0,dot(n,halfway)),mix(38.,339.,wetness))*(.327+.633*wetness);
	vec3 lit=ALBEDO*(.948*max(.0,along)+.162*smoothstep(-.113,.247,along));
	vec3 wet=vec3(1.,.913,.796)*gleam+ALBEDO*pow(edge,3.)*.31;
	vec3 secondary=ALBEDO*(.761*max(.0,along)+pow(edge,3.)*.523);
	// 角膜上的遮蔽来自眼睑，透过的天光再由膜内多次散射，避免近景自阴影的条纹。
	vec3 diffuse=mix(lit,secondary,backlight);
	float film=1.-smoothstep(.0,.17,tissue.y>4.5?follicle.y:tissue.x);
	vec3 flesh=ALBEDO*(.237+.774*max(.0,.486+.514*along));
	flesh+=vec3(.317,.139,.061)*backlight*film*(.468+.379*edge);
	diffuse=mix(diffuse,flesh,living*(1.-cornea)*.587);
	float down=emerged;
	float down_root=down*(1.-smoothstep(.221,.711,longitude));
	// 角膜对远处天窗的透光补偿不能抹掉承台反射的距离衰减。
	float shade=LIGHT_IS_DIRECTIONAL?mix(ATTENUATION,1.,.891*cornea+.764*living*(1.-cornea)+.265*down+.474*down_root):ATTENUATION; // 日光穿过角膜和绒羽，局部补光受照射半径约束。
	// 薄而柔软的睑板吸收一部分正照光，睫缘的小面积湿光仍由角度决定。
	shade*=1.-.374*(living*(1.-cornea)+down_root);
	DIFFUSE_LIGHT+=(diffuse*(1.-.559*wetness)+wet)*LIGHT_COLOR*(1./PI)*shade;
}
