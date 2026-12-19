// 盐白飞羽。UV 的横向为左右羽瓣，纵向为每支独立的羽序与距根比例。
shader_type spatial;
render_mode cull_disabled, fog_disabled, ambient_light_disabled, specular_disabled;
#include "res://shaders/adventure/clock_tower/lancet.gdshaderinc"
uniform vec4 wind; // 绝对相位、腕角、腕升程和梢部阵风。
uniform float eclipse;
uniform float solemn;
uniform float plumage; // 每副翼各有方向、金箔和磨损，光照继续共用。
uniform float tension;
uniform float wrist; // 弧长 2.68 的腕节在翼展平面中的转角。
uniform float injury;
uniform float decay;
uniform bool ruff;
uniform sampler2D letters : filter_linear_mipmap, repeat_enable;
uniform mat4 housing; // 从翼骨到六翼共用的胸甲局部空间。
uniform vec3 sternum; // 主眼中心。
uniform vec4 shelter[16]; // 同侧三翼的十六枚骨杯。
uniform vec4 sockets[7]; // 眼窝中心和球半径。
varying float crown;
varying vec3 direction;
varying vec3 vane_tangent;
varying vec3 feather_color;
varying vec3 organ;
varying vec2 quill;
varying flat float sequence;
varying flat float vein;

float hash21(vec2 p){
	vec3 a=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));a+=dot(a,a.yzx+33.33);
	return fract((a.x+a.y)*a.z);
}
float jitter(float x){
	float i=floor(x);
	float f=fract(x);
	return mix(hash21(vec2(i,5.17)),hash21(vec2(i+1.,5.17)),smoothstep(.0,1.,f));
}
float square(float s){return s*s;}
// 磨蚀细节连续跨过骨面与羽枝。小于像素时向平均亮度收敛，不在每个金点留下方格。
float patina(vec2 st){
	vec2 k=floor(st);
	vec2 u=smoothstep(vec2(.0),vec2(1.),fract(st));
	float s=mix(hash21(k),hash21(k+vec2(1.,.0)),u.x);
	float b=mix(hash21(k+vec2(.0,1.)),hash21(k+vec2(1.)),u.x);
	return mix(mix(s,b,u.y),.5,smoothstep(.421,2.039,length(fwidth(st))));
}

