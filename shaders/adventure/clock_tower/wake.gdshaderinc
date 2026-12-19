// 六翼沿三次曲线俯冲。在像面上求逆，得到每一寸空气刚被翼根分开时的局部时钟。
// 尾随翼尖的两股纵涡转向相反。只有井壁随流场折射，离眼较近的承台只接收明暗。
uniform vec4 course; // 航迹经过的中心，单位方向。
uniform vec4 sweep_time; // 距飞越中心的秒数、单程秒数、第几次、当前有效程度。

float aerosol(vec2 p) {
	vec2 low=floor(p); // 连续空间中相邻的四点。
	vec2 u=smoothstep(vec2(.0),vec2(1.),fract(p)); // 湍流相位随空气平滑向外传递。
	return mix(mix(grain(low),grain(low+vec2(1.,.0)),u.x),mix(grain(low+vec2(.0,1.)),grain(low+1.),u.x),u.y);
}
float air_density(vec2 p) {
	vec2 q=mat2(vec2(1.83,1.22),vec2(-1.22,1.83))*p; // 避免投影中重复的正交格纹。
	return .528*aerosol(p)+.272*aerosol(q)+.133*aerosol(p*5.41)+.067*aerosol(q*6.084);
}
float thin_film(float d,float width){
	float u=d/width; // 近似掠射角下的有限厚度。
	return 1./(1.+u*u);
}

// 余焰中的亮屑。横向随涡心膨胀，纵向继承部分掠速后迅速失去惯性。
float sparks_in_air(vec2 flow,float age,float group) {
	vec2 pitch=vec2(53.,26.); // 同层光屑的平均间距。
	vec2 q=flow/pitch; // 沿纵涡划分独立气团。
	vec2 id=floor(q); // 整个气团一起运动。
	float seed=grain(id+vec2(group,1.631)); // 颗粒的受光面。
	vec2 pin=(fract(q)-vec2(.29+.42*seed,.154+.686*grain(id+3.39)))*pitch; // 经过短曝光的铜屑重心。
	pin.y+=pin.x*(.176-.44*seed); // 两侧翻滚稍有差别。
	pin.x/=.971+6.326*exp(-7.411*age)*(.45+seed); // 离开翼端后缩短。
	float r=dot(pin,pin); // 与颗粒的距离平方。
	float flash=.337+.663*pow(.5+.5*sin(19.*age+seed*52.),4.); // 微小切面翻到向光侧。
	return smoothstep(.264,.554,seed)*flash*(1.68*exp(-1.43*r)+.267*exp(-.081*r));
}

