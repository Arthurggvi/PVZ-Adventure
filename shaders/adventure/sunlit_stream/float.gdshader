// 睡莲、落叶和纸使用同一水面坐标。叶柄随大波，叶缘随局部水波轻微弯曲。
shader_type spatial;
render_mode unshaded,cull_disabled,world_vertex_coords,shadows_disabled,fog_disabled;
#include "res://shaders/adventure/sunlit_stream/current.gdshaderinc"
uniform sampler2D grove : source_color, filter_linear, repeat_disable; // 在叶片凝珠中的小倒影。
uniform sampler2D ink : filter_linear, repeat_disable; // 只在信纸确实出现时排版一次的手迹。
uniform vec4 bead_marks[24]; // 六张近景叶面的珠心、半径及其倒数，每组按半径降序排列。
uniform float contact_gain; // 远离叶片后这些小亮点在像面上逐渐消失。
uniform vec4 frost; // 霜层传播与水面载入的半径同步。
varying float rime; // 只在结冰位置近水处挂霜。
varying vec3 point; // 世界位置。
varying float lightness; // 扩散到背面的日光。
varying float part; // 对应 Botany.Part。
varying float seed; // 叶色和卷曲的相位。
varying float petal_shadow; // 花萼和疏密花瓣在叶片上的软影。
varying float relief; // 心形封蜡的边缘与压印。
varying float saturation; // 纸张的湿润度，睡莲叶片复用为四颗露珠的分组号。

