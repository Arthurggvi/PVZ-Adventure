// 翼根绕肩部转动，收翼时羽尖沿躯干后掠。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

void vertex(){
	float age=INSTANCE_CUSTOM.x;
	float fly=smoothstep(.0,.16,age);
	if(UV.y>.5){
		float side=UV.y>.0 && UV.y<2.?-1.:1.;
		vec3 root=vec3(-.043,.159,side*.048);
		vec3 q=VERTEX-root;
		float fold=-side*1.37*(1.-fly);
		float stroke=side*mix(-.468,sin(age*21.+.18)*1.016,fly);
		q.xz=mat2(vec2(cos(fold),sin(fold)),vec2(-sin(fold),cos(fold)))*q.xz;
		q.yz=mat2(vec2(cos(stroke),sin(stroke)),vec2(-sin(stroke),cos(stroke)))*q.yz;
		VERTEX=root+q;
	}else if(VERTEX.x<-.073 && VERTEX.y>.134){
		VERTEX.y+=.035*sin(INSTANCE_CUSTOM.y*13.1)*(1.-fly);
	}
}
void fragment(){
	ALBEDO=vec3(.005,.012,.017)+vec3(.034,.053,.067)*max(.0,NORMAL.y);
}
