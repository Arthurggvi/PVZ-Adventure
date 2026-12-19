// 每次表演的活动灯具，三行镜头数据后附上灯头、焦点两行真实米制坐标。
// 仅当前车队三个材质收到绑定。垂直白灯以外，各光轴都和场内转头指向相同位置。
uniform sampler2D theatre_lights : filter_nearest, repeat_disable;
uniform int theatre_count=0;

vec3 press_irradiance(vec3 position_m,vec3 n,vec3 view_axis,float rough,float film){
	vec3 sum=vec3(0.);
	for(int i=0;i<24;i++){
		if(i>=theatre_count) break;
		vec4 focus=texelFetch(theatre_lights,ivec2(i,4),0);
		vec3 target_m=focus.xyz;
		vec2 delta=position_m.xz-target_m.xz;
		if(dot(delta,delta)>34.) continue;
		vec3 head_m=texelFetch(theatre_lights,ivec2(i,3),0).xyz;
		vec3 line=target_m-head_m;
		vec3 path=position_m-head_m;
		float distance2=max(dot(line,line),.04);
		float z=dot(path,line)/distance2;
		if(z<.02 || z>1.58) continue;
		vec3 disp=path-line*z;
		vec4 aperture=texelFetch(theatre_lights,ivec2(i,2),0);
		float radius=mix(.134,focus.w,min(z,1.25));
		float u=dot(disp,disp)/max(radius*radius,.008);
		if(u>6.) continue;
		vec4 source=texelFetch(theatre_lights,ivec2(i,1),0);
		float direct=clamp(dot(n,-normalize(path)),0.,1.);
		float wet=clamp(dot(reflect(normalize(path),n),view_axis),0.,1.);
		float gloss=pow(wet,8.+54.*(1.-rough))*(.25+film*.94);
		float spill=exp(-u*1.19);
		float cone=(1.-smoothstep(.56,1.05,u))*.49+spill*.67;
		float lux=(.17+.92*direct)*cone*(.76+.29*aperture.y)*source.w;
		sum+=mix(source.rgb*source.rgb,source.rgb,.29)*(.61*lux+gloss*spill*.94*source.w);
		sum+=vec3(.64,.83,1.)*spill*gloss*.21*source.w;
	}
	return sum/(1.+sum*.98);
}
