// 十二刻的旧金表面与十三齿的内擒纵共享一道沿逆向传播的银辉。由观察侧逐层显出倒角和竖截面。
shader_type spatial;
render_mode unshaded,cull_disabled,blend_mix,depth_draw_never,fog_disabled,shadows_disabled;
uniform vec3 epoch; // 出现时刻、已收齿数、是否在印座处。
uniform bool needle; // 手工填金的实心针尖。
varying vec3 direction; // 高光随刻面朝向变化。
varying vec3 local; // 侵蚀痕随本体游走。
varying flat int metal; // 原有材料号。
varying float wear; // 模具上加工出的遮蔽。
void vertex(){
	direction=MODELVIEW_NORMAL_MATRIX*NORMAL;
	local=VERTEX;
	metal=int(UV.x+.5);
	wear=UV.y;
}
float fleck(vec2 p){
	vec3 h=fract(p.xyx*vec3(.1031,.11369,.13787)); // 表面拉丝的粗糙度。
	h+=dot(h,h.yzx+19.19);
	return fract((h.x+h.y)*h.z);
}
void fragment(){
	vec3 n=normalize(direction); // 无论正背面，棱都向外返光。
	if(dot(n,VIEW)<.0)n=-n;
	vec3 v=reflect(-VIEW,n); // 玻璃前后两道窗光。
	float grazing=1.-max(.0,dot(n,VIEW)); // 掠射的反光。
	float angle=atan(local.y,local.x+.00001); // 数字和划痕共用的水平角。
	float r=length(local.xy); // 磨损沿抛光环周向变化。
	float noise=fleck(floor(local.xy*77.64+local.z*19.143)); // 铅白细点。
	float chip=.514+.267*sin(89.71*r+2.717*sin(8.*angle))+.219*noise; // 浅车纹。
	float spec=pow(max(.0,dot(v,normalize(vec3(.713,.373,.591)))),7.); // 大片金属受光。
	float gleam=exp(-28.13*abs(v.x+.391*v.y+.287)); // 窗缝。
	float gold=float(metal==2 || metal==3 || metal==5 || metal==7); // 黄金包边。
	float jewel=float(metal>=10); // 初始镶嵌的微型蓝宝石。
	float go=smoothstep(.0,.142,epoch.x)*(1.-smoothstep(.943,1.189,epoch.x)); // 上弦和卸力。
	float tooth=fract(epoch.y); // 每齿经过最高点时有一线逆光。
	float lock=pow(.5+.5*cos(TAU*tooth),5.); // 三次落座。
	float pass=pow(.5+.5*cos(3.*angle+PI*.5-TAU*epoch.y),11.); // 沿表圈倒走的强光。
	float azimuth=.5+.5*sin(angle*2.-.317); // 向光侧清晰，背侧被雾掩住。
	float broad=clamp(.256+.361*wear+.617*chip,.0,1.21); // 铜面上留出可见的使用痕迹。
	vec3 brass=mix(vec3(.481,.161,.036),vec3(1.121,.664,.196),broad); // 黄金亮部。
	vec3 c=mix(vec3(.037,.108,.191),brass,gold); // 深釉和金色分开。
	c+=vec3(.567,.848,1.)*(.061+.674*spec+.599*gleam+.673*grazing+1.106*jewel);
	c+=vec3(.976,.896,.708)*pass*(.117+.311*gold+.184*lock);
	float opacity=(.728+.207*azimuth+.143*pass+.157*grazing)*(.837+.23*gold+.273*jewel); // 纤薄背影不遮住实际单位。
	if(needle){
		c+=vec3(.832,.713,.376)*(.114+.449*lock+.217*grazing);
		opacity=.903;
	}
	float flash=exp(-19.41*abs(epoch.x-.951)); // 最后一枚销子入槽的白热反光。
	c+=vec3(.914,.581,.247)*flash*(.143+.383*grazing+.167*azimuth);
	ALBEDO=c;
	ALPHA=min(.969,opacity*go)*(1.-.103*epoch.z);
}
