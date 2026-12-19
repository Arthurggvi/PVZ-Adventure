// 来时的足迹收回活体。只着色骨架上的不透明部分，缝隙处的光留给原来的世界。
shader_type canvas_item;
render_mode unshaded;
uniform bool unwinding; // 首领反击时，三次走齿同时刻在冷蓝底片上。
uniform float returning;
uniform float age;
varying float ink;
void vertex(){
	ink=COLOR.a;
}
void fragment(){
	vec4 pigment=texture(TEXTURE,UV);
	float key=dot(pigment.rgb,vec3(.213,.718,.069));
	vec3 blue=mix(vec3(.164,.39,.671),vec3(.699,.974,1.),smoothstep(.05,.883,key));
	vec3 bone=mix(vec3(.482,.266,.121),vec3(1.,.923,.69),smoothstep(.039,.811,key));
	float edge=clamp(fwidth(pigment.a)*1.946,.0,1.);
	vec3 light=mix(blue,bone,returning*(1.-smoothstep(.164,.782,age)));
	light+=edge*vec3(.27,.311,.348);
	float intense=(.462+.34*edge)*(.57+.43*smoothstep(.0,.062,age));
	if(unwinding){
		float tick=pow(max(.0,cos(age*3.*TAU)),3.); // 扣齿时露出清晰剪影。
		float layer=smoothstep(.5,.889,ink); // 最前方是历史姿势，其后逐层冷却。
		vec3 flash=mix(vec3(.293,.774,1.),vec3(1.,.813,.456),returning); // 复生者带有金边。
		light=mix(light*.716,flash*(.534+.734*key),.527);
		light+=flash*(.616*edge+.233*tick)+vec3(.164,.186,.229)*layer;
		intense=(.413+.166*tick+.357*edge)*(.586+.414*smoothstep(.0,.086,age));
	}
	COLOR=vec4(light,pigment.a*ink*intense*(1.-smoothstep(unwinding?.68:.258,unwinding?.992:.926,age)));
}
