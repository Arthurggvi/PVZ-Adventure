// 十三叶光阑。片体移动，外护圈截断藏入侧槽的部分。
shader_type spatial;
render_mode unshaded,cull_disabled,shadows_disabled,fog_disabled;

uniform vec3 pivot=vec3(11.39,1.,.0); // 轴孔半径与叶片转角余弦、正弦。
uniform vec4 strain; // 离台秒数、镜像开度、合闸亮度、最终通行开度。
varying vec2 blade; // 簧片自身的米制坐标。
varying vec2 station; // 固定轴座下的极坐标采样平面。
varying flat float number; // 每片的刻度偏移。

void vertex(){
	blade=VERTEX.xy;
	station=vec2(pivot.x,.0)+mat2(vec2(pivot.y,pivot.z),vec2(-pivot.z,pivot.y))*blade;
	number=float(INSTANCE_ID);
}

float scratch(vec2 p){
	vec3 m=fract(vec3(p.xyx)*vec3(.1031,.1019,.0973)); // 冷轧细丝与少量金属斑。
	m+=dot(m,m.yzx+33.33);
	return fract((m.x+m.y)*m.z);
}

float ridge(float d,float w){
	float width=max(w,fwidth(d)); // 镜筒在远处时合并相邻车纹。
	return exp(-abs(d)/width)*w/width;
}

void fragment(){
	float r=length(station); // 转轴外部必须藏进保护罩。
	if(r>12.211){discard;}
	float u=UV.x; // 距叶尖的比例。
	float y=UV.y; // 同一片钢的横截面。
	float v=y*(.318+6.845*u); // 横截面的宽度，米。
	float grain=scratch(floor(vec2(blade.x*23.,v*316.)+number)); // 金属的拉丝方向。
	float pits=scratch(floor(vec2(blade.x*49.,v*42.)+number*17.)); // 冷锻时留下的斑点。
	float slope=number*.483322+atan(pivot.z,pivot.y); // 一整圈的光泽随开合而流动。
	float anisotropy=sin(2.03*slope-.131*blade.x+.13*v+.96); // 固定天井倒影。
	float light=.166+.838*pow(max(.0,anisotropy),7.)+.173*cos(slope-.73); // 柔和漫反射。
	float sky=.293+.707*pow(.5+.5*cos(2.*slope-.41),3.); // 另一侧的夕阳。
	vec3 blue=mix(vec3(.083,.116,.181),vec3(.363,.493,.661),light); // 退火的深蓝。
	vec3 bronze=mix(vec3(.422,.189,.078),vec3(1.,.846,.53),sky); // 边缘滚金。
	float wear=.873+.161*grain+.074*pits; // 发丝打断过于整齐的高光。
	float rolling=sin(7.12*v-.34*u+number)*.017+sin(v*91.)*.015; // 沿弧面伸展的钢纹。
	float edge=ridge(v-.037,.047)+.409*ridge(v-.141,.023); // 刃口高光。
	float rail=ridge(v-.59,.068)+.36*ridge(v-.733,.036); // 铆钉下的凸筋。
	float shade=1.-.88*smoothstep(.447,.814,y); // 相邻叶片挡住表面。
	float nails=length(vec2(mod(blade.x+.17,.848)-.424,v-.364)); // 错落的固定铆钉。
	float trim=1.-smoothstep(.049,.093,nails); // 钉帽。
	float caliper=.79*ridge(r-10.377,.049)+.57*ridge(r-9.847,.033); // 铜箍的反光。
	float seal=ridge(v-.20,.012)+ridge(v-.502,.017); // 细镶线。
	float aureole=exp(-.381*abs(r-10.784*strain.y)); // 透镜边沿的霞光。
	float ember=strain.z*exp(-.161*r); // 快门落锁的短暂热斑。
	vec3 color=blue*(.476+.361*light+rolling)*shade*wear; // 以暗处的蓝钢托住高亮金边。
	color+=bronze*wear*(.368*rail+.236*seal+.337*trim+.466*caliper)*shade;
	color+=vec3(1.,.855,.676)*(.187+sky)*edge*(.381+.644*light);
	color+=vec3(1.,.506,.189)*(edge*.828+seal*.434+.133)*(strain.y*aureole+ember*2.703);
	ALBEDO=color*(1.-.758*smoothstep(10.136,12.105,r));
}
