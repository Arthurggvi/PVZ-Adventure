// 两批薄屑。用带折线的双面几何接光，透明尘团只保留在机台深度前方的部分。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform bool soft; // 柔软浮灰和硬铜片共用实例通道。
varying vec4 current; // 随机种子、透明度、热度与离板后的相对进度。
varying vec3 direction; // 卷边随碎片转动的世界法线。

float dust_hash(vec2 x) {
	vec3 n=fract(x.xyx*vec3(.1071,.1199,.1023)); // 为每团灰生成稳定的扰动。
	n+=dot(n,n.yzx+21.35);
	return fract((n.x+n.y)*n.z);
}
float eddy(vec2 p) {
	vec2 tile=floor(p); // 噪声网格左下顶点。
	vec2 f=smoothstep(vec2(.0),vec2(1.),fract(p)); // 格点间的平滑插值权重。
	return mix(mix(dust_hash(tile),dust_hash(tile+vec2(1.,.0)),f.x),
		mix(dust_hash(tile+vec2(.0,1.)),dust_hash(tile+vec2(1.)),f.x),f.y);
}

void vertex(){
	current=INSTANCE_CUSTOM;
	direction=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}

void fragment(){
	float seed=current.x; // 单片固有的色差和细节偏移。
	float hot=current.z; // 碰撞激发的亮度。
	float fade=current.y; // 临近落下时的可见度。
	if(soft){
		vec2 u=UV-.5; // 灰团中心为原点。
		float shape=max(.0,1.-4.*dot(u,u)); // 把外轮廓收在四边形内。
		vec2 billow=u*4.317+seed*51.91+current.w*vec2(.13,.56); // 速度较慢的内部涡流。
		float air=eddy(billow)*.571+eddy(billow*2.496)*.308+eddy(billow*5.75)*.121; // 叠加三个尺度的密度。
		float alpha=(.051+.352*smoothstep(.277,.718,air))*shape*shape; // 边缘稀疏处再次衰减。
		ALBEDO=mix(vec3(.827,.729,.62),vec3(.577,.594,.652),seed)+vec3(.31,.19,.121)*hot;
		ALPHA=alpha*fade*(1.-.39*current.w);
	}else{
		vec3 n=normalize(direction); // 薄片翻转后的受光面。
		vec3 sun=normalize(vec3(-.481,.367,-.669)); // 井口斜入射光方向。
		float rim=abs(dot(n,sun)); // 两面都接收日光。
		float glint=pow(abs(dot(n,normalize(vec3(-.294,1.,.134)))),13.); // 迎光面闪过的窄亮斑。
		float back=pow(abs(dot(n,normalize(vec3(.841,.389,.71)))),17.); // 从反面掠过的第二处反射。
		vec3 colour=mix(vec3(.814,.431,.191),vec3(.989,.917,.794),smoothstep(.71,.974,seed)); // 混入少量镀银碎片。
		ALBEDO=colour*(.223+.348*seed+.512*rim+hot*.402)+vec3(1.,.861,.576)*(glint*1.311+.773*back);
		ALPHA=fade*(.803+.167*seed);
	}
}
