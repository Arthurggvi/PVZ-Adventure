// 受力从中央锁石传到外弦。所有顶点都绕各自窗格的同一个质心翻面，不拉伸玻璃。
shader_type spatial;
render_mode unshaded,cull_disabled,fog_disabled,shadows_disabled;
uniform vec2 rupture; // 断裂相对秒和食相。
varying vec3 mineral; // 窗格未散开时的矿物纹理坐标。
varying vec3 face; // 随窗格追踪的法线。
varying vec4 fracture; // 局部断裂时间、随机相位、正面倍率、弧面半径。
varying vec2 section; // 玻璃颜色和内收的倒角深度。

float grain(vec2 point) {
	vec3 p=fract(point.xyx*vec3(.1031,.11369,.13787)); // 一块玻璃取同一相位。
	p+=dot(p,p.yzx+19.19);
	return fract((p.x+p.y)*p.z);
}
float streaks(vec2 p){
	vec2 i=floor(p); // 玻璃内的条状气泡。
	vec2 u=smoothstep(vec2(.0),vec2(1.),fract(p)); // 避免照明突变。
	return mix(mix(grain(i),grain(i+vec2(1.,.0)),u.x),mix(grain(i+vec2(.0,1.)),grain(i+1.),u.x),u.y);
}
vec3 turn_about(vec3 p,vec3 axis,float theta) {
	float c=cos(theta); // 绕碎片的质心旋转。
	return c*p+sin(theta)*cross(axis,p)+(1.-c)*axis*dot(axis,p);
}
void vertex(){
	vec3 middle=vec3(UV2,dot(UV2,UV2)*.00183); // 整片的质心。
	float pane=length(UV2); // 只有内层薄玻璃能在第一下冲击时彻底碎开。
	float frame=step(13.109,pane); // 有支承的外玫瑰窗还连着弧框。
	float sector=INSTANCE_CUSTOM.x; // 相邻肋骨失效的时刻不同。
	if(frame>.5){
		middle=vec3(.0,16.62,.438); // 同一外弦固定在各自的铜骨上。
	}else if(UV.x>4.5 && pane>4.){
		middle=vec3(sign(UV2.x)*1.618,8.387,.092); // 内肋按左右两条完整弧线脱落。
	}
	vec2 slot=middle.xy+sector*37.19; // 十三个方向不重复断裂次序。
	float seed=grain(slot); // 本片的破碎角速度相位。
	float toss=grain(slot+34.31); // 轴向抛射的随机分量。
	float heavy=max(frame,step(4.5,UV.x)); // 铜条的惯性比薄玻璃大。
	float radius=length(middle.xy); // 离受力中心的半径。
	float age=rupture.x-.0166*radius-.085*seed-.059*heavy-.116*frame; // 压力沿肋条传递。
	float t=max(.0,age); // 断裂之前维持固定装配关系。
	float travel=t*(1.41-.41*exp(-4.64*t)); // 迎风面积减小后稍快跌落。
	vec3 axis=normalize(vec3(seed-.476,toss-.543,.461-grain(slot-18.94))); // 不同断口决定局部旋转轴。
	float angle=(1.26+4.76*seed)*(1.-.639*heavy)*travel*(.516+toss); // 铅条翻面较缓。
	vec3 radial=normalize(vec3(middle.xy,.0)); // 穹顶上的径向。
	vec3 scatter=(radial*(6.17+19.39*seed)+vec3(-radial.y,radial.x,.0)*(toss-.49)*6.09)*(1.-.547*heavy); // 封边松脱时受到的侧推力。
	vec3 shove=vec3(.0,.0,(toss-.512)*19.123+3.13); // 一部分向相机滑来，另一部分落入远塔。
	// 上方两段沿破口往外翻，释放锁石施加的环向预应力，重力继续控制落速。
	float side=sin(sector*6.2831853); // 以窗框的合缝为左右分界。
	float high_sector=smoothstep(.13,.941,-cos(sector*6.2831853)); // 沿两侧逐级减弱。
	vec3 pry=vec3(-cos(sector*6.2831853),side,.0)*sign(side)*high_sector; // 横向力换回单片局部轴。
	scatter+=pry*frame*(14.765+16.991*rupture.y);
	vec3 velocity=(scatter+shove)*(1.-exp(-1.69*t))/1.69; // 空气阻力对轻片的影响。
	vec3 drop=mat3(transpose(MODEL_MATRIX))*vec3(.0,-23.127*t*t,.0); // 无论属于哪一瓣都向真实下方掉落。
	float scale=1.-smoothstep(1.011,1.42,t); // 已落进井底的碎片从深处退场。
	mineral=VERTEX;
	section=UV;
	VERTEX=middle+turn_about(VERTEX-middle,axis,angle)*scale+velocity+drop;
	face=MODELVIEW_NORMAL_MATRIX*turn_about(NORMAL,axis,angle);
	fracture=vec4(age,seed,toss,pane);
}

