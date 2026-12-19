// 枝条整体挠曲，叶尖与叶柄再按各自相位响应阵风。顶点色保存叶龄与部位。
shader_type spatial;
render_mode world_vertex_coords,unshaded,cull_disabled,shadows_disabled,fog_disabled;
uniform vec4 weather; // 与水面共享阴晴和夜色。
uniform float shelter; // 靠近当前机位时悬枝上的自遮挡。
uniform float gust; // 短时阵风的幅度，贯穿落叶过程。
uniform float seconds; // 场景时钟。
uniform float luminance; // 冠层的漫射补光。
varying float transmit; // 每片叶子透过的光。
varying float part; // 枝梗和叶片。
varying float age; // 叶色差与颤动相位。

void vertex() {
	part=UV2.x;
	age=COLOR.a;
	vec3 base=MODEL_MATRIX[3].xyz; // 根部保持固定。
	vec3 offset=VERTEX-base; // 随枝长递增的挠度。
	float wave=sin(seconds*1.37+base.x*1.45+base.z*.5+INSTANCE_CUSTOM.x)+.47*sin(seconds*2.31+offset.x); // 大范围风压。
	float local=sin(seconds*2.68+age*17.)+.43*sin(seconds*4.56+age*25.); // 局部叶颤。
	float bend=wave*min(length(offset)*.028,.078)*INSTANCE_CUSTOM.w; // 约束主梗挠度。
	VERTEX+=vec3(.36,.86,.45)*bend;
	VERTEX+=vec3(1.,-.436,.231)*gust*min(length(offset)*.046,.132)*INSTANCE_CUSTOM.w;
	if(part>.5) {
		VERTEX+=vec3(.009,.029,.017)*local*UV2.y*INSTANCE_CUSTOM.z*(1.+1.5*gust);
	}
	float patch=.38*sin(2.7*VERTEX.x+1.45*VERTEX.z+seconds*.35)+.3*cos(VERTEX.z*4.-VERTEX.y*3.)+age*.47; // 间接遮挡。
	transmit=clamp(.422+patch+INSTANCE_CUSTOM.y,.0,1.33);
}
void fragment() {
	vec3 rgb = COLOR.rgb; // 树皮或叶绿素底色。
	vec3 n = normalize(NORMAL); // 视空间双面法线。
	vec3 key = normalize(vec3(-.59,.66,-.38)); // 自左侧林隙透进的斜阳。
	float face = abs(dot(n,VIEW)); // 接近轮廓时只能看到叶缘。
	float side = abs(dot(n,key)); // 两侧的漫射。
	vec3 direct = rgb*(.31+side*.54+transmit*.47); // 枝干的直接光。
	vec3 shade = rgb*vec3(.41,.602,.597)+vec3(.008,.036,.04); // 树荫下的漫射部分。
	vec3 night = vec3(.009,.032,.065)+rgb*vec3(.112,.197,.242); // 日落后的冷光。
	float thru = smoothstep(.17,1.27,transmit); // 枝条自身的遮光。
	if (part>.5) {
		float u = UV.x; // 从叶柄到叶尖。
		float v = abs(UV.y); // 中线到边缘。
		float patch = .049*sin(14.3*u-6.41*UV.y+age*19.7)+.081*cos(4.15*u+3.28*UV.y+age*21.1); // 不均一的色素。
		float costa = 1.-smoothstep(.0,.017+.036*(1.-u),v); // 中脉越接近叶缘越细。
		float axis = u*(7.32+age*3.3)-(1.05-.36*u)*v-.31*v*v-.16*UV.y-.12*age; // 侧脉向尖端弯曲，左右错开。
		float vein = 1.-smoothstep(.0,.023+.052*(1.-v),abs(fract(axis)-.5)); // 羽脉宽度递减。
		float thin = smoothstep(.741,.984,v)+.376*smoothstep(.85,.995,u); // 斜照下的薄叶边。
		float thickness = clamp(.31+.39*(1.-u)+.18*costa+.12*vein+patch-.154*thin,.13,.93); // 通过主脉和叶肉变厚处的路径。
		float absorbed = exp2(-thickness*(.546+.32/(face+.323))); // 斜视时穿过更多叶肉。
		float wrap = pow(clamp(dot(VIEW,-key-.24*n),.0,1.),3.4); // 背光沿局部法线方向透射。
		float vein_accent = costa*.57+vein*(.263-.209*v); // 细脉在逆光下略明。
		float sheen = pow(abs(dot(n,normalize(vec3(-.21,.57,.79)))),24.); // 湿润的蜡质角质层。
		float silver = .35*pow(1.-face,2.)+.251*sheen+.092*vein_accent; // 漫天云光在卷叶上的倒影。
		float lit = clamp(transmit+.18*side+patch-.049,.0,1.4); // 叶龄和枝影形成的局部投射。
		vec3 warm = mix(rgb*vec3(.24,.59,.67),rgb*vec3(1.435,1.235,.75),smoothstep(.03,1.11,lit)); // 同一枝上的深浅两面。
		direct = warm*(.657+side*.229+.37*absorbed)+vec3(.318,.242,.128)*pow(lit*.723,3.);
		direct += vec3(1.,1.,.78)*sheen*lit;
		direct += vec3(.947,.919,.552)*(.118*thin+.174*vein_accent+.18*wrap*absorbed)*(.29+lit);
		shade = rgb*vec3(.405,.674,.716)*(.349+.486*side+.259*thru+.306*absorbed+patch)+vec3(.009,.039,.041);
		shade += vec3(.251,.37,.326)*silver+vec3(.606,.626,.329)*(.112*vein_accent+.05*thin+.27*wrap);
		shade += rgb*vec3(.252,.206,.076)*smoothstep(.26,.95,thru)*absorbed;
		night = vec3(.011,.021,.058)+rgb*vec3(.107,.203,.203)*(.28+.447*face+.335*side)+direct*vec3(.089,.181,.317);
		float open = (1.-weather.x*.79)*(.55+.45*thru); // 月光穿过树隙的份额。
		float pearly = (pow(1.-face,2.)*.18+pow(sheen,.45)*.37+.046*thin+.079*vein_accent)*open; // 湿叶边缘的银色薄光。
		night = night*vec3(.737,.724,.972)+vec3(.044,.127,.239)*absorbed*(.29+side*.85+patch)*open;
		night += vec3(.493,.702,.811)*pearly+vec3(.492,.187,.094)*thru*thru*(.144+age)*(.2+absorbed)*open;
	}
	direct *= .86+.148*luminance;
	direct = mix(direct,shade,clamp(.93*weather.x+shelter*(.819-.267*thru),0.,1.));
	ALBEDO = mix(direct,night,weather.y);
}
