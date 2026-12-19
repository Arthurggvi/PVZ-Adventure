// 共享正交视口的实时投影。轮廓只取一根墨线宽，不把透明区当作发白的湿边。
shader_type canvas_item;
render_mode unshaded;
uniform vec4 sky_light;
uniform vec3 blaze;
varying vec4 tint;
void vertex(){
	tint=COLOR;
}
void fragment(){
	vec2 uv=UV;
	vec2 px=max(TEXTURE_PIXEL_SIZE,vec2(length(dFdx(uv)),length(dFdy(uv))))*.83;
	vec4 small=texture(TEXTURE,uv);
	vec4 l=texture(TEXTURE,uv-vec2(px.x,.0));
	vec4 r=texture(TEXTURE,uv+vec2(px.x,.0));
	vec4 u=texture(TEXTURE,uv-vec2(.0,px.y));
	vec4 d=texture(TEXTURE,uv+vec2(.0,px.y));
	float border=max(max(l.a,r.a),max(u.a,d.a));
	float alpha=max(small.a,border*.84);
	if(alpha<.018)discard;
	vec3 avg=(l.rgb+r.rgb+u.rgb+d.rgb)*.25;
	vec3 lit=mix(small.rgb,small.rgb+(small.rgb-avg)*.51,smoothstep(.45,1.,small.a));
	vec2 screen=SCREEN_UV*vec2(1066.,600.);
	vec2 delta=blaze.xy-screen;
	float heat=min(1.26,blaze.z/(1.+dot(delta,delta)*.000163));
	vec2 incident=normalize(delta+vec2(.01,.02));
	vec2 ray=normalize(sky_light.xy-screen);
	vec4 shadow=texture(TEXTURE,uv+px*ray*1.31);
	vec4 fire=texture(TEXTURE,uv+px*incident*1.95);
	float key=sky_light.z;
	float lum=dot(lit,vec3(.278,.614,.108));
	lit*=mix(vec3(1.,.972,.934),vec3(.97,1.04,1.05),key);
	lit+=vec3(.48,.682,.821)*((1.-shadow.a)*.146+.231*lum)*(.26+key);
	lit+=vec3(1.,.29,.071)*((1.-fire.a)*.64+.58*lum)*heat;
	lit+=vec3(.31,.093,.026)*sky_light.w*lum;
	lit=mix(vec3(.018,.014,.01),lit,smoothstep(.11,.91,small.a));
	COLOR=vec4(lit*tint.rgb,alpha*tint.a);
}
