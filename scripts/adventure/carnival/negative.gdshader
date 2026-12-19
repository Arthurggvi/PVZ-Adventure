// 主观镜头。原画按各自的光轴重新取景，同步嘴片和焦点，再沿曲面投影。
// 下半场使用有斜切口的窄银幕，与世界坐标同行，永远处在战斗单位后面。
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D raw_cel : source_color, filter_linear_mipmap, repeat_disable; // 这一格重新画过表情或动作的彩稿。
uniform sampler2D vowel_atlas : source_color, filter_linear_mipmap, repeat_disable; // 与台上同拍的四行四列元音。
uniform bool pinch = false; // 只在彩排拆出小鬼时捏出指甲盖大的演员证。
uniform sampler2D portraits : source_color, filter_linear_mipmap, repeat_disable; // 与讣告同一张演员底片。
uniform sampler2D tape : filter_linear, repeat_disable; // 瞳中反射和双屏使用同一段当场录像。
uniform vec2 cell; // 这次反射选择的底片格号。
uniform vec4 evidence; // 事件坐标及推近倍率。
uniform vec3 lens_center; // 瞳心位置和凸透镜半径。
uniform vec4 lip; // 唇心与局部遮口半径，像素。
uniform vec4 articulation; // 沿唇线的单位向量，嘴片的显示宽与音素编号。
uniform vec2 origin = vec2(0.5); // 取景中心落到原稿上的归一化坐标。
uniform vec2 gate; // 画格的实际高宽比和原画的高宽比。
uniform vec3 optics; // 依次为取景倍率、倾角和径向畸变。
uniform float dizzy; // 撞上镜片后，画好的蚊香眼才朝逆风转动。
uniform vec2 looking; // 钻石瞳孔在眼眶内追踪的位置。
uniform vec4 irises; // 左右眼瞳心坐标，按各张原稿登记。
uniform float sparkle; // 棺内视角只在眼神对上的瞬间亮一次。
uniform float slats = 1.0; // 盖板抬起的相对高度。
uniform float slip; // 倾斜的盖板卡住时可留出视野缺角。
uniform float ink; // 短暂的剪影拍或底片反色，突出动作方向。
uniform float rush; // 径向放射线最长能到何处。
uniform float streak; // 切换瞬间的光学拖尾。
uniform vec2 broadcast; // 后台偷播时串台的强度和关机收束进度。
uniform float tick; // 人物演出按定格采样，暂停时完全停止。
uniform float blade; // 战斗区插镜的切口方向，零为整幅。
uniform float seam; // 切口离中线的距离，画幅半宽为一。

// [p] 在原稿上的像素位置。[o] 是该眼眶中心。只移高光与瞳孔，睫毛和外框不动。
vec2 iris_offset(vec2 p, vec2 o) {
	vec2 d = p-o; // 取样位置相对虹膜。
	float weight = 1.0-smoothstep(17.0,44.0,length(d)); // 靠近眼线处收住。
	return weight*looking;
}