void vertex() {
	part = UV2.x;
	rime = smoothstep(.0,1.4,frost.z-length(VERTEX.xz-frost.xy))*frost.w*(1.-smoothstep(.0,.27,VERTEX.y));
	relief = UV2.y;
	petal_shadow = .0;
	if (part>.5 && part<1.5 && INSTANCE_CUSTOM.w>.5) {
		vec3 relative = VERTEX-MODEL_MATRIX[3].xyz-mat3(MODEL_MATRIX)*vec3(-.114,.062,-.078); // 花冠朝光方向错开一点。
		petal_shadow = .54*exp(-dot(relative.xz,relative.xz)*24./max(.37,dot(MODEL_MATRIX[0].xyz,MODEL_MATRIX[0].xyz)));
	}
	seed = INSTANCE_CUSTOM.x;
	saturation = INSTANCE_CUSTOM.y;
	vec2 center = MODEL_MATRIX[3].xz; // 干部支点。
	vec2 offset = VERTEX.xz-center; // 相对叶柄根部的位置。
	vec2 push; // 同波面挤压。
	vec3 wave = river(center,push); // 支点处的几何坡度与高度。
	vec3 ripple = ripples(VERTEX.xz); // 当前顶点下的冲击水波。
	float water_y = wave.z+dot(wave.xy,offset)*.49; // 以支点为切平面的初始高度。
	// 荷叶边缘的高度向真实波面过渡，根部和花梗保持共同姿态。
	if (part<1.5 || (part>5.5 && part<8.5) || (part>3.5 && part<5.5)) {
		vec3 edge=river(VERTEX.xz,push); // 叶尖与信纸边缘各自下方的波峰。
		water_y=mix(water_y,edge.z,.93);
	}
	if (part>8.5 && part<9.5) {
		float depth = max(.0,MODEL_MATRIX[3].y-VERTEX.y); // 根须离开叶缘后才随流。
		VERTEX.x += depth*(.29+.093*sin(seconds*2.2+seed*12.+depth*23.));
		VERTEX.z += depth*(.073*sin(seconds*3.4+seed*3.)+.036*cos(seconds*2.+depth*21.));
	}
	VERTEX.y += water_y+.003 + ripple.z*.054;
	if ((part>1.5 && part<2.5) || part>9.5) {
		if (INSTANCE_CUSTOM.z>.0001) {
			float i = UV2.y; // 真实花瓣序号。
			float depth = i/26.; // 外瓣先舒展。
			float angle = part>9.5 ? i*TAU/7. : i*2.39996; // 螺旋生长方向。
			mat3 base = mat3(MODEL_MATRIX); // 叶片整体姿态。
			vec3 axis = normalize(base*vec3(cos(angle),.0,-sin(angle))); // 瓣的局部长轴。
			vec3 hinge = normalize(cross(axis,normalize(base[1]))); // 花托切向轴。
			vec3 flower = MODEL_MATRIX[3].xyz+base*vec3(-.157,part>9.5?.05:.071,-.131); // 花心的实际局部位置。
			flower.y += water_y+.005+ripple.z*.054;
			vec3 v = VERTEX-flower; // 到花托的向量。
			float opening = smoothstep(.0,.61,1.-INSTANCE_CUSTOM.z-depth*.356); // 各轮的开放采用连续时差。
			float turn = (part>9.5 ? .955 : 1.196-.603*depth-.071*cos(i*1.4))*(1.-opening); // 花瓣绕基部旋转，保留自己的弧面。
			float sn = sin(turn); // 正弦项。
			float cs = cos(turn); // 余弦项。
			VERTEX = flower+v*cs+cross(hinge,v)*sn+hinge*dot(hinge,v)*(1.-cs);
			NORMAL = NORMAL*cs+cross(hinge,NORMAL)*sn+hinge*dot(hinge,NORMAL)*(1.-cs);
		}
		VERTEX.y += .004*UV.x*sin(seconds*1.37+seed*4.+7.*offset.x);
	}
	if ((part>5.5 && part<8.5) || (part>3.5 && part<4.5 && INSTANCE_CUSTOM.w>.05 && INSTANCE_CUSTOM.w<.4)) {
		float wet = 1.-smoothstep(.06,.36,UV.x-.317*saturation); // 吸水的纸角被压低，毛细水线沿着纸边移动。
		float soaked_corner = pow(1.-UV.x,6.)*UV.y*UV.y; // 只有浸湿的尖角先入水。
		VERTEX.y += .007+.003*sin(UV.x*7.+seconds*2.)*UV.y-(.009+.003*saturation)*wet-.026*soaked_corner;
	}
	point=VERTEX;
	lightness = clearing(point);
}
// 湿痕的边界随纸张纤维扩开。斜折缝压暗，湿润处透出底层的暗墨。
vec3 paper(vec2 uv,vec3 rgb) {
	vec2 shreds = texture(wood,fold(uv*vec2(1.816,1.18))).rb-.37; // 纸浆细粒和大小不同的纤维结。
	float fibre = sin(uv.y*296.+sin(uv.x*177.))*cos(uv.x*212.)+shreds.r*.74; // 纤维纹理。
	float tide = uv.x+.15*uv.y+.085*sin(uv.y*8.)+.022*fibre+.018*cos(uv.y*35.); // 进水线。
	tide += .041*shreds.g+.022*cos(uv.y*53.21+uv.x*43.2);
	float wet = tide-.441*saturation; // 缓慢变化的浸润前沿。
	float stain = 1.-smoothstep(.227,.311,wet); // 一角逐渐浸湿。
	float seam = abs(1.-uv.y-1.1*min(uv.x,1.-uv.x)); // 折角。
	float v = (part<6.5)?smoothstep(.0,.033,seam):1.; // 信封正面折角暗痕，不重复压在封舌上。
	float flap = abs(uv.y-1.18*min(uv.x,1.-uv.x)); // 封舌边缘投下阴影。
	vec3 color = rgb*(.68+.32*v+.042*fibre+.106*(part>6.5?1.:0.)); // 先按折痕、纸浆和封舌高度调制纸色。
	color *= .71+.29*smoothstep(.0,.031,flap);
	color *= .64+.36*smoothstep(.054,.161,length((uv-vec2(.527,.56))*vec2(1.,.64)));
	float border = min(min(uv.x,uv.y),min(1.-uv.x,1.-uv.y)); // 毛边吸水更快。
	color *= .8+.2*smoothstep(.0,.024,border);
	color += vec3(.088,.06,.033)*(1.-smoothstep(.001,.012,abs(border-.045)));
	float crease = .0016/(.012+abs(uv.x-.28-.017*uv.y)); // 旧折痕。
	color *= 1.-crease-.112*exp(-78.*abs(wet-.267));
	vec2 writing = uv+shreds*vec2(.002,.0048)+vec2(.0,.006*sin(uv.x*13.)); // 浸到信封上的墨。
	float text = texture(ink,writing).a*(.72+.19*shreds.x); // 笔画。
	float blur = texture(ink,writing+vec2(.0021,.0043)).a+texture(ink,writing-vec2(.0021,.0043)).a; // 洇色。
	vec3 paper_color = color*vec3(.684,.794,.887)-vec3(.209,.198,.166)*(text+.166*blur); // 墨蓝字迹。
	paper_color += vec3(.056,.086,.067)*shreds.r;
	return mix(color,paper_color,stain*.86)+stain*vec3(.064,.085,.092)*smoothstep(.34,.58,shreds.y);
}
void fragment() {
	vec3 n=normalize(NORMAL); // 随花瓣角度而异的法线。
	float wrap = abs(dot(n,normalize(vec3(-.41,.79,.46)))); // 透射包裹光。
	float gloss = pow(abs(dot(n,normalize(vec3(-.37,.46,.81)))),28.); // 叶面或火漆高亮。
	float sun = clamp(lightness,.11,1.23); // 叶隙下的局部亮度。
	vec3 rgb = COLOR.rgb; // 区分各类材质的顶点底色。
	vec3 light = vec3(.57,.68,.71)+sun*vec3(.66,.56,.38); // 天空的冷色补光与暖日光相加。
	vec3 color = rgb*light*(.72+.39*wrap); // 叶片朝向造成的漫射变化。
	float u=UV.x; // 从生长点向外或沿叶缘。
	float v=UV.y; // 两侧宽度或径向距离。
	if(part<.5 || (part>4.5 && part<5.5) || part>9.5) {
		float vein=1.-smoothstep(.01,.086,abs(v)); // 浮萍的短叶脉。
		float rim=smoothstep(.63,1.,abs(v))+.47*smoothstep(.93,1.,u); // 透亮的尖端和薄叶缘。
		color *= (.84+seed*.16)*(.57+.59*u);
		color += vec3(.64,.78,.17)*(.21*rim+.12*vein)*(.48+sun);
		color += vec3(.95,1.,.75)*gloss*sun*.47;
	} else if(part<1.5) {
		float f=fract(18.*u+.052*sin(v*17.+seed*4.)); // 径向叶脉。
		float vein=abs(f-.5); // 到最近一根主脉的径向角差。
		float midrib=1.-smoothstep(.0,.018+.058*(1.-v),vein); // 叶脉向叶缘收窄。
		float twig=abs(fract(v*11.4-vein*1.94)-.5); // 从叶脉分叉出的细脉。
		float fill = smoothstep(.021,.166,v); // 叶心聚拢，靠外叶脉更清楚。
		float lines=(1.-smoothstep(.0,.066,twig))*(1.-vein)*.47+midrib; // 向外伸展的网脉。
		float speck = texture(wood,fold(point.xz*1.32)).r; // 不同片叶绿素的细微分布。
		vec3 wax=mix(vec3(.24,.54,.16),vec3(.06,.38,.26),seed); // 每片叶的蜡质层偏色。
		color=mix(rgb,wax,v*.48)*light*(.88+.086*cos(f*TAU)+.034*cos(u*TAU*120.));
		color *= .968+.106*speck;
		color+=vec3(.476,.394,.077)*(.43*lines*fill+.52*smoothstep(.953,.998,v));
		color+=vec3(.22,.29,.25)*(gloss*sun+.45*pow(max(.0,1.-abs(dot(n,VIEW))),2.));
		if (saturation>.08) {
			int start = 4*clamp(int(saturation*8.+.5)-1,0,5); // 当前叶面独享的一组。
			for (int i=0;i<4;i++) { // 只投大珠，不需要额外的接触纹理。
				vec4 bead = bead_marks[start+i]; // 活动珠子的实际世界坐标。
				vec2 d = (point.xz-bead.xy)*bead.w; // 叶面到珠心的偏移，按珠半径计。
				float r2 = dot(d,d); // 范围外跳过局部照明。
				if (bead.z>.003 && r2<5.) {
					float fov = contact_gain*smoothstep(.003,.014,bead.z); // 小于一粒细珠时柔化投影。
					float core = 1.-smoothstep(.16,1.09,r2); // 叶皮接触处的窄暗线。
					vec2 trail = d-vec2(.57,.46); // 斜射时渐软的半影。
					float penumbra = 1.-smoothstep(.14,1.87,dot(trail,trail)); // 太阳被雨云遮住时半影减轻。
					vec2 ray = (d-vec2(.85,.74))*vec2(1.,1.35); // 从水珠背面穿出的金绿光点。
					float beam = 1.-smoothstep(.01,.27,dot(ray,ray)); // 叶面在光点处重新变亮。
					color *= 1.-fov*(.43*core+.286*penumbra*sun);
					color += vec3(.45,.58,.207)*beam*fov*sun*(1.-weather.x*.84);
				}
			}
		}
	} else if(part<2.5) {
		vec3 petal=mix(vec3(.72,.38,.12),mix(vec3(.76,.52,.59),rgb,smoothstep(.02,.99,u)),smoothstep(.0,.43,u)); // 根部背光的红晕和相邻花瓣的遮蔽。
		float veins = sin(v*29.+.63*sin(u*9.))*.018+sin(v*62.)*.013; // 放射状丝缎纹理。
		color = petal*(.405+.293*wrap+.137*sun+.224*u+veins);
		color += vec3(.133,.081,.112)*pow(abs(v),2.1);
		color += vec3(.092,.103,.109)*smoothstep(.68,.996,u);
	} else if(part<3.5) {
		color=rgb*vec3(1.13,.97,.64)*(.67+.27*wrap+.18*sun);
	} else if(part<4.5) {
		vec3 outward = faceforward(n,-VIEW,n); // 兼顾压扁的珠沿和信封卷边上的小珠。
		vec3 inside = refract(-VIEW,outward,.7502); // 空气进入小水珠的折射方向。
		vec2 lens = vec2(.5)+vec2(-1.,1.)*(inside.xy+.73*VIEW.xy)*.94; // 凸面水珠中倒过来的小树影。
		vec3 image = texture(grove,clamp(lens,vec2(.01),vec2(.99))).rgb; // 同一时刻的林冠与天光。
		float horizon = 1.-clamp(dot(outward,VIEW),.0,1.); // 外圈比中央更容易看到天空。
		float foot = 1.-smoothstep(.193,.41,v); // 珠底与叶片相接处的暗缘。
		float focus = pow(max(.0,dot(outward,normalize(vec3(.38,-.58,.73)))),16.); // 来光对面的一小片亮弧。
		vec3 through = image*vec3(.62,.71,.632)+vec3(.119,.224,.099); // 水珠底下的绿色透光。
		color = through*(1.-.63*foot)+vec3(.713,.93,1.)*horizon*horizon*.81;
		color += vec3(1.,.967,.817)*(.43*focus+1.94*gloss)*(.43+.64*sun);
	} else if(part>5.5 && part<7.5) {
		color=paper(UV,rgb)*(.69+.146*wrap)*min(light,vec3(1.216,1.139,1.139));
	} else if(part>7.5 && part<8.5) {
		float ridge = smoothstep(.37,.56,relief)*(1.-smoothstep(.56,.69,relief)); // 蜡面压出的边。
		color=rgb*(.72+.34*relief+.245*ridge)+vec3(.61,.24,.138)*gloss*.69;
		color += vec3(.21,.119,.031)*ridge;
		vec2 stamp = (UV-vec2(.5,.545))*vec2(1.53,1.); // 火漆花押的中心。
		stamp.y -= .033;
		float angle = atan(-stamp.y,abs(stamp.x)+.0001); // 向两侧展开的莲瓣。
		float laurel = length(stamp)*1.33+.013*cos(7.*angle); // 封蜡边沿的七瓣花押轮廓。
		float intaglio = (1.-smoothstep(.002,.006,abs(laurel-.064)))*smoothstep(.12,.37,angle); // 印章压花。
		color += vec3(.47,.223,.098)*intaglio*smoothstep(.68,.94,relief);
	} else {
		float sink = smoothstep(-.022,.228,-point.y); // 减少鱼与水草之间不自然的亮根。
		color = mix(color*.69,vec3(.112,.396,.319),sink);
	}
	float rim = pow(1.-abs(dot(n,VIEW)),3.6); // 月光只描亮卷起的叶梢和花瓣。
	color = skylight(color,sun);
	color += vec3(.079,.159,.231)*rim*weather.y*(.49+.51*wrap);
	if (part>1.5 && part<2.5) {
		color += vec3(.169,.088,.111)*weather.y*(.39+.61*u); // 莲瓣仍透一丝晚霞。
	}
	ALBEDO=mix(color*(1.-petal_shadow),vec3(.78,.91,1.),.29*rime);
}