void vertex(){
	sequence=floor(UV.y*.5+.034);
	float t=UV.y-sequence*2.;
	// 断开的羽束与原来的羽片共用羽序和羽轴行程，根部不会在两帧之间游离。
	if(sequence>=350.)sequence-=350.;
	vein=UV.x>1.5?UV.x:.0;
	if(vein>.1)t=.0;
	quill=vec2(vein>.1?.0:UV.x,t);
	vec3 n=NORMAL;
	vec3 stalk=vec3(max(.3,VERTEX.x),VERTEX.y-1.13,wind.w);
	organ=VERTEX;
	crown=.0;
	if(!ruff){
		for(int j=0;j<7;j++){
			vec4 p=sockets[j];
			if(p.w<.01) break;
			vec3 gap=(VERTEX-p.xyz)/p.w;
			crown=max(crown,exp(-.642*dot(gap,gap)));
			// 眶面向肩骨里凹陷，羽根和金丝从软骨背后绕开。离开杯沿再恢复原曲率。
			float sink=1.-smoothstep(.551,1.344,length(gap.xy));
			float beneath=p.z-p.w*(.587-.16*dot(gap.xy,gap.xy));
			VERTEX.z=mix(VERTEX.z,min(VERTEX.z,beneath),sink);
		}
	}
	float phase=sequence*13.219+plumage*42.356;
	float pattern=hash21(vec2(sequence+.056,plumage*37.118));
	float offset=cos(wind.x*1.528-VERTEX.x*.879+phase);
	if(!ruff){
		// 掌指迟于腕关节。腕骨之前的眼眶不会因羽梢弯曲脱离。
		float d=max(.0,VERTEX.x-3.14);
		float theta=wind.y*smoothstep(.0,2.862,d);
		float c=cos(theta),s=sin(theta);
		VERTEX.x+=d*(c-1.);
		VERTEX.z+=d*s;
		VERTEX.y+=wind.z*d*d;
		n.xz=mat2(vec2(c,s),vec2(-s,c))*n.xz;
		n.x-=n.y*wind.z*d*2.;
		stalk.xz=mat2(vec2(c,s),vec2(-s,c))*stalk.xz;
		stalk.y+=wind.z*d*d;
		// 两扇大翼向前支出腕部，掌骨向后折返。圆心与 seraph.gd 中的附眼共用。
		if(wrist>.001 && VERTEX.x>3.14){
			float dist=VERTEX.x-3.14;
			float span=min(dist,2.68);
			float rad=2.68/wrist;
			float bend=span/rad;
			float cv=cos(bend),sv=sin(bend);
			mat2 warp=mat2(vec2(cv,sv),vec2(-sv,cv));
			VERTEX.xy=vec2(3.14,rad+.213)+warp*vec2(dist-span,VERTEX.y-.213-rad);
			n.xy=warp*n.xy;
			stalk.xy=warp*stalk.xy;
		}
		// 每支大羽在腕骨末端获得独立的外撇和磨损长度。含金经页卷向侧面，收在羽片之间。
		if(vein<.1){
			float mature=1.-smoothstep(12.,55.,sequence);
			float sail=step(239.,sequence);
			float relation=smoothstep(.678,4.123,organ.x);
			float extent=t*t*relation*max(mature,sail)*.714;
			float sweep=hash21(vec2(sequence+13.2,plumage*7.09));
			float swing=(pattern-.511)*extent;
			VERTEX.x+=swing*.886;
			VERTEX.y+=(sweep-.617)*extent*.614;
			VERTEX.z+=extent*(.681-.856*sweep+.249*sin(phase+t*5.12));
		}
		float flex=max(.0,organ.x-1.13);
		float ripple=sin(wind.x-flex*.774)*.018+offset*.011;
		VERTEX.z+=t*t*(wind.w+ripple)*min(1.,flex*.385);
		VERTEX.y+=.027*offset*t*t*max(.0,.293+wind.w);
		// 活动羽面以眼眶为止点。收翼时上下两副相遇，交叠的覆盖羽沿眶后滑过。
		vec3 local=(housing*vec4(VERTEX,1.)).xyz;
		vec3 start=local;
		vec3 orb=(local-sternum)/vec3(2.419,1.723,1.739);
		float d2=dot(orb.xy,orb.xy);
		float push=1.-smoothstep(.637,1.174,d2);
		local.z-=push*max(.0,local.z-sternum.z+.964-.487*d2);
		if(abs(local.x)<8.97){
			for(int j=0;j<16;j++){
				vec4 cup=shelter[j];
				vec3 gap=local-cup.xyz;
				float radius=cup.w;
				float square_dist=dot(gap.xy,gap.xy);
				float radius2=radius*radius;
				if(square_dist<2.941*radius2 && gap.z>-radius){
					float ratio=square_dist/max(.0001,radius2);
					float contact=1.-smoothstep(.991,2.941,ratio);
					local.z-=contact*max(.0,gap.z+radius*(.524-.147*ratio));
				}
			}
		}
		// 铰链只有均匀缩放与镜像，转置后除以轴长平方即回到各翼自身空间。
		if(vein<.1)VERTEX+=transpose(mat3(housing))*(local-start)/max(.003,dot(housing[0].xyz,housing[0].xyz));
	} else {
		VERTEX.y+=.012*t*t*offset+.029*tension*t*sign(VERTEX.y);
		VERTEX.z+=.016*t*t*sin(wind.x*.753+phase);
	}
	direction=MODELVIEW_NORMAL_MATRIX*n;
	vane_tangent=mat3(MODELVIEW_MATRIX)*normalize(stalk);
}