void fragment(){
	vec3 n=normalize(face); // 直接查看黑铅的背面。
	float facing=abs(dot(n,VIEW)); // 边缘露出厚实铜条。
	vec3 ray=reflect(-VIEW,n); // 旋转时掠过两侧窗格和顶部的光源。
	vec2 p=mineral.xy; // 窗上固定的纹理。
	float oxide=streaks(p*4.31+15.82*fracture.y); // 矿物内部氧化程度。
	float wave=streaks(vec2(p.x*10.71,p.y*3.67)+1.671*oxide); // 熔铸时被拉长的气泡。
	float chip=streaks(41.*p+wave); // 近处的细钝划痕。
	vec3 sky=mix(vec3(.594,.849,1.),vec3(.991,.493,.181),rupture.y); // 井壁天光。
	float sheen=pow(max(.0,dot(ray,normalize(vec3(.281,.731,.389)))),9.); // 广面反射。
	float slit=pow(max(.0,1.-abs(ray.x+.136*ray.y-.271)),47.); // 极窄的窗棂亮带。
	float seam=1.-smoothstep(.067,.153,section.y); // 窗棂的金属引线。
	float edge=1.-smoothstep(.342,.513,section.y); // 倒角。
	float age=fracture.x; // 从压力到达这片玻璃起算。
	float flash=exp(-17.*abs(age-.027)); // 每片只在崩离的一刻点亮。
	float lit=.476+.494*wave+.248*oxide+.132*chip; // 染色玻璃的厚度差异。
	float iridescence=.5+.5*cos(fracture.w*7.297-.775+oxide*.37); // 顺着分度弧线留下烧结色。
	int tone=int(section.x+.5); // 选用实际材料。
	vec3 hue=vec3(.033,.207,.499); // 深钴釉。
	if(tone==1)hue=vec3(.253,.572,.711);
	else if(tone==2)hue=vec3(1.,.544,.184);
	else if(tone==3)hue=vec3(.273,.068,.089);
	else if(tone==4)hue=vec3(.939,.848,.683);
	vec3 lead=vec3(.117,.092,.106)+vec3(.843,.439,.143)*(.381+.316*slit+.22*oxide+.178*chip)*(.49+.53*facing); // 暗铅被摩擦露出旧金箔。
	vec3 color=hue*lit*(.761+.339*fracture.z+.206*iridescence)*(.692+.308*facing); // 转向光源的板片略透光。
	color+=sky*(.088*wave+.172*slit+.231*sheen+.174*edge*oxide);
	if(tone==5)color=lead*(.31+.562*edge+.622*sheen)+vec3(.141,.095,.053)*oxide;
	color=mix(color,lead*.232,seam);
	float fresnel=pow(max(.0,1.-facing),2.53); // 玻璃横过相机时出现的尖锐闪点。
	color+=vec3(1.,.896,.712)*(sheen+slit+fresnel)*(.143+.517*edge+.716*smoothstep(.0,.206,age));
	// 金箔沿尖券弧度镶进玻璃内部。窗中有窗，局部散开后只剩不完整的刻印。
	float radius=length(p); // 券拱半径。
	float x=abs(atan(p.x,p.y))/(PI/13.); // 到本瓣中心线的角度比例。
	float u=clamp((radius-3.754)/8.816,.0,1.); // 同几何的弧长。
	float arch=.068+.664*pow(max(.0,sin(u*PI)),.767)*(1.104-.331*u); // 尖瓣两侧的弦长。
	vec2 dial=p-vec2(.0,15.686); // 环窗的小玫瑰。
	float d=length(dial); // 玻璃嵌珠的刻度半径。
	float petal=.5+.5*cos(6.*atan(dial.y,dial.x+.0001)); // 六重花瓣。
	float band=min(abs(d-1.96),abs(d-1.18-.493*petal)); // 笔直铅条以外的金线。
	if(radius<13.052){
		float off=radius*(PI/13.)*(x-arch*.733); // 尖瓣内的正交距离。
		vec2 center=(p-vec2(.0,7.924))*vec2(1.476,.528); // 内嵌一片暗珐琅。
		float jewel=length(center); // 菱形弧面。
		band=min(abs(off),abs(jewel-.823+.052*cos(8.*atan(center.y,center.x+.0001))));
		band=min(band,min(abs(radius-3.237),abs(radius-12.823)));
		if(tone!=5 && radius>4.1){
			color=mix(color,color*vec3(.361,.739,.924),smoothstep(.011,.577,off));
			color+=vec3(.084,.473,.681)*exp(-15.*(jewel-.496)*(jewel-.496))*(.341+.797*wave);
			color*=1.-.646*exp(-6.*jewel*jewel);
		}
	}else if(radius>=18.35){
		band=min(abs(radius-19.13),abs(fract(8.*x)-.5)*.614); // 外弦上鎏金的分度。
	}
	float gold=1.-smoothstep(.023,.086,band); // 铅版的反光。
	float gild=1.-smoothstep(.002,.069,abs(band-.114)); // 相邻暗边。
	float lamp=smoothstep(-.771,-.119,rupture.x)*(1.-smoothstep(-.022,.256,age)); // 天光由背面穿过玻璃。
	float reveal=(.41+.71*oxide+.397*wave)*(.511+.803*lamp); // 散射不在各瓣等亮。
	float vivid=pow(.5+.5*cos(9.138*radius+1.731*oxide+4.87*x),4.); // 受热卷曲的弧状纹理。
	color*=1.-.339*gild;
	color=mix(color,vec3(.883,.579,.258)*(.537+.724*wave+.239*lamp),.861*gold);
	if(tone<5){
		color+=(hue*vec3(.941,1.231,1.21)*(.733+.399*vivid)+vec3(.097,.058,.013))*reveal*(1.-seam)*lamp;
		color+=vec3(.991,.826,.558)*(.117+.961*oxide)*edge*(1.-seam)*lamp; // 边棱先透光。
	}else{
		color+=vec3(1.,.777,.396)*(.513*edge+.319*sheen+.117*lamp)*(.371+.793*wave);
	}
	color*=1.-.461*smoothstep(.0,.237,age)*facing;
	float spark=flash*(.383+edge*.414+.777*fracture.z); // 破裂处逆光穿过薄边。
	color+=vec3(1.,.699,.351)*spark;
	float mist=.184+.613*smoothstep(.387,1.174,age); // 钟井奇点附近的弥散光。
	ALBEDO=mix(color,vec3(.124,.121,.217)+sky*.097,mist);
}
