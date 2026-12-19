// 露珠表面的反射和内部反转的树影分别采样。近摄主珠脱离叶尖时，上部会收成一段短颈。
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D grove : source_color, filter_linear, repeat_disable; // 同一水面的倒影。
uniform float luminance; // 树隙照度。
uniform float neck; // 主珠上方拉丝程度，普通小水珠为零。
uniform float macro; // 主珠的折射需要保留叶片透来的黄色。

void vertex() {
	float tip = smoothstep(.0,.061,VERTEX.y)*neck; // 仅拉长上端。
	VERTEX.xz *= 1.-tip*.69;
	VERTEX.y += tip*.022;
}

void fragment() {
	vec3 n=normalize(NORMAL); // 相机空间曲面。
	n*=sign(dot(n,VIEW));
	float glass=clamp(dot(n,VIEW),0.,1.); // 入射角。
	vec2 uv=vec2(.5,.5)+n.xy*vec2(-.421,.44); // 光学球中反转的树线。
	vec3 transmit=texture(grove,uv).rgb; // 透过水珠的颠倒环境色。
	vec3 refract_color=transmit*vec3(.67,.83,.78)+vec3(.035,.129,.127); // 透射环境。
	refract_color=mix(refract_color,vec3(.436,.669,.104),macro*smoothstep(.38,.85,n.y)*.62);
	vec3 reflect_color=texture(grove,vec2(.51,.45)+n.xy*vec2(.47,-.431)).rgb; // 外缘天空。
	float fresnel=pow(1.-glass,2.75); // 边缘的折射暗带。
	vec3 body=mix(refract_color*(.59+.48*glass),reflect_color*1.13+vec3(.2,.27,.31),fresnel); // 水珠中心透射多，边缘以反射为主。
	float peak=pow(max(dot(n,normalize(vec3(-.397,.541,.722))),.0),132.); // 集中的光斑。
	float small=pow(max(dot(n,normalize(vec3(-.579,.324,.746))),.0),428.); // 相邻的碎光。
	float arc=pow(max(dot(n,normalize(vec3(.39,-.79,.51))),.0),16.)*exp(-38.*(glass-.43)*(glass-.43)); // 下缘反向聚焦。
	body+=vec3(.94,1.,1.)*(peak*3.6+small*1.88+arc*1.42)*luminance;
	ALBEDO=body;
}
