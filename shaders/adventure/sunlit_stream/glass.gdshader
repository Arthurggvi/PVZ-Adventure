// 水面本身写入深度之外的最后一层颜色，先前的不透明河床、石块和鱼进入同一次屏幕折射。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://shaders/adventure/sunlit_stream/current.gdshaderinc"

uniform sampler2D riverbed : hint_depth_texture, filter_nearest, repeat_disable; // 透过当前水面的真实水下深度。
uniform sampler2D bottom : hint_screen_texture, filter_linear, repeat_disable; // 本帧同机位的水下实景。
uniform sampler2D grove : source_color, filter_linear, repeat_disable; // 镜像机位渲染的林冠。
uniform sampler2D near_image : source_color, filter_linear, repeat_disable; // 近景立体物件的镜像，按波高对齐镜面。
uniform float near_energy; // 离开近摄后接水层接管短倒影。
uniform sampler2D occlusion : filter_linear, repeat_disable; // 漂浮层向下投射的接触和半影。
uniform sampler2D actors : filter_linear, repeat_disable; // 当前演员在吃水线上的镜像。
uniform float cast_strength; // 无演员或特写时不采样。
uniform vec4 frost; // XY 是冰菇的落点，Z 是外沿，W 是剩余冰量。
uniform sampler2D marks : filter_linear, repeat_disable; // 本帧局部受光与暗涡。
uniform bool has_marks; // 无阳光和坑洞时跳过。
uniform vec4 ignition; // 点状闪光的水平位置、强度和有效半径。
uniform float gust; // 吹落树叶时水面也会轻微起皱。
uniform vec2 fireline; // 火焰过境的横向热带中心及剩余强度。
uniform float compression; // 低机位近景需要稍强的菲涅耳。
varying vec3 point; // 曲面上的世界点。
varying vec2 slope; // 网格一阶坡度。
varying float shade; // 斜跨水面的湿润林荫。
varying float shadow; // 大尺度太阳照度。

void vertex() {
	point = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	point = project_grid(point,VERTEX.xz/vec2(9.25,10.5),PROJECTION_MATRIX,INV_VIEW_MATRIX,CAMERA_POSITION_WORLD,1.16);
	vec2 move; // 波峰水平推进。
	vec3 wave = river(point.xz,move); // 低频高程与偏导。
	vec3 touch = ripples(point.xz); // 临时碰水波列。
	point.xz += move;
	point.y += wave.z+touch.z*.035;
	VERTEX = point-MODEL_MATRIX[3].xyz;
	slope = wave.xy;
	shadow = clearing(point);
	shade = overhang(point.xz);
}

// 从最近的晶核出发。每六十度折回主枝，沿主轴展开不等长的二级冰枝。
float dendrite(vec2 field, float amount, float footprint) {
	vec2 cell = floor(field); // 每个区域保留自己的生长方向。
	vec3 seed = fract(cell.xyx*vec3(.1031,.11369,.13787)); // 晶核偏移与旋转的固定相位。
	seed += dot(seed,seed.yzx+19.19);
	vec3 grain = fract((seed.xxy+seed.yzz)*seed.zyx); // 平面内独立的枝距与朝向。
	vec2 xy = fract(field)-.5+.37*(grain.xy-.5); // 晶核周围坐标。
	float angle = (grain.z-.5)*1.04719755; // 六个方向具有相同的对称性。
	vec2 axis = vec2(cos(angle),sin(angle)); // 主枝方向。
	vec2 a = abs(vec2(dot(xy,axis),dot(xy,vec2(-axis.y,axis.x)))); // 对折到第一象限。
	if (a.y>a.x*.57735) {
		a=abs(vec2(dot(a,vec2(.5,.8660254)),dot(a,vec2(-.8660254,.5))));
	}
	float width = max(.005,.67*footprint); // 亮边至少覆盖一个取样足迹。
	float step_x = .057+.046*grain.x; // 同一晶核共享枝距。
	float branch = abs(fract((a.x-a.y*.57735)/step_x+.5)-.5)*step_x; // 斜向分枝。
	float trunk = 1.-smoothstep(.003,.009+width,a.y); // 主轴中脉。
	float side = (1.-smoothstep(.0,.005+width,branch))*(1.-smoothstep(.032,.126,a.y)); // 逐渐缩细的侧枝。
	float end = .061+.273*amount*(.37+.55*grain.y); // 凝霜前缘会逐步长开。
	return max(trunk,side*.73)*(1.-smoothstep(end*.67,end,length(a)))*smoothstep(.0,.33,amount)*smoothstep(.21,.86,grain.x);
}

