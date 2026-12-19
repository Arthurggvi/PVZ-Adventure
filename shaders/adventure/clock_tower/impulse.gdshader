// 止逆齿击到铜质托盘的弹道。纵向受恒定重力，金屑在触底后熄灭。
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform float age;
varying float light;
varying vec3 tint;

float rnd(float p) {
	p = fract(p*.1031);
	p *= p+33.33;
	return fract(p*(p+p));
}
void vertex() {
	float i = float(INSTANCE_ID)+.27;
	float a = i*2.399963;
	vec3 radial = vec3(cos(a),.0,sin(a));
	float speed = 1.39+5.013*rnd(i*1.512);
	float up = 1.12+5.891*rnd(i+.1813);
	float t = max(.0,age-.038*rnd(i+3.57));
	vec3 pos = radial*(.708+speed*t);
	pos.y += (up-14.81*t)*t;
	vec3 p = (MODELVIEW_MATRIX*vec4(pos,1.)).xyz;
	vec2 vel = (MODELVIEW_MATRIX*vec4(radial*speed+vec3(.0,up-29.62*t,.0),.0)).xy;
	vec2 dir = normalize(vel+vec2(.001,.0));
	vec2 uv = VERTEX.xy;
	light = (1.-smoothstep(.09,.524,t))*smoothstep(-.18,.0,pos.y);
	tint = mix(vec3(1.,.26,.043),vec3(1.,.946,.539),rnd(i*2.376));
	p.xy += uv.x*dir*(.107+.048*length(vel))+uv.y*vec2(-dir.y,dir.x)*.097;
	POSITION = PROJECTION_MATRIX*vec4(p,1.);
}
void fragment() {
	vec2 q = (UV-.5)*2.;
	ALBEDO = tint;
	ALPHA = light*max(.0,1.-dot(q,q))*.96;
}
