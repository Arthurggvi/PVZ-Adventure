// 微尘与炉火共用一个深度测试的相机朝向面。沿井筒按世界高度回卷，纯函数便于暂停和拖动。
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform float beat;
uniform float altitude;
uniform float heat;
uniform float dusk;
uniform float zenith;
uniform bool furnace;
varying vec3 tint;
varying float star;
varying float trail;

float rnd(float x) {
	float p = fract(x*.1031);
	p *= p+33.33;
	return fract(p*(p+p));
}

void vertex() {
	float id = float(INSTANCE_ID)+13.2;
	float s = rnd(id*1.795);
	float u = rnd(id*.4762);
	float v = rnd(id+364.5);
	float w = rnd(id+.662);
	float k = rnd(id+431.2);
	float phi = u*6.283185;
	vec3 center;
	float radius;
	float pulse = pow(1.-fract(beat),6.);
	if (furnace) {
		// 随热气从炉口卷起的弧线，粒子离开炉口后缩小。
		float progress = fract(beat*(.244+.347*s)+v);
		float spread = (.19+progress*.61)*8.4;
		float arc = progress*2.38+s*3.;
		float a = phi + sin(progress*4.+v*6.)*.82;
		center = vec3(cos(a)*spread,2.76+progress*(15.+s*17.),sin(a)*spread);
		center.x += cos(arc)*2.8;
		center.z += 2.18;
		star = 0.;
		trail = .34+s*s;
		radius = (.118+.217*k)*(1.-.61*progress);
		tint = mix(vec3(1.,.194,.017),vec3(1.,.81,.28),w);
		tint *= smoothstep(.0,.13,progress)*(1.-smoothstep(.67,1.,progress))*(1.+pulse*.419);
	} else {
		// 近端大光斑、远端四芒和无规则微点，离开可见区后再接入。
		float depth = 11.+w*49.;
		float drift = .261+.677*s;
		center = vec3((u-.5)*depth*1.967,mod(v*92.-altitude-beat*drift+56.,92.)-56.,-depth);
		center.x += sin(beat*.59+phi*31.)*1.99;
		center.y += cos(beat*.38+v*17.)*.776;
		float flash = pow(.5+.499*sin(phi*8.471+beat*(2.109+v)),5.);
		star = smoothstep(.78,.93,s);
		trail = 0.;
		radius = (.056+.246*k*k)*(1.+star*.54);
		tint = mix(vec3(.247,.817,1.),vec3(1.,.692,.281),step(.55,rnd(id+17.3)));
		tint = mix(tint,vec3(1.,.456,.148),heat);
		tint = mix(tint,vec3(.913,.545,1.),dusk*.792);
		tint = mix(tint,vec3(1.,.819,.399),zenith*.69);
		tint *= (.31+flash*1.21+.181*pulse) * (.39+.73*star+.33*k);
		tint *= smoothstep(-54.,-36.,center.y)*(1.-smoothstep(22.,34.,center.y));
	}
	vec3 view = (MODELVIEW_MATRIX*vec4(center,1.)).xyz;
	vec2 rect = VERTEX.xy*radius;
	rect.y *= 1.+1.96*trail;
	rect.x += rect.y*trail*.173*sin(phi);
	POSITION = PROJECTION_MATRIX * vec4(view+vec3(rect,0.),1.);
}

void fragment() {
	vec2 p = abs(UV-.5)*2.;
	float d = dot(p,p);
	float core = exp(-d*19.);
	float haze = .228*exp(-d*4.8);
	float crosshair = (.416*exp(-p.x*39.)+.287*exp(-p.y*31.))*pow(max(1.-d,0.),2.);
	ALBEDO = tint;
	ALPHA = clamp(core+haze+star*crosshair,0.,1.);
}
