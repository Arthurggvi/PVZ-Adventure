// 太阳在悬尘中的体积。射线沿锥轴收敛，掠过外壳时光程变短，金属遮挡由本身的深度测试决定。
shader_type spatial;
render_mode unshaded,cull_back,blend_add,depth_draw_never,fog_disabled,shadows_disabled;

uniform float order; // 两条巡行的光与跟随指针的第三条光。
uniform vec3 emitter; // 角膜光心。
uniform vec4 reach; // 轴向及其长度，单位为米。
uniform vec4 sunlight; // 动作秒、锥底半径、能量、坠落阶段。
varying vec3 entry; // 观察射线进入体积的第一处交点。

void vertex(){
	entry=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

float salt(vec2 x){
	vec3 h=fract(x.xyx*vec3(.1031,.1041,.1137)); // 每粒悬尘有各自的光程。
	h+=dot(h,h.yzx+31.62);
	return fract((h.x+h.y)*h.z);
}
float vapor(vec2 p){
	vec2 id=floor(p); // 雾中相邻的四个密度样本。
	vec2 u=smoothstep(vec2(.0),vec2(1.),fract(p)); // 亚像素变化时连续穿过边界。
	return mix(mix(salt(id),salt(id+vec2(1.,.0)),u.x),mix(salt(id+vec2(.0,1.)),salt(id+1.),u.x),u.y);
}

void fragment(){
	vec3 view=normalize(entry-CAMERA_POSITION_WORLD); // 相机到体积的视线。
	vec3 gap=CAMERA_POSITION_WORLD-emitter; // 两个视锥顶点的偏移。
	float angle=dot(view,reach.xyz); // 两条光轴夹角的余弦。
	float lateral=max(.000006,1.-angle*angle); // 极近共轴时避免除零。
	float t=clamp((dot(gap,reach.xyz)-angle*dot(gap,view))/lateral,.0,reach.w); // 视线与光柱最接近处的轴向坐标。
	float s=t/reach.w; // 由眼到承台的相对进度。
	vec3 axis=gap-t*reach.xyz; // 相对光心的向量。
	vec3 radial=axis-dot(axis,view)*view; // 最短距离连线。
	float radius=sunlight.y*(.108+.892*s); // 此处实际口径。
	float r=length(radial)/radius; // 0 为光核，1 为外侧。
	float side=dot(radial,cross(view,reach.xyz))/sqrt(lateral)/radius; // 光轴两侧独立取样。
	float dt=sunlight.x+order*1.38; // 三道光穿过不同的空气。
	vec2 vortex=vec2(side*2.51+.161*s,5.*s-dt*.711); // 受下泄气流拖动的絮状尘。
	float cloud=.612*vapor(vortex)+.273*vapor(vortex*3.467)+.115*vapor(vortex*8.964); // 以较细的空气纹理打散光边。
	float comb=vapor(vec2(side*44.,dt*.682+1.08*s+cloud*.646)); // 眼睑与虹膜的狭缝投影。
	float columns=vapor(vec2(side*15.,s*.627+dt*.281)); // 持续的主光柱沿程逐渐分开。
	float angle_gain=min(1.42,.71*inversesqrt(.085+lateral)); // 斜视时更长的散射厚度。
	float thickness=sqrt(max(.0,1.-r*r))*(1.-smoothstep(.58,.994,r)); // 接近切线时视线穿过的雾最薄。
	float pupil=.193+.267*comb+.58*columns*columns; // 经过眼球内部的明暗条纹。
	float filament=pow(max(.0,comb-.32),2.7)*(.41+.59*cloud); // 瞳孔中的细小透光支束。
	float air=(.303+.991*cloud)*pupil*(.123+.517*exp(-4.37*r*r))+.584*filament; // 松散的体积光。
	float core=exp(-47.*r*r)*.189+.487*exp(-935.*r*r); // 中心狭长的直射区。
	float split=abs(r-.126-.035*cloud); // 外侧两缕折光在雾中缓慢进动。
	air+=.206*exp(-3148.*split*split)*(.49+cloud);
	vec3 hue=mix(vec3(1.,.723,.326),vec3(1.,.447,.157),sunlight.w); // 从日晕到日食。
	if(order>1.5) hue=vec3(.162,.643,1.);
	vec3 white=mix(hue,vec3(1.,.984,.891),.593); // 光核的温度变化较小。
	float exit_light=.868+.267*pow(s,4.)+.186*exp(-12.*s); // 击中托盘时叠加反射。
	ALBEDO=(hue*air*angle_gain+white*core)*thickness*exit_light*sunlight.z;
	ALPHA=1.;
}