vec4 downwash(vec2 site,inout vec2 sight) {
	vec2 normal=vec2(-course.w,course.z); // 与飞行方向垂直。
	vec2 r=site-course.xy; // 与本次瞳孔越过承台的位置之差。
	float along=dot(r,course.zw); // 向前为正的航迹坐标。
	float side=dot(r,normal); // 左右翼。
	// 与 Flight.path 使用同一组系数，两次牛顿修正消去近似匀速带来的延迟。
	float s=clamp(along/1793.,-1.,1.); // 以半程为单位的距离。
	float v=s/(1.218-.218*s*s); // 中心附近对应较高的掠过速度。
	for(int j=0;j<2;j++){ // 在整个画幅内保持压力前缘与翼面同步。
		v-=((1.218-.218*v*v)*v-s)/(1.218-.654*v*v);
	}
	float t=sweep_time.x-.5*sweep_time.y*v; // 这一处刚被翼面通过的时刻为零。
	float plunge=clamp((1.25-sweep_time.y)*4.,.0,1.); // 俯冲开始时同一次攻击的速率。
	float last=sweep_time.z*.2; // 后两次展翅的反作用更强。
	float radius=59.+26.*plunge; // 与枯竭判定半宽一致。
	float span=abs(side); // 到中心线的距离。
	if(t<-.284 || t>.632 || span>518.) return vec4(.0);
	float age=max(t,.0); // 翼梢过去后卷吸。
	float transport=1.-exp(-6.27*age); // 向外摊开的气帘首先急剧外扩，随后受阻。
	float slip=sign(side); // 左右翼的涡量符号相反。
	float phase=slip*6.87+15.73*sweep_time.z; // 每一侧空气各自的初始扰动。
	float envelope=sweep_time.w*(1.-smoothstep(417.,517.,span)); // 离开镜头后的余流在外侧消散。
	float pressure=smoothstep(-.284,-.129,t)*(1.-smoothstep(-.056,.123,t)); // 翼身到达前的下压和到达后的回弹。
	float delta=span-radius; // 未扰动的气帘，位于真实路径两侧。
	float advance=(1.-smoothstep(-19.,99.,delta))*.324+.213*thin_film(delta,33.); // 先导暗影。
	float lens=thin_film(delta-14.,6.3)+.3*thin_film(delta-38.,17.); // 暗影两侧掠过一线铜色。
	float shade=advance*pressure; // 两侧短暂的透射率差异。
	vec3 light=vec3(.956,.663,.284)*lens*pressure*.318; // 黄铜在翼缘下泄出的一线反光。
	if(t>-.061){
		float pulse=smoothstep(-.061,.092,t)*(1.-smoothstep(.206,.629,t)); // 快速吸入而后逐渐散去。
		float bank=.863+.556*last; // 每一程收翼角的差别。
		float circulation=transport*(171.+43.*last); // 涡心从两侧滑开的距离。
		float center=radius+circulation+14.*sin(.00731*along+phase)*transport; // 两根不完全平行的纵涡。
		float edge=span-center; // 向外为正。
		float spread=43.+92.*transport; // 外扩的湿空气厚度。
		float twist=edge/spread; // 横向截面。
		float ridge=exp(-twist*twist); // 两股卷流中心。
		float turn=3.67*age+2.69*transport-.00222*along+phase; // 湿气在截面中的旋转相位。
		float ribbon=turn+twist*2.74; // 投影到相机的折叠面。
		float scroll=sin(ribbon)*transport*ridge; // 顺着纵涡卷起的叶片。
		vec2 a=vec2((along-193.*transport)*.00676+phase,edge*.0186+.82*scroll-age*1.53); // 受气流实际带动的棉絮。
		float cloud=air_density(a); // 连续密度。
		vec2 h=vec2(a.x*.75+phase*.43,twist*.76+cloud*1.91+.657*scroll); // 让丝束随着外层水雾散开。
		float fiber=air_density(h*vec2(1.72,5.1)); // 更细的一层羽丝。
		float wrinkle=edge+spread*(.416*scroll+.924*(cloud-.5)+.172*(fiber-.5)); // 受旋转折叠的明暗边界。
		float curl=thin_film(wrinkle,7.+17.*transport); // 翻卷主光面。
		float thread=thin_film(wrinkle-12.*scroll,1.17+1.36*transport)+.542*thin_film(wrinkle+.33*spread,1.21); // 纤细的焦散边。
		float body=thin_film(wrinkle+.26*spread,spread*.742); // 主体水汽。
		float along_wind=.5+.5*cos(2.272*turn-.023*along+4.*cloud); // 湍动薄云受塔中明暗柱的调制。
		float chalk=body*smoothstep(.16,.856,.57*cloud+.43*fiber)*(.291+1.467*fiber); // 白雾浓度。
		float crest=(.612*thread+.471*curl)*(.34+fiber*1.012)*(.631+.64*along_wind); // 翼尖后方折射亮弧。
		float center_air=thin_film(span,54.+57.*transport)*(1.-smoothstep(.104,.477,age)); // 眼下的通道。
		float channel=(1.-smoothstep(-67.,27.,edge))*(1.-.41*ridge); // 来不及回填的真空暗区。
		float haze=(.829+.448*last)*pulse; // 抬高末次飞过的尾焰。
		float vacuum=smoothstep(.012,.129,t)*(1.-smoothstep(.219,.548,t)); // 在白翼完全扫过之后浮现。
		vec3 cold=mix(vec3(.594,.802,1.),vec3(.531,.656,1.),plunge); // 背光一侧的冷色阴影。
		vec3 sun=mix(vec3(1.,.816,.514),vec3(1.,.537,.216),plunge); // 向光一侧受日食染色。
		vec3 pearl=mix(cold,sun,.5+.5*sin(ribbon)); // 随涡流翻转的受光面。
		float plume=thin_film(wrinkle-.618*spread,29.+23.*transport)*smoothstep(.223,.817,fiber); // 位于主流外侧的半透明薄层。
		float glimmer=thin_film(wrinkle+.555*spread+11.*scroll,2.63)*smoothstep(.29,.7,cloud); // 裂开的空气中透出的金箔残屑。
		light+=haze*(pearl*chalk*.594+sun*crest*.853+cold*plume*.391+vec3(.99,.925,.781)*(.263*center_air+.397*glimmer));
		shade+=channel*.454*vacuum+body*.171*haze;
		float spray=sparks_in_air(vec2(along-291.*transport,edge),age,phase); // 迎风第一层，出翼即发亮。
		spray+=.641*sparks_in_air(vec2(along-418.*transport,edge+.667*spread),age,phase+4.21); // 第二层从卷流内缘飞出。
		light+=vec3(1.,.809,.432)*pulse*spray*(.413+.893*last)*thin_film(edge,134.);
		// 空气压力改变远井的视差。植株、警告线和实体机座不受这一层折射影响。
		float suck=bank*(.461+.539*cloud)*ridge*(.764+.324*scroll); // 涡心两侧卷吸，摄像机只接收一次色散。
		sight+=(normal*slip*(19.*suck-7.*center_air)+course.zw*(11.*channel+9.*suck))*pulse*envelope/bounds.zw;
	}
	return vec4(light,shade)*envelope;
}
