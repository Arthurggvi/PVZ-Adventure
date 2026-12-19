// 切开的石英表镜。棱面承接日轮与深井的两层反射，断口先炽白，放缓后只剩侧面闪光。
shader_type spatial;
render_mode unshaded,cull_disabled,fog_disabled,shadows_disabled;

varying vec4 mineral; // 断面厚度、冷暖、剩余热量与寿命。
varying vec3 facet; // 世界坐标下各个晶面。
varying vec3 ray; // 指向眼点的世界坐标射线。
void vertex(){
	mineral=INSTANCE_CUSTOM;
	facet=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	ray=CAMERA_POSITION_WORLD-(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
	vec3 v=normalize(ray); // 相机迎面方向。
	vec3 n=normalize(facet); // 片体翻转时连续改变。
	vec3 r=reflect(-v,n); // 切面中的天空。
	float side=1.-abs(dot(n,v)); // 临近掠射角时增强透光。
	float sky=smoothstep(-.43,.29,r.y); // 井壁蓝影到天窗。
	float arc=pow(abs(dot(r,normalize(vec3(-.52,.34,-.81)))),8.); // 镜面上的暖反光。
	float bevel=smoothstep(.853,1.,UV.y); // 球差集中在窄棱。
	float window=smoothstep(.16,.36,cos(8.*atan(r.y,r.x+.0001)+.6)); // 日轮肋骨隔开的窗光。
	vec3 metal=mix(vec3(1.,.643,.16),vec3(.222,.628,1.),mineral.y); // 对应刻线的哪一侧。
	vec3 edge=mix(metal,vec3(1.),.692); // 表面极薄的一层银。
	vec3 cast=.079*metal+metal*(sky*.45+mineral.z*.564+.17*window); // 石英内部的散射。
	ALBEDO=cast+edge*(.63*bevel+arc*1.15+side*side*.434+mineral.z*.247);
}