// 巨幅特写在屏幕上可能有四百像素宽的唇线。直接用归一形状上色，保住发音时的犬齿和舌头高光。
// [xy] 以两个唇角的中点为原点，[s] 为发音编号，[tone] 是不同灯光下的肤色片号。
vec3 grin(vec3 face, vec2 xy, int s, int tone, vec3 surface) {
	bool warm = tone==3; // 暖色逆光，比正常镜头多一整幅张大的下颌。
	float x = xy.x; // 沿唇线，从左到右为 -1 到 1。
	float y = xy.y; // 嘴中线以下为正。
	float u = abs(x); // 两侧的横向距离。
	vec3 cheek = tone==2 ? vec3(0.993,0.778,0.802) : vec3(0.994,0.800,0.812); // 由原画嘴外侧测得的腮色。
	float wipe = max((u-1.067)*4.0,max(-y-0.078,y-0.578+0.32*u*u)); // 只补回原来笑弧经过的部分。
	if (tone==4) {
		cheek = surface;
		wipe = max((u-1.05)*3.51,max(-y-0.069,y-0.395));
	}
	if (tone==6) {
		cheek = surface;
		wipe = max((u-1.041)*3.91,max(-y-0.084,y-0.365));
	}
	if (tone==7) {
		cheek = surface;
		wipe = max((u-1.064)*3.42,max(-y-0.24,y-0.676));
	}
	if (tone==5) {
		cheek = surface;
		wipe = max((u-1.031)*3.81,max(-y-0.087,y-0.319));
	}
	if (warm) {
		cheek = vec3(0.923+0.012*y,0.529+0.017*y,0.57+0.008*y);
		wipe = max(u-1.032+0.38*max(y-0.14,0.0),max(-y-0.212,y-1.428+0.87*x*x));
	}
	vec3 skin = mix(face,cheek,1.0-smoothstep(0.0,0.051,wipe)); // 轮廓外留有一点出血。
	float q = s==1 ? 1.0 : (s==2 ? 0.31 : (s==3 ? 0.91 : (s==4 ? 0.64 : (s==5 ? 0.34 : 0.16)))); // 每个音节的开度。
	if (s==7) { q = 0.0; }
	bool round_lips = s==3 || s==5; // 圆唇时嘴角收拢。
	float width = round_lips ? (s==5 ? 0.223 : 0.371) : (s==6 ? 0.76 : 0.978); // 闭合时也保留斜笑。
	float corner = (warm ? -0.042 : 0.057)+(round_lips ? 0.29 : 0.0); // 抬起的唇角。
	float extend = warm ? 1.33 : 0.896; // 低头笑时下颌开得更大。
	float w = u/width; // 归一后的嘴部横向坐标。
	float e = max(0.0,1.0-w*w); // 抛物线边缘公因子。
	float upper = corner+e*((warm ? 0.228 : 0.394)-0.391*q+0.052*x)-0.014*cos(x*13.0)*e; // 说话时的弓形上唇。
	if (tone==4) {
		upper = -0.01+e*(0.13-0.243*q-0.061*sin(x*4.5));
		extend = 1.04;
		corner = 0.069;
	}
	if (tone==6) {
		// 压低的私语和强行挤出的笑只给正常张口的一半幅度。
		upper = 0.018+e*(0.224-0.294*q+0.026*sin(8.0*x));
		extend = 0.67;
		corner = 0.12;
	}
	if (tone==7) {
		corner = 0.289;
		upper = corner-e*(0.441+0.278*q+0.073*cos(x*10.0));
		extend = 1.448;
	}
	if (tone==5) {
		// 哽咽时两边嘴角只往下坠，唇纹也随元音略抖。
		corner = 0.219;
		upper = corner-e*(0.225+0.34*q+0.03*cos(x*11.0));
		extend = 1.22;
	}
	float lower = upper+q*extend*pow(e,1.286); // 下唇带出 V 字。
	if (round_lips) {
		upper = corner+0.064-(0.21+0.12*q)*sqrt(e);
		lower = corner+0.064+0.526*q*sqrt(e);
	}
	float within = min((1.0-w)*width,min(y-upper,lower-y)); // 口内到边线的距离。
	float aa = max(0.0032,fwidth(within)*0.68); // 高分辨率也保留一圈细墨线。
	float outline = 0.008+0.008*w*w; // 两端入笔略粗。
	float lo = (y-upper)/max(0.018,lower-upper); // 由上到下的着色位置。
	vec3 rouge = vec3(0.097,0.007,0.057); // 下沿用黑樱红。
	vec3 pit = mix(vec3(0.171,0.023,0.114),vec3(0.392,0.029,0.123),clamp(0.64*lo+0.34*x,0.0,1.0)); // 口腔。
	float tongue = upper+0.56*extend*q+0.65*x*x+0.035*cos(9.0*x); // 舌尖在中间有轻微凹陷。
	vec3 flesh = mix(vec3(0.77,0.105,0.297),vec3(0.995,0.326,0.498),smoothstep(tongue,tongue+0.35,y)); // 舌面。
	float shine = length((xy-vec2(0.184,lower-0.123*q))*vec2(0.55,1.0)); // 反光和下唇同动。
	flesh += vec3(0.32,0.47,0.37)*(1.0-smoothstep(0.022,0.036,shine))*smoothstep(0.22,0.89,q);
	pit = mix(pit,rouge,smoothstep(tongue-0.014,tongue,y));
	pit = mix(pit,flesh,smoothstep(tongue,tongue+aa,y));
	if (!round_lips) {
		float gum = upper+0.114*e+0.012*cos(6.0*x); // 上齿的受光面。
		float fang = max(0.0,1.0-abs(w-0.661+0.095*(y-upper))/0.084); // 两颗向内收的犬齿。
		float incisor = gum+fang*min(0.221,q*0.52); // 尖端停在下唇之上。
		vec3 white = (warm ? vec3(1.0,0.709,0.776) : vec3(1.0,0.952,0.963))*(1.0-0.142*w*w); // 牙釉质。
		float tooth = min(incisor-y,(0.885-w)*1.7); // 牙齿的外缘。
		if (s==2 || s==6) { tooth = max(tooth,min(y-(lower-0.083*e),0.79-w)); }
		pit = mix(pit,rouge,smoothstep(-0.014,0.0,tooth));
		pit = mix(pit,white,smoothstep(-aa,aa,tooth));
	}
	float spec = abs(y-lower-0.024); // 下唇描一抹红。
	skin = mix(skin,vec3(0.996,0.282,0.455),0.41*(1.0-smoothstep(0.004,0.031,spec))*(1.0-smoothstep(0.0,0.45,w)));
	skin += vec3(0.25,0.52,0.46)*(1.0-smoothstep(0.012,0.029,length(vec2((x-0.09)*0.52,spec))));
	return mix(skin,mix(rouge,pit,smoothstep(0.0,aa+0.002,within)),smoothstep(-outline-aa,-outline+aa,within));
}

