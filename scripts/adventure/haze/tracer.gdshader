// 以两端真实世界坐标展开曳光。尾部先冷却，燃料耗尽后短暂留下一缕灰迹。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;
varying flat vec4 data;

void vertex(){
	// 多重网格的第二轴沿弹道，宽度朝向视点，轴端能被机身和建筑挡住。
	vec3 center=MODEL_MATRIX[3].xyz;
	vec3 axis=MODEL_MATRIX[1].xyz;
	vec3 eye=normalize(CAMERA_POSITION_WORLD-center);
	vec3 across=normalize(cross(eye,axis));
	data=INSTANCE_CUSTOM;
	vec3 p=center+axis*VERTEX.y+across*VERTEX.x*length(MODEL_MATRIX[0].xyz);
	POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(p,1.);
}

void fragment(){
	float decay=data.x;
	float burn=data.y;
	float copper=data.z;
	float opacity=data.w;
	float k=1.-UV.y;
	float heat=exp(-k*3.83-decay*13.41);
	float edge=abs(UV.x-.5)*2.;
	float tip=1.-smoothstep(.0,.056,k);
	float kernel=exp(-edge*edge*57.);
	float halo=exp(-edge*edge*4.98);
	float ember=burn*heat;
	float frost=burn*smoothstep(.26,.94,heat);
	vec3 red=mix(vec3(.941,.186,.027),vec3(1.,.48,.069),copper);
	vec3 hot=mix(red,vec3(1.56,1.16,.714),frost);
	vec3 cloud=vec3(.245,.249,.246);
	ALBEDO=mix(cloud,hot,clamp(ember*4.13,.0,1.));
	float tail=(1.-k)*exp(-decay*8.77);
	float body=(kernel*.96+halo*.249)*clamp(heat*3.,.0,1.);
	float light=burn*(body+halo*.76*tip)+.183*halo*tail;
	ALPHA=clamp(light*opacity,.0,1.)*smoothstep(.0,.053,k);
}
