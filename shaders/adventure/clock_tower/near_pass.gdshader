// 只有贴上镜头的八足和带快门的俯冲进入近场。落地后的前后关系由三维深度决定。
shader_type canvas_item;
render_mode unshaded;
uniform vec4 flight; // 运动矢量、掠过玩家上方的比例、眼球的近场反射。
uniform vec3 glass;
uniform vec4 marks[8];
uniform vec4 film=vec4(0.,0.,1422.,800.);
void fragment(){
	vec4 body = texture(TEXTURE,UV);
	// 在保护玻璃背面爬过，焦外投影略落后先着地的钩爪。
	vec2 p = film.xy+UV*film.zw-glass.xy;
	float dim = glass.z*(.258*exp(-dot(p,p)/278833.)+.092);
	float silhouette = body.a*glass.z;
	vec3 shell = body.rgb/max(.092,body.a);
	if(glass.z>.0){
		vec2 pos=film.xy+UV*film.zw;
		// 玻璃上的近影贴合爪尖，铰链的软影落后，增强镜外的纵深。
		float shade=.0;
		for(int j=0;j<8;j++){
			vec2 d=pos-marks[j].xy;
			shade=max(shade,marks[j].z*exp(-dot(d,d)/128.));
		}
		vec2 step_uv=vec2(-.0036,-.024);
		float penumbra=texture(TEXTURE,UV+step_uv).a;
		penumbra+=texture(TEXTURE,UV+step_uv+vec2(.006,.0)).a;
		penumbra+=texture(TEXTURE,UV+step_uv-vec2(.006,.0)).a;
		penumbra+=texture(TEXTURE,UV+step_uv+vec2(.0,.01)).a;
		penumbra+=texture(TEXTURE,UV+step_uv-vec2(.0,.01)).a;
		dim=clamp(dim+glass.z*(.056*penumbra+.363*shade),.0,.843);
	}
	if(flight.z>.001) {
		vec2 rate=flight.xy/film.zw;
		float drift=clamp(length(flight.xy)*.031,.0,1.);
		vec4 tail=vec4(.0);
		for(int j=1;j<=9;j++){
			vec4 behind=texture(TEXTURE,UV-rate*float(j)/9.);
			tail+=behind*(10.-float(j))/45.;
		}
		// 眼球清楚，掠过的末梢只留一拍以内的方向性残影。
		silhouette=flight.z*clamp(body.a+.291*tail.a*drift*(1.-body.a),.0,1.);
		shell=mix(shell,tail.rgb/max(.081,tail.a),(.489+.469*(1.-body.a))*drift*min(1.,tail.a*3.));
		// 迎风面先截到天光，余光从羽隙向后拖。取实际轮廓，内层羽片与瞳孔保留原来的层次。
		float fore=texture(TEXTURE,UV+rate*.318).a; // 沿瞬时速度向前取样。
		float front=body.a*clamp(1.-fore,.0,1.); // 翼缘迎光的宽度随着掠速变化。
		float after=tail.a*(1.-body.a); // 从羽缘擦过的反光落后于实体。
		float glow=drift*(.579+flight.w*.727); // 收翼段的掠射光。
		shell*=.954+.046*flight.w;
		shell+=glow*(vec3(1.,.817,.593)*front*.373+vec3(1.,.647,.318)*after*.641);
		silhouette=clamp(silhouette+flight.z*glow*after*.249,.0,1.);
		dim=.034*flight.z;
	}
	float alpha = silhouette+dim*(1.-silhouette);
	COLOR = vec4(shell*silhouette/max(.001,alpha),alpha);
}