// [uv] 在原稿上的坐标，唇线和眼睛由像素标记，不跟镜头发生滑移。
vec3 develop(vec2 uv) {
	vec2 size = vec2(textureSize(raw_cel,0)); // 不预设所有特写是等大画布。
	vec2 p = uv*size; // 摄像机平面的曝光点。
	if (dizzy>0.0) {
		vec2 center = vec2(696.0,433.0); // 撞玻璃的盘旋眼。
		vec2 around = p-center; // 眼白内部，不能扯到眼眶。
		float spin = (1.0-smoothstep(54.0,79.0,length(around)))*floor(tick/2.0)*0.546; // 一次转两格。
		uv = (center+mat2(vec2(cos(spin),sin(spin)),vec2(-sin(spin),cos(spin)))*around)/size;
	}
	if (irises.x>0.0) {
		uv -= (iris_offset(p,irises.xy)+iris_offset(p,irises.zw))/size;
	}
	if (articulation.w>0.0 && lip.w<=-8.0) {
		// 最后两个音保留特画的舌尖和齿缝。咽部抽动时只改变这一小块，不抹去下颌折线。
		vec2 axis = articulation.xy; // 发音的口角方向。
		vec2 chin = vec2(-axis.y,axis.x); // 舌尖朝向。
		vec2 d = (p-lip.xy)/lip.z; // 口中心附近的归一化像素。
		float along = dot(d,axis); // 离嘴巴中线越远越靠近手指。
		float height = dot(d,chin); // 干呕绕牙关，伸舌头绕舌根。
		float weight = 1.0-smoothstep(0.56,1.27,abs(along)); // 留住脸颊的线。
		float open_vowel = articulation.w==1.0 || articulation.w==3.0 ? 1.0 : (articulation.w==6.0 ? 0.0 : 0.31); // 变口型时手不动。
		if (lip.w<-8.5) {
			weight *= smoothstep(0.0,0.91,height)*(1.0-smoothstep(1.38,2.13,height));
			uv += (chin*(0.23-open_vowel*0.31)+axis*(0.095*sin(floor(tick*0.5))))*weight*lip.z/size;
		} else {
			// 撇嘴的上唇和虎牙留在原位。发音只牵动下唇，右边让开粉色指甲。
			weight *= smoothstep(-0.6,0.42,height)*(1.0-smoothstep(0.82,1.56,height));
			weight *= 1.0-smoothstep(0.67,0.96,along);
			uv += (chin*(0.235-open_vowel*0.30)+axis*0.071*along)*weight*lip.z/size;
		}
		return texture(raw_cel,uv).rgb;
	}
	vec3 paint = texture(raw_cel,uv).rgb; // 摄影机的原始彩稿。
	if (pinch) {
		vec2 tip = (p-vec2(468.0,514.0))/41.5; // 两只长指甲之间的玻璃蛋，露半张脸。
		float edge = length(tip); // 外层加一道金边。
		if (edge<1.12) {
			vec2 mm = tip*(0.363+0.053*edge); // 清漆球面内的小小放大镜。
			vec4 head = texture(portraits,(vec2(2.52,3.496)+mm)*0.25); // 演员编号二十五。
			vec3 souvenir = mix(vec3(0.931,0.083,0.196),head.rgb,head.a); // 红色绒面。
			souvenir += vec3(0.71,0.671,0.594)*exp2(-37.0*dot(tip+0.425,tip+0.425));
			souvenir = mix(souvenir,vec3(1.0,0.864,0.55),smoothstep(0.815,0.891,edge));
			souvenir = mix(souvenir,vec3(0.10,0.04,0.084),smoothstep(0.942,0.99,edge));
			paint = mix(souvenir,paint,smoothstep(1.063,1.115,edge));
		}
	}
	if (lens_center.z>0.0) {
		vec2 d = (p-lens_center.xy)/lens_center.z; // 虹膜内的一块球面反光。
		float r = length(d); // 靠近睫毛的部分让回原画。
		if (r<1.08) {
			vec2 size_in_reel = vec2(472.0/1312.0,1.0)/max(1.0,evidence.z); // 圆形放映孔还原舞台真实比例。
			vec2 axis = clamp(evidence.xy,0.5*size_in_reel,1.0-0.5*size_in_reel); // 边线也保留画面内部的取样。
			vec2 picture = axis+d*(0.39+0.16*r*r)*size_in_reel; // 虹膜最边缘有收缩。
			vec3 seen = texture(tape,(cell+clamp(picture,vec2(0.004),vec2(0.996)))/vec2(3.0,6.0)).rgb; // 只取自己一格。
			float line = 0.971+0.118*sin(2.0*3.14159265*picture.y*212.0); // 倒影仍然是显像管扫出的旧影片。
			seen = seen*vec3(1.141,1.02,1.067)*line+vec3(0.061,0.0,0.045); // 保留本体的血红虹膜。
			float glint = smoothstep(0.65,0.94,paint.g); // 白色星点在片子前。
			float mirror = (1.0-glint)*(1.0-smoothstep(0.74,1.03,r)); // 眼白完全留给画稿。
			paint = mix(paint,seen+paint*0.12,mirror);
			paint += vec3(1.0,0.16,0.31)*max(0.0,1.0-abs(r-0.905)*31.0)*0.93;
		}
	}
	if (irises.x>0.0 && sparkle>0.0) {
		vec2 bright = abs(p-irises.xy-looking); // 左眼的金粉。
		if (p.x>(irises.x+irises.z)*0.5) { bright = abs(p-irises.zw-looking); }
		float star = exp2(-length(bright*vec2(0.017,0.36)))+exp2(-length(bright*vec2(0.26,0.046))); // 两条互相垂直的细闪光。
		paint += sparkle*vec3(1.0,0.24,0.46)*(star+0.43*exp(-dot(bright,bright)*0.00036));
	}
	if (articulation.w>0.0) {
		vec2 along = articulation.xy; // 唇角的朝向。
		vec2 up = vec2(-along.y,along.x); // 垂直于唇线的方向。
		vec2 local = vec2(dot(p-lip.xy,along),dot(p-lip.xy,up)); // 唇心局部坐标。
		if (lip.w<0.0) {
			vec2 pxy = local/lip.z; // 巨幅镜头每格都用自己的矢量嘴。
			if (abs(pxy.x)<1.21 && abs(pxy.y)<1.64) {
				vec3 sheet = paint; // 帽底逆光会让脸从玫瑰红到灰紫，按同一张原画逐点采样。
				if (lip.w<= -4.0) {
					vec2 line = lip.xy+along*local.x; // 唇线两侧不含墨线的有效区域。
					vec3 upper = texture(raw_cel,(line-up*17.0)/size).rgb; // 上沿在鼻尖以下。
					vec3 lower = texture(raw_cel,(line+up*51.0)/size).rgb; // 避开偏长的犬齿。
					sheet = mix(upper,lower,clamp((17.0+local.y)/68.0,0.0,1.0));
					if (lip.w==-7.0) {
						vec3 a = texture(raw_cel,(line-up*40.0)/size).rgb; // 气急败坏时两颗牙比平常高。
						vec3 b = texture(raw_cel,(line+up*98.0)/size).rgb; // 下颔的折纹收在牙下。
						sheet = mix(a,b,clamp((40.0+local.y)/138.0,0.0,1.0));
					}
				}
				return grin(paint,pxy,int(articulation.w),int(-lip.w),sheet);
			}
			return paint;
		}
		vec2 center = local/articulation.z; // 对应到一格嘴片内。
		if (max(abs(center.x),abs(center.y))<0.486) {
			float delta = lip.w*1.11; // 局部肤色从口唇上沿和下沿取样。
			vec2 base = (lip.xy+along*local.x)/size; // 同一纵剖面。
			vec3 above = texture(raw_cel,base-up*delta/size).rgb; // 人中旁的肤色。
			vec3 below = texture(raw_cel,base+up*delta/size).rgb; // 下颏的受光色。
			vec3 skin = mix(above,below,clamp(local.y/(delta*2.0)+0.5,0.0,1.0)); // 避免在下巴处刻出一块白斑。
			float paper = 1.0-smoothstep(0.86,1.11,length(local/lip.zw)); // 保留画外的腮红和光影。
			vec2 vowel = vec2(mod(articulation.w,4.0),floor(articulation.w*0.25)); // 口型编号。
			vec4 mark = texture(vowel_atlas,(vowel+center+0.5)*0.25); // 本帧嘴片。
			mark.rgb *= vec3(0.86,0.67,0.82)+vec3(0.14,0.33,0.18)*smoothstep(0.35,0.88,skin.r);
			paint = mix(mix(paint,skin,paper),mark.rgb,mark.a);
		}
	}
	return paint;
}