void fragment(){
	float seed=hash21(vec2(sequence+19.61,plumage*37.118));
	float t=clamp(quill.y,.0,1.);
	float a=abs(quill.x);
	float local=t-.176*a+.053*a*a+.008*sin(quill.x*3.17+seed*17.);
	float step_id=floor(local*31.+.41*seed);
	float flaw=hash21(vec2(step_id,sequence+plumage*.133));
	float serration=.027*jitter(local*119.+sequence);
	// 羽支之间的真缺口随羽面转动，靠近镜头时仅沿外缘露底。
	float slit=smoothstep(.621,.854,flaw)*smoothstep(.421,.84,t)*(1.-smoothstep(.011,.044,fwidth(local)));
	float inside=abs(fract(local*31.+.41*seed)-.5);
	if(sequence<239. && a>.998-serration-slit*.63*exp(-square(inside/.103))) discard;
	vec3 n=normalize(direction);
	vec3 view=normalize(VIEW);
	if(dot(n,view)<.0) n=-n;
	float light=clamp(dot(n,normalize(vec3(-.438,.816,.422))),.0,1.);
	float rim=1.-max(.0,dot(n,view));
	float back=smoothstep(-.364,.928,organ.z);
	float edge=smoothstep(.807,.974,a);
	float feather_len=smoothstep(.04,.886,t);
	float root=1.-smoothstep(.764,3.49,length(organ.xy));
	float tuft=ruff?1.:.0;
	float q=smoothstep(.0,.072,fwidth(local));
	float fibres=.58*jitter(local*116.+seed)+.42*jitter(local*249.+seed);
	float comb=(fibres-.5)*(1.-q);
	float barb=(.5+.5*cos(local*453.98))*(1.-smoothstep(.001,.015,fwidth(local)));
	float axis=(1.-smoothstep(.005,.037+.394*fwidth(a),a))*(1.-smoothstep(.143,.874,t));
	float groove=exp(-square((a-.066)/.081));
	float cavity=.19+.372*feather_len+.193*back+.107*edge+.142*light;
	cavity*=.923+.086*light-.16*groove+.097*rim;
	cavity*=.951+.056*seed+.058*cos(organ.x*2.168+organ.y*.274);
	cavity*=1.-.379*root*(1.-tuft)-.192*(1.-feather_len);
	vec3 dark=vec3(.206,.137,.126);
	vec3 bone=mix(vec3(.984,.941,.897),vec3(.906,.929,.983),.331+.098*seed);
	vec3 loft=mix(dark,bone,clamp(.304+.824*cavity,.0,1.));
	loft+=vec3(.057,.061,.064)*(comb+.348*barb);
	loft+=vec3(.078,.065,.051)*axis;
	loft+=vec3(.089,.068,.044)*smoothstep(.61,.981,t)*(.713+.483*light);
	vec3 rim_color=mix(vec3(.881,.518,.242),vec3(1.,.633,.281),eclipse);
	// 金箔保留在短羽的残端，长羽从乳白逐渐过渡到背光下的灰紫。
	float leaf=jitter(local*38.57+seed*513.+quill.x*3.1)*.631+.369*jitter(quill.x*13.+seed*173.87+local*4.267);
	float silver=smoothstep(.639,.812,.378*jitter(local*17.+sequence)+.622*leaf);
	float small=ruff?1.:smoothstep(23.,109.,sequence);
	loft=mix(loft,vec3(.771,.418,.161)+light*vec3(.339,.441,.278),
	         silver*small*smoothstep(.592,.935,t)*.72);
	float soot=smoothstep(.538,.969,t*.441+.659*seed);
	float depth=smoothstep(.274,1.214,organ.z+.364*light+.067*seed);
	vec3 obsidian=mix(vec3(.077,.079,.118),vec3(.269,.286,.345),.29+.71*cavity);
	vec3 pallium=mix(vec3(.364,.341,.358),vec3(.983,.949,.886),smoothstep(.06,.863,cavity));
	vec3 after=mix(obsidian,pallium,smoothstep(.053,.633,depth+seed*.216+.21*float(ruff)));
	after*=1.-.241*soot*(1.-back*.717);
	after+=rim_color*(.063*soot+.033*barb*light+.464*silver+.091*edge);
	loft=mix(loft,after,eclipse);
	loft*=1.-.813*crown;
	float glint=smoothstep(.433,1.,dot(n,normalize(vec3(-.814,.277,.46))));
	loft+=rim_color*(.067+.112*eclipse)*glint*(1.-crown)*(.57+.43*feather_len);
	loft+=vec3(.026,.041,.079)*(1.-light)*rim;
	loft+=rim_color*(pow(rim,3.)*.323+barb*.014+injury*.076+tension*.037);
	loft*=1.-decay*.193;
	// 部分铸羽上仍有断代的刻字和金箔，剥落方向沿羽支，远距离自动过滤。
	if(!ruff && vein<.1 && sequence<101. && seed<.352){
		float width=quill.x+.21*sin(t*2.86+seed);
		float bay=floor(width*2.);
		float portion=fract(width*2.);
		vec2 id=vec2(t*.157+sequence*.163+seed*(.043+.008*plumage),.25*(mod(sequence+bay,4.)+.11+.78*portion));
		if(plumage>3.5)id.x=-id.x;
		float clarity=1.-smoothstep(.017,.064,fwidth(t));
		float incise=texture(letters,id).r*clarity;
		float grit=patina(vec2(t*107.,a*21.)+sequence*7.31);
		float bare=smoothstep(.12,.393,barb+.432*grit);
		bare*=smoothstep(.11,.257,t)*(1.-smoothstep(.837,.982,t));
		bare*=smoothstep(.059,.236,a)*(1.-smoothstep(.833,.959,a));
		loft*=1.-.592*bare*incise;
		loft+=vec3(.138,.092,.058)*bare*smoothstep(.821,.943,grit);
	}
	if((!ruff && sequence>239.) || sequence>=301.){
		// 镀金经页的起伏参与同一个光照与阴影通道。越到空悬的末端，破损和铜锈越重。
		float jag=.048*jitter(t*28.+seed*56.)+.042*patina(vec2(quill.x*19.,t*42.))-.037;
		float blister=.53*jitter(t*37.+quill.x*2.+sequence)+.47*patina(vec2(quill.x*29.,t*97.));
		float damage=max(a-.811,(t-.771)*1.923)+jag+blister*.193;
		if(damage>.327 || (blister>.921 && t>.541))discard;
		float brass=max(smoothstep(.087,.225,damage),smoothstep(.711,.866,blister));
		float rust=smoothstep(.183,.324,damage)+.152*blister;
		float graven=quill.x*1.85+.053*jitter(t*19.);
		vec2 marks=vec2(t*.339+sequence*.273,(mod(sequence+floor(graven),4.)+.02+.957*fract(graven))*.25);
		if(plumage>3.5)marks.x=-marks.x;
		float text=texture(letters,marks).r;
		float cut=texture(letters,marks+vec2(.0012,.0031)).r;
		float signet=text*smoothstep(.111,.292,t)*(1.-smoothstep(.768,.888,a))*(1.-smoothstep(.015,.083,fwidth(t)));
		vec3 page=vec3(.957,.938,.923)*(.798+.299*blister)*(1.-.563*signet);
		page+=vec3(.21,.18,.154)*max(.0,cut-text);
		vec3 vein_gold=vec3(.391,.128,.044)+vec3(.991,.817,.519)*pow(light,1.786);
		vein_gold+=vec3(.531,.327,.076)*max(.0,dot(reflect(-view,n),normalize(vec3(-.278,.717,.123))));
		vein_gold*=max(.276,1.-.521*rust);
		if(sequence>300.){
			// 肋壳延续到覆羽下方的鬃状金脊，剥落处露出暖色纤维。
			float groove=.81*jitter(t*61.+seed)+.19*blister;
			float spine=exp(-square((a-.147-.178*groove)/.148));
			brass=max(brass,.863*spine*smoothstep(.09,.751,t));
			vec3 ivory=mix(vec3(.467,.188,.116),vec3(.912,.863,.816),smoothstep(.13,.723,t+.211*blister));
			page=mix(page,ivory,.819);
			vein_gold+=vec3(.311,.191,.068)*pow(glint,3.);
		}
		loft=mix(page,vein_gold,brass)*(.857+.171*back+.072*t);
		loft*=mix(vec3(1.),vec3(.978,.921,.841),eclipse)*(1.-decay*.265);
		silver=brass;
	}
	// 天空散射只为阴面补一点底色，真正的明暗交给逐灯投影。
	vec3 atmosphere=mix(vec3(.219,.227,.285),vec3(.343,.346,.428),eclipse);
	if(vein>.1){
		vec2 plate=vec2(organ.x+.418*organ.y-.412*organ.z,organ.y+.723*organ.z-.187*organ.x);
		float broad=patina(plate*vec2(9.27,16.83)+.47*organ.z);
		float shade=patina(plate*vec2(43.737,72.49)+vec2(broad,organ.x*.87));
		float fine=patina(plate*vec2(127.,231.)+.717*shade);
		vec3 skin;
		if(vein>2.5){
			// 金银嵌丝在弯折处反射拱窗。低角度仍有暗侧，过肩时才掠过一线高光。
			vec3 reflected=reflect(-view,n);
			float level=reflected.y+.17*reflected.x-.214*reflected.z;
			float band=exp(-square((level-.543)/.201))+.513*exp(-square((level+.319)/.088));
			float cool=smoothstep(.0,.667,reflected.x);
			float worn=.813+.218*broad+.083*fine;
			skin=vein>3.5?vec3(.729,.486,.246):vec3(.486,.327,.222);
			skin*=worn*(.446+.341*light);
			skin+=vec3(.89,.774,.608)*band*(.48+.442*shade);
			skin+=vec3(.113,.151,.221)*cool;
		}else{
			// 翼骨上的褶皱汇向眼窝，轴向丝纹穿过低处的浅色金屑。
			float u=organ.x*3.172+.941*organ.z;
			float v=organ.y*7.475+.726*sin(3.34*u)+.267*jitter(u*4.397);
			float fold=abs(sin(.842*u+2.216*v+.317*jitter(5.46*v))+.187*(shade-.5));
			float bed=exp(-square(fold/.123));
			float scar=smoothstep(.419,.931,shade)*smoothstep(.513,.881,jitter(v*4.11+u));
			float fibre=patina(vec2(4.669*u,14.886*v+1.44*fold));
			vec2 sinew=vec2(u*.77,v*.632+.051*jitter(u*2.7));
			float thread=patina(sinew*vec2(4.7,43.8)+.23*fibre);
			vec3 satin=mix(vec3(.791,.738,.729),vec3(.896,.892,.868),.517+.237*fine);
			skin=mix(vec3(.529,.358,.328),satin,.527+.319*broad+.116*fibre);
			skin*=1.-.154*bed+.218*(thread-.5)+.117*(fibre-.5)+.083*(fine-.5);
			skin=mix(skin,vec3(.833,.676,.449)*(.448+.706*light),clamp(.255*bed+scar*.689,.0,1.));
			skin+=.028*exp(-square((fold-.437)/.127));
		}
		loft=skin*(.903+.137*shade)*(1.-.472*crown);
		loft*=1.-.42*eclipse;
		atmosphere+=vec3(.117,.102,.089)*(1.-eclipse*.721);
	}
	// 最低一对翼在中翼的羽幕下，先截去来自穹顶的环境光。翼梢另由透射光照亮。
	if(!ruff && mod(plumage,3.)<.5){
		float canopy=1.-smoothstep(2.127,6.813,organ.x-.167*organ.y);
		loft*=mix(vec3(.843,.849,.873),vec3(.733,.751,.798),canopy);
	}
	if(oculus.y>.0){
		vec4 pane=lancet((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz);
		float facing=.5+.5*dot(n,normalize(vec3(-.719,.348,.394)));
		loft*=1.-.084*oculus.y+pane.rgb*pane.a*(.137+.277*facing);
		loft+=pane.rgb*pane.a*(rim*.041+axis*.054+edge*.051)*(.53+light);
	}
	float satin=.069+.157*barb+.442*axis+.117*edge;
	atmosphere+=vec3(.111,.094,.078)*(1.-eclipse)+vec3(.041,.037,.038)*solemn;
	EMISSION=loft*atmosphere*(.756+.361*back+.27*feather_len);
	// 余光先在细密的羽支间透出，远端退入日轮以后才失去轮廓。
	if(decay>.0){
		float grace=decay*decay;
		float fringe=pow(rim,2.)+.374*edge+.144*(1.-barb);
		EMISSION+=vec3(1.,.764,.526)*grace*(.327+.667*fringe);
		EMISSION=mix(EMISSION,vec3(1.233,1.165,1.023),smoothstep(.812,1.,decay));
	}
	ALBEDO=loft;
	ROUGHNESS=.79-.41*satin;
	METALLIC=.068*silver;
	feather_color=vec3(.206+.783*edge,.08+.699*feather_len,.148+2.39*axis+1.947*comb);
}

void light(){
	vec3 n=normalize(direction);
	if(dot(n,VIEW)<.0)n=-n;
	float front=dot(n,LIGHT);
	float facing=dot(LIGHT,VIEW);
	float grazing=1.-clamp(dot(n,VIEW),.0,1.);
	float backlight=1.-smoothstep(-.43,.076,facing);
	// 沿羽轴积聚的狭长高光。阴影同时遮住微小羽支的反射。
	vec3 tangent=normalize(vane_tangent);
	vec3 halfdir=normalize(LIGHT+VIEW);
	float anisotropy=exp(-square(dot(tangent,halfdir)*2.663));
	float satiny=pow(max(.0,dot(halfdir,n)),14.)*(.277+1.264*anisotropy);
	vec3 lit=ALBEDO*(.632*max(.0,front)+.309*smoothstep(-.219,.61,front));
	vec3 fibre=.132*satiny*vec3(.819,.794,.731)*(1.+.53*clamp(feather_color.z,-.25,1.));
	float translucent=pow(max(.0,-front),1.261)*(.186+.212*feather_color.y+.341*feather_color.x);
	float soft=smoothstep(-.13,.776,front)*(.521+.318*feather_color.y);
	float border=pow(grazing,2.4)*(.242+.77*backlight)+.226*feather_color.x*backlight;
	vec3 rim=ALBEDO*(translucent+soft+.623*border)*vec3(1.,.932,.854);
	vec3 bounce=vec3(.173,.142,.124)*(1.-smoothstep(.321,.93,front)*.613);
	vec3 color=mix(lit+fibre+ALBEDO*bounce,rim,backlight);
	if(vein>2.5){
		float caustic=pow(max(.0,dot(n,halfdir)),63.);
		color=color*.841+vec3(1.,.907,.789)*caustic*(vein>3.5?1.296:.783);
	}
	vec3 top=max(vec3(.0),color-.719);
	color=min(vec3(.719),color)+.431*(1.-exp(-2.047*top));
	// 长窗光在羽支间透射。铜台的局部反光则服从距离衰减，远翼不随近翼一起变白。
	float transmission=LIGHT_IS_DIRECTIONAL?mix(ATTENUATION,1.,.193*feather_color.y+.102*backlight):ATTENUATION; // 羽缘透过远处的日光，台面返光保留距离衰减。
	DIFFUSE_LIGHT+=color*LIGHT_COLOR*(1./PI)*transmission;
}
