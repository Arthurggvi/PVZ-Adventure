// 散射的刻度石英沿出射时的抛物线逆向归槽。每齿收回一圈，三齿走完熄灭。
shader_type spatial;
render_mode unshaded,cull_back,blend_add,depth_draw_never,fog_disabled,shadows_disabled;
uniform vec3 epoch; // 反击秒、回转示数、右舷收拢。
varying vec3 facets; // 截面朝向。
varying vec3 light; // 色温与亮度。
float seed(vec2 p){
	vec3 h=fract(p.xyx*vec3(.1319,.0947,.1671)); // 各个分度只在远处散开，终点完全落在槽上。
	h+=dot(h,h.yzx+31.62);
	return fract((h.x+h.y)*h.z);
}
void vertex(){
	vec2 id=INSTANCE_CUSTOM.xy; // 六十个位置及三次逆走。
	float a=seed(id+2.171); // 远处轴向偏差。
	float b=seed(id-5.319); // 飞行能量。
	float end=.319*(1.+id.y); // 接触擒纵的实际时刻。
	float u=clamp((end-epoch.x)/(.334+.163*a),.0,1.); // 离归位还有多久。
	float turn=-TAU*id.x/60.+u*u*(b-.71)*.43; // 回到这一路的秒刻。
	vec3 radial=vec3(cos(turn),sin(turn),.0); // 掠过机匣的径向。
	vec3 tangent=vec3(-radial.y,radial.x,.0); // 晷针的正切。
	vec3 center=radial*(11.184+u*(.446+u*(19.+63.*b)))+vec3(.0,.0,.574+u*(a-.461)*41.); // 光心上方的弧线。
	vec3 flight=normalize(radial*(.71+u*(38.+126.*b))+vec3(.0,.0,(a-.461)*41.)); // 运动方向沿抛物线导数变化。
	float angle=a*TAU+u*5.143; // 每枚石英在归位时翻面。
	vec3 left=cos(angle)*tangent+sin(angle)*cross(flight,tangent); // 横截面上的第一根轴。
	vec3 up=cross(flight,left); // 光轴上方。
	mat3 frame=mat3(flight,left,up); // 片面沿真实运动路径延展。
	vec3 scale=vec3(.317+u*(.926+b*2.716),.184+.173*b,.092+.146*a); // 快门中的拖影在入槽一刻收紧。
	VERTEX=center+frame*(VERTEX*scale);
	facets=MODELVIEW_NORMAL_MATRIX*frame*(NORMAL/scale);
	float shimmer=smoothstep(.0,.112,epoch.x)*(1.-smoothstep(.017,.083,epoch.x-end)); // 离开表面的反光。
	float life=(1.-smoothstep(.779,1.,u))*shimmer; // 宏观飞散不叠成一片白光。
	light=mix(vec3(.38,.791,1.),vec3(1.,.723,.334),smoothstep(.207,.671,b))*life*(.637+.436*id.y);
}
void fragment(){
	float gloss=abs(dot(normalize(facets),VIEW)); // 对着天光翻面时闪一下。
	ALBEDO=light*(.381+1.367*pow(gloss,5.));
	ALPHA=1.;
}