// 主观视角。闩没抽走时从木板缝看人，粗锯口是不规则的双层厚板。
vec3 pine(vec3 film, vec2 p) {
	float x = p.x; // 以画幅宽度归一的横移量。
	float aperture = slats*0.38; // 打开的半缝。
	float tilt = slip*x; // 夹角的左右差。
	float hi = -aperture+tilt*0.38+0.031*x*x-0.008; // 上侧盖板，先向上挑。
	float lo = aperture*0.94+tilt+0.087*x*x-0.008; // 下唇受光的厚度。
	float grain = 0.82*sin(x*28.0)+0.24*sin(x*384.0)+0.35*cos(x*91.0); // 粗糙的木纹。
	float gap = min(p.y-hi,lo-p.y)+0.00081*grain; // 视线到边沿的有向距离。
	float lit = smoothstep(-0.0011,0.0024,gap); // 盖板本身不透明。
	float face = smoothstep(-0.021,-0.014,gap)*(1.0-lit); // 板头内侧。
	float vein = 0.79+0.17*sin(1730.0*gap+5.0*grain+cos(x*37.0)); // 随板一起走的木纹高光。
	vec3 wood = vec3(0.015,0.007,0.024)+vec3(0.26,0.087,0.045)*face*vein; // 棺内无补光。
	vec3 glint = vec3(1.0,0.48,0.13)*exp2(-abs(gap)*729.0)*(0.37+0.3*grain); // 金箔翘边。
	return mix(wood,film*(0.69+0.31*smoothstep(0.0,0.05,gap)),lit)+glint;
}

