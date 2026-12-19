// 暮色里的短闪。几何虫体和发光晕用不同的混合方式，圆晕总是朝向当前镜头。
shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never,shadows_disabled,fog_disabled;
varying vec4 lantern; // 亮度、暖色变化、翼振、相对大小。

void vertex() {
	lantern = INSTANCE_CUSTOM;
	vec3 heart = (MODELVIEW_MATRIX*vec4(.0,.0,.0,1.)).xyz; // 虫身末端亮点投到眼空间。
	float d = max(.21,-heart.z); // 与相机的实际距离。
	float size = (.138+.023*d)*lantern.w; // 远处散焦光比虫身衰减慢。
	POSITION = PROJECTION_MATRIX*vec4(heart+vec3(VERTEX.xy*size,.0),1.);
}

void fragment() {
	vec2 offset = (UV-.5)*2.; // 离发光体表面的径向距离。
	float r2 = dot(offset,offset); // 角半径的平方。
	float warm = lantern.y; // 稍带黄绿的个体差异。
	vec3 tint = mix(vec3(1.,.614,.229),vec3(.831,1.,.302),warm); // 同一虫群中有浅黄与蜜色。
	float skirt = (.106/(1.+18.*r2)+.157*exp(-29.*r2))*(1.-smoothstep(.36,1.,r2)); // 在潮湿空气里散开的微光。
	float core = exp(-465.*r2); // 明亮的发光器，近摄时保留实物边界。
	ALBEDO = tint*skirt+mix(tint,vec3(1.,1.,.76),.62)*core*1.32;
	ALPHA = lantern.x;
}