// 镜面环境以连续倒影相机为基准。屏幕外仅做延展，禁止循环采到另一侧的树。
void fragment() {
	vec2 p = point.xz; // 水面坐标。
	vec3 eye = normalize(CAMERA_POSITION_WORLD-point); // 波面到眼睛的方向。
	vec3 local = ripples(p); // 稀疏水波。
	vec3 texture_wave = wind_field(p+vec2(slope.y,-slope.x)*.063); // 细波被长浪牵引。
	vec2 d = texture_wave.xy; // 毛细波坡度。
	float wind = .663 + .239*sin(p.x*1.73-p.y*.74-seconds*.38)+.27*cos(p.y*2.41+p.x*.74+seconds*.25); // 溪心和背风面保留整片光滑水皮。
	if (gust!=.0) { // 无阵风时不计算每个水面像素的附加相位。
		wind *= 1.+gust*(.326+.143*cos(p.x*1.42-seconds*2.47));
	}
	wind *= 1.-.271*weather.x; // 浓云下稍平息细波，保留雨滴展开时的平静间隙。
	vec2 n = slope*.92 + d*vec2(.16,.211)*wind + local.xy*1.19; // 多尺度坡度。
	float ice = .0; // 冰花先沿波谷凝结。
	float crystal = .0; // 冰层向外生长时的新枝。
	float width = length(fwidth(p)); // 当前取样点的水面跨度，米。
	if (frost.w>.001) {
		float shell = frost.z-length(p-frost.xy)-d.x*.77; // 后一圈比起点更晚凝结。
		float birth = smoothstep(-.12,1.41,shell)*frost.w; // 发白与凝结之间的短暂延迟。
		vec2 adrift = p-vec2(.052*seconds,.0); // 整片冰皮缓慢漂流。
		vec2 vein = textureLod(wood,fold(adrift*.174),3.42).rg; // 用林隙的多尺度噪声模拟冰内的夹杂物。
		vec2 fracture = textureLod(wood,fold(adrift*.321+d*.013),1.95).bg; // 边缘细碎散射。
		float kernel = .61*vein.x+.36*vein.y-.21*fracture.y+.33*d.y; // 纹理丰富处先出现霜核。
		ice = birth*(.31+.69*smoothstep(-.1,.37,kernel+.14*birth));
		vec2 facet = adrift+.061*vein+.018*d; // 冰枝沿冰皮弯折。
		crystal = dendrite(vec2(.92*facet.x-.396*facet.y,.396*facet.x+.92*facet.y)*.886,ice,width*.886);
		crystal += .43*dendrite(facet.yx*1.86,ice,width*1.86);
		crystal = crystal*(.36+kernel)+smoothstep(.0,.98,fracture.x)*ice*max(.0,kernel)*.62;
		ice *= .723+.384*fracture.x;
		ice += .24*frost.w*exp(-3.2*abs(shell));
	}
	vec3 mark = vec3(.0); // 落水阳光、涡心和旋转泡沫。
	if (has_marks) {
		mark = textureLod(marks,(p+vec2(7.5,6.5)+n*.147)/vec2(15.,12.),.0).rgb;
		n += vec2(mark.b,-mark.g)*.23;
	}
	n *= 1.-ice*.54;
	n *= 1.-.126*shade+.069*weather.x; // 林内避风，云边轻风掠起细小褶皱。
	vec3 normal = normalize(vec3(-n.x,1.,-n.y)); // 合成法线。
	vec3 mirror_ray = reflect(-eye,normal); // 扰动像面方向。
	vec3 rest_ray = vec3(-eye.x,eye.y,-eye.z); // 静态面反射方向。
	float cos_view = clamp(dot(eye,normal),.0,1.); // 视线和浪面法线的夹角余弦。
	float edge = 1.-cos_view; // 掠射时环境反射增强。
	float fresnel = .0204+.9796*edge*edge*edge*edge*edge; // 空气与水的菲涅耳。
	vec2 sky_uv = vec2(SCREEN_UV.x,1.-SCREEN_UV.y); // 镜面相机的上下颠倒。
	vec2 bend = vec2(mirror_ray.x-rest_ray.x,rest_ray.y-mirror_ray.y)*vec2(.43,.60); // 有限视场的投影偏移。
	sky_uv = (sky_uv-.5)*.76+.5+bend;
	float shutter = texture_wave.z*wind; // 短曝光里波峰转动量的近似。
	float radius = .011 + shutter*.026; // 曝光期间天光扫过的范围。
	vec2 f = dFdx(sky_uv)*.368 + vec2(.107,.038)*radius; // 当前反射像素覆盖的冠层宽度。
	vec2 g = dFdy(sky_uv)*.368 + vec2(-.038,.107)*radius; // 当前反射像素覆盖的冠层高度。
	vec3 sky = texture(grove,fold(sky_uv+f+g*.33)).rgb; // 对足迹做旋转四点覆盖。
	sky += texture(grove,fold(sky_uv+g-f*.33)).rgb;
	sky += texture(grove,fold(sky_uv-f-g*.33)).rgb;
	sky += texture(grove,fold(sky_uv-g+f*.33)).rgb;
	sky *= .25; // 反射射线的入射辐亮度。
	vec3 refraction = refract(-eye,normal,.7502); // 折射射线。
	vec3 reference = refract(-eye,vec3(0.,1.,0.),.7502); // 静水在同一屏幕点的折射。
	vec2 through = (refraction.xz-reference.xz)*vec2(.108,.136); // 有效溪深对应的屏幕偏移。
	vec2 under_uv = clamp(SCREEN_UV+through,vec2(.002),vec2(.998)); // 受水面乱流偏转的入水点。
	float z = texture(riverbed,under_uv).r; // 深度方向由当前投影矩阵确定。
	vec4 hit = INV_PROJECTION_MATRIX*vec4(under_uv*2.-1.,mix(CLIP_SPACE_FAR,1.,z),1.); // 兼容渲染器的视空间。
	float depth = (VERTEX.z-hit.z/max(.0001,hit.w))*eye.y; // 估计水下物体距水面的垂深。
	float clear = smoothstep(-.024,.045,depth)*(1.-smoothstep(.18,.63,depth)); // 鱼背游近水面时，介质散射和失色减少。
	under_uv = mix(SCREEN_UV,under_uv,smoothstep(-.051,.012,depth));
	vec3 floor_color = texture(bottom,under_uv).rgb; // 鱼与水草一起折射。
	float light = min(1.36,shadow); // 入射光。
	float sun = smoothstep(.17,1.15,light); // 直射光占比。
	vec3 deep = mix(vec3(.01,.087,.116),vec3(.018,.316,.379),sun); // 溶解散射给深处青色。
	deep = mix(deep,vec3(.017,.057,.096)+vec3(.017,.081,.129)*light,weather.y);
	vec3 trans = floor_color*vec3(.54,.67,.78)+deep*.61; // 水下消光。
	float zenith = smoothstep(.064,.62,sky.b-sky.r); // 天窗处偏振的蓝光经水体散射后转向湖蓝。
	float cloud = smoothstep(.16,.94,light*.91-.62*n.y); // 亮云与叶隙的透光程度。
	vec3 air = sky*vec3(1.016,.984,1.023); // 绿色保留透射，避免蓝色天空变成硬块。
	air.g += zenith*(.102+.104*cloud);
	air.b *= 1.-zenith*(.182-.13*cloud);
	air.r += zenith*(.006+.071*cloud);
	air = mix(air,sky*vec3(.943,.953,1.016),weather.y);
	air = mix(air,air*vec3(.48,.76,.77)+vec3(.005,.032,.031),shade*(1.-.54*weather.y));
	float open = smoothstep(.51,1.,max(sky.r,sky.b)); // 晴空与透亮嫩叶拥有更高动态范围。
	float reflectivity = clamp(.143+fresnel*1.48+open*.239+compression*.193-n.y*.86,.105,.855); // 颜色压缩前的反射占比。
	trans = mix(trans,floor_color*vec3(.93,.956,.94)+deep*.169,clear);
	reflectivity += (.04*weather.x+.103*weather.y)*(.51+.49*open);
	reflectivity *= 1.-clear*.506;
	vec3 color = mix(trans,air,reflectivity); // 透射和林冠反射的总亮度。
	color *= vec3(.986,.966,1.) * (.844+.177*sun);
	color += vec3(.027,.043,.055)*(.38+.62*sun)*(1.-.45*weather.y);
	color *= vec3(1.)-shade*vec3(.24,.077,.031);
	// 小于一个像素的镜面斑按法线足迹展宽，保持总亮度，限制运动时的闪烁。
	vec3 half_dir = normalize(eye+normalize(vec3(-.134,.61,-.83))); // 林隙主光半角。
	vec2 miss = normal.xz-half_dir.xz; // 半角偏差。
	vec2 dx = dFdx(miss); // 水平方向上到高光半角的变化。
	vec2 dy = dFdy(miss); // 垂直方向上到高光半角的变化。
	// 把像素足迹变换至坡度域，两个主方向分开积分。即使水面横向铺开，另一轴仍能保留一丝亮边。
	float kernel = min(.279,.0031/(dot(dx,dx)+dot(dy,dy)+.00001)); // 裂纹与水涡等不连续处限制最大模糊宽度。
	float alpha2 = .000108 + min(.00031,.000094*shutter*shutter); // 毛细波越快，短暂的碎闪越柔和。
	vec2 diag = (dx*dx + dy*dy)*kernel + vec2(alpha2); // 二维协方差的对角项。
	float cross_term = (dx.x*dx.y+dy.x*dy.y)*kernel; // 决定光斑的长轴方向。
	float area2 = max(1.e-9,diag.x*diag.y-cross_term*cross_term); // 面积平方避免矩阵求逆。
	float distance2 = dot(miss*miss,diag.yx)-2.*miss.x*miss.y*cross_term; // 以主轴为基的距离，尚未除以行列式。
	float k = area2/(area2+max(.0,distance2)); // 方向相关的镜面峰。
	float glint = (k*k*.000542*inversesqrt(area2)+.00018/(dot(miss,miss)+.0036))*(.13+1.3*sun); // 按面积归一能量后叠加大气散射。
	float disk = (1.-.927*weather.x)*(1.-.751*shade); // 浓云时太阳只剩一圈柔银色的晕。
	float moon = .21+1.64*smoothstep(.07,.48,light); // 夜色中的高光更窄，通透的亮点依然可见。
	glint *= disk*mix(1.,moon,weather.y)*(1.+weather.z*.268);
	color += mix(vec3(1.17,1.09,.88),vec3(.81,.963,1.32),weather.y)*glint;
	float skirt = .00136/(dot(miss,miss)+.007); // 漫射云幕中的斜照。
	color += vec3(.75,.89,1.)*skirt*weather.x*(1.-.34*shade);
	color += vec3(.229,.162,.063)*smoothstep(.69,1.,sky.r)*(.44+sun);
	vec3 disturbed = mix(vec3(.23,.35,.33),vec3(.213,.64,.866),weather.y); // 水唇随天空出现一线银边。
	color += disturbed*local.z;
	float silver = smoothstep(.031,.154,local.z)*weather.x; // 云下的环波在迎向天空的一小侧挂上银线。
	color += silver*vec3(.147,.193,.224)*smoothstep(-.047,.084,local.y-local.x*.46);
	float crest = smoothstep(.021,.212,length(local.xy)); // 夜色下只有真实扰动会掀起冷光。
	color += vec3(.044,.163,.193)*crest*(.58+.42*d.y)*weather.y;
	float lip = smoothstep(.034,.232,local.z)*smoothstep(-.126,.097,-local.y+.56*local.x); // 背光水唇的内侧偏暗，向光半边有一丝冷白折射。
	color *= 1.-crest*.127;
	color += lip*mix(vec3(.416,.539,.49),vec3(.41,.69,.927),weather.y)*(.331+.592*light);
	if (near_energy>.001) {
		// 镜面在水线处没有视差。近物偏移取决于高出水面的有效高度，不按远林的距离扭曲。
		float pixel_scale = abs(PROJECTION_MATRIX[1][1])/max(.22,-VERTEX.z); // 每米相对于取景高度的透视倍率。
		float hot = smoothstep(.051,.257,fireline.y); // 上升火浪在镜中的延伸远超过贴水叶缘。
		vec2 wobble = n*vec2(.031,-.081)*pixel_scale*(1.+hot*5.9); // 波面法线带来的反射扰动。
		float rise = point.y*pixel_scale*length(eye.xz); // 从平均水位移到这一点真实高度。
		vec2 uv = vec2(SCREEN_UV.x,1.-SCREEN_UV.y-rise)+wobble; // 与主机等焦距的倒影坐标。
		vec2 span = vec2(.00096,.00132) + abs(wobble)*.167; // 波谷与波唇比静水更散。
		vec4 near_cast = texture(near_image,uv)*.52; // 接水线与实体共用顶点动画。
		near_cast += (texture(near_image,uv+span)+texture(near_image,uv-span))*.24;
		float amount = near_energy*clamp(.434+fresnel-.78*n.y,.16,.694)*(1.-.85*ice); // 近处倒影仍能透出河底和冰花。
		color = color*(1.-near_cast.a*amount)+min(near_cast.rgb,vec3(near_cast.a))*vec3(.814,.924,.91)*amount;
	}
	if (cast_strength>.01) {
		vec2 uv = SCREEN_UV+clamp(n*vec2(.052,.13),vec2(-.025),vec2(.025)); // 依从同一条波峰。
		vec4 ink = texture(actors,uv); // 预乘后的角色色。
		float amount = cast_strength*clamp(.41+fresnel-.62*n.y,.11,.66)*(1.-ice*.68); // 水下反光和水面高光仍保留。
		color = color*(1.-ink.a*amount)+ink.rgb*vec3(.81,.94,1.)*amount;
	}
	// 耀光附着在同一波面，冲击环、冰霜和火线都不依赖屏幕贴花。
	if (ignition.z!=.0 || fireline.y!=.0) { // 没有爆炸和火线的帧省去全屏距离和火焰相位计算。
		vec2 dist = p-ignition.xy; // 本次爆炸光源距离。
		float flash = ignition.z/(1.+dot(dist,dist)/max(.0001,ignition.w*ignition.w)); // 爆炸中心向外连续衰减。
		flash += fireline.y*(.731+.278*sin(p.x*11.+n.x*7.+seconds*5.))/(1.+pow(abs(p.y-fireline.x+.73*n.x)*3.54,2.0));
		color += vec3(1.53,.68,.19)*flash*max(.24,.85-2.8*n.y);
	}
	if (frost.w>.001) { // 与上方冰晶生成条件一致。
		color = mix(color,vec3(.581,.877,.981)+d.x*.44,min(.85,ice*.56));
		color += crystal*vec3(.343,.386,.434);
	}
	if (has_marks) { // 无印记时三个分量本来就为零。
		color = mix(color,vec3(.019,.041,.082)+sky*.062,mark.g*.97);
		color += vec3(.49,.78,.791)*mark.b;
		color += vec3(1.,.694,.156)*mark.r*max(.24,.84-2.97*n.y);
	}
	vec3 ao = texture(occlusion,(p+vec2(7.5,6.5))/vec2(15.,12.)).rgb; // 浮物贴水轮廓。
	color *= 1.-min(.74,.415*ao.r+.32*ao.g);
	color += mix(vec3(.42,.59,.49),vec3(.38,.68,.91),weather.y)*ao.b*(.53+sun*.52);
	ALBEDO = color;
}