void fragment() {
	vec2 p = (UV-0.5)*vec2(1.0,gate.x); // 相机等距像面。
	float crop = 0.0; // 斜切板以外是正在打的牌桌和左右包厢。
	if (blade!=0.0) {
		float skew = p.x+0.48*p.y*blade; // 漫画分格的斜率。
		crop = min((seam-abs(skew))*1.2,0.093-abs(p.y+0.038*p.x*blade));
		if (crop< -0.007) { discard; }
	}
	float s = sin(optics.y); // 拍摄角方向。
	float c = cos(optics.y); // 拍摄角的互补方向。
	float r2 = dot(p,p); // 屏幕中心到角点的光程差。
	vec2 lens = mat2(vec2(c,s),vec2(-s,c))*p; // 分镜倾斜时保持正方形像素。
	float ray = 1.0+optics.z*r2; // 中心附近取样密集，压紧四周。
	vec2 uv = origin+lens*ray/(optics.x*vec2(1.0,gate.y)); // 镜头所见原画范围。
	if (broadcast.x>0.0) {
		float segment = floor(p.y*47.0); // 调谐时每组线独立扭动。
		float drift = 1.0-smoothstep(0.005,0.044,abs(fract(p.y+0.5-tick*0.097)-0.5)); // 竖滚撕裂。
		uv.x += broadcast.x*(0.0018*sin(segment*157.0+tick*41.0)+0.037*drift*cos(segment*17.4));
	}
	vec2 mirrored = vec2(1.0)-abs(abs(uv)-1.0); // 旋转时只补外缘，不把脸拉成长条。
	float bound = min(min(uv.x,1.0-uv.x),min(uv.y,1.0-uv.y)); // 出血。
	vec3 rgb = develop(mirrored); // 对焦时保留所有黑线。
	if (streak>0.0) {
		vec2 d = (uv-origin)*streak*r2; // 帧中央无影，近镜头边缘拖出分色。
		vec3 a = texture(raw_cel,mirrored-0.71*d).rgb; // 快门前半格。
		vec3 b = texture(raw_cel,mirrored-0.27*d).rgb; // 快门后半格。
		vec3 echo = rgb*vec3(0.67,0.79,0.91)+a*vec3(0.22,0.09,0.035)+b*vec3(0.11,0.12,0.055); // 余影留在光轴以外。
		float clear = smoothstep(0.078,0.205,r2); // 脸部与说话的嘴不能重影。
		if (articulation.w>0.0) {
			clear *= smoothstep(0.175,0.26,length(uv-lip.xy/vec2(textureSize(raw_cel,0))));
		}
		rgb = mix(rgb,echo,clear);
	}
	if (ink>0.0) {
		float v = dot(rgb,vec3(0.38,0.46,0.16)); // 去掉半色调，留下一拍朱红套印。
		vec3 print_ink = mix(vec3(0.075,0.002,0.084),vec3(0.99,0.0,0.2),smoothstep(0.2,0.24,v)); // 阴影与刻线。
		print_ink = mix(print_ink,vec3(1.0,0.949,0.69),smoothstep(0.51,0.57,v));
		rgb = mix(rgb,print_ink,ink);
	}
	if (rush>0.0) {
		float a = atan(p.y,p.x+0.00001); // 汇聚点始终在画面中央。
		float sector = a*47.0; // 角向扇区。
		float h = fract(sin(floor(sector)*19.537+floor(tick*0.5))*684.89); // 每两帧重画射线。
		float ray_width = abs(fract(sector)-0.5); // 锥形掠痕。
		float pen = smoothstep(0.028+0.20*h,0.253+0.22*h,r2*1.69); // 靠内淡出。
		float stroke = (1.0-smoothstep(0.005,0.086+pen*0.22,ray_width))*pen*rush; // 构成各个笔锋。
		rgb = mix(rgb,h<0.55 ? vec3(1.0,0.851,0.6) : vec3(0.048,0.001,0.064),stroke*0.88);
	}
	rgb *= (1.0-0.33*smoothstep(0.111,0.39,r2))*(0.32+0.68*smoothstep(-0.042,0.019,bound));
	if (slats<1.0) {
		rgb = pine(rgb,p);
	}
	if (blade!=0.0) {
		vec3 border = mix(vec3(0.073,0.008,0.091),vec3(1.0,0.06,0.23),smoothstep(-0.0034,-0.0021,crop)); // 剪开的双层印纸。
		rgb = mix(border,rgb,smoothstep(-0.0009,0.0004,crop));
	}
	if (broadcast.x>0.0) {
		float d = abs(p.y); // 电子束向水平中线收缩。
		float screen = 1.0-smoothstep(0.0,0.007,d-0.31*(1.0-broadcast.y)); // 演播室的关机动画。
		float noise = fract(52.982*fract(dot(floor(FRAGCOORD.xy),vec2(0.06711,0.00583))+tick*0.155)); // 电视雪花取样。
		float lines = cos(UV.y*1800.0+tick); // 间隔数行压暗一点。
		vec3 cast = texture(raw_cel,mirrored+vec2(0.0047,0.001)*broadcast.x).rgb; // 低带宽色差。
		float intensity = broadcast.x*0.106; // 唇齿仍应清晰。
		rgb += intensity*(noise-0.43+0.45*lines);
		rgb.r += (cast.r-rgb.r)*broadcast.x*0.42;
		rgb = mix(vec3(0.012,0.007,0.021),rgb,screen);
		rgb += vec3(0.695,0.97,1.0)*broadcast.y*exp2(-d*293.0);
	}
	COLOR = vec4(rgb,1.0);
}
