// 拱顶云海。R 存照度，GB 是光轴上密度的一阶矩与标准差，A 是整条视线的消光。
// 低分辨率只求一次体积；焦内机件按全分辨率深度决定自己前面实际有多少云。
vec4 vault_mist(vec4 field,float height,float tick){
	float width=max(.043,field.b*.36);
	float z=(height+7.)/16.;
	float portion=1.-smoothstep(field.g-1.81*width,field.g+1.81*width,z);
	float opacity=1.-pow(max(.003,1.-field.a),portion);
	float midnight=smoothstep(2.873,3.733,tick)*(1.-smoothstep(3.94,4.31,tick));
	float shine=smoothstep(3.967,4.381,tick);
	float scale=smoothstep(1.29,2.917,tick)*(1.-smoothstep(4.886,5.747,tick));
	vec3 umbra=mix(vec3(.203,.22,.302),vec3(.396,.342,.409),field.g);
	vec3 silver=mix(vec3(1.07,1.046,1.059),vec3(1.183,1.109,1.046),shine);
	vec3 vapor=mix(umbra,silver,field.r);
	vapor*=1.-.171*midnight;
	return vec4(vapor,opacity*scale*(.841+.152*shine));
}
