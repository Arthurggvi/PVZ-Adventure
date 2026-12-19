// 落槽物理火屑和热气，原点在接料盘。重力与侧向浮力分开算。
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform float seconds;
uniform float seed_value;
uniform float pour;
varying float opacity;
varying vec3 tint;
varying float vapour;

float randf(float x) {
	x = fract(.1079*x);
	return fract(x*(x+17.87)*(x+77.35));
}

void vertex() {
	float k = float(INSTANCE_ID);
	float i = k + seed_value + 2.45;
	float phase = randf(i*.733+.228);
	vapour = step(91.,k);
	float life = mix(.472+.168*phase,1.462,vapour);
	float t = fract(seconds/life+randf(i*3.421));
	float a = i*2.399963+floor(seconds/life+randf(i*3.421))*4.07;
	float dt = t*life;
	vec3 ray = vec3(cos(a),.0,sin(a));
	vec3 pos = ray*(.31+dt*(1.58+1.43*randf(k+.1)));
	float speed = 2.81+4.164*randf(i);
	pos.y = .057+dt*(speed-dt*10.18);
	float age = (1.-smoothstep(.25,.92,t))*smoothstep(.0,.107,pos.y);
	float size = .034+.061*randf(i*2.01);
	vec3 smoke = ray*(.518+.329*t)+vec3(.422*sin(t*6.41+seconds*.72),3.11*t,.0);
	vec3 where = mix(pos,smoke,vapour);
	vec3 p = (MODELVIEW_MATRIX*vec4(where,1.)).xyz;
	vec2 vel = (MODELVIEW_MATRIX*vec4(ray*2.4+vec3(.0,speed-20.36*dt,.0),.0)).xy;
	vec2 dir = normalize(vel+vec2(.0001,.01));
	vec2 off = VERTEX.xy;
	vec2 spark = off.x*dir*(.083+.022*length(vel))+off.y*vec2(-dir.y,dir.x)*size;
	p.xy += mix(spark,off*(.892+t*2.271),vapour);
	opacity = pour*mix(age,.197*sin(PI*t)*(1.-t),vapour);
	tint = mix(mix(vec3(1.,.29,.049),vec3(1.,.947,.578),randf(i*.918)),vec3(1.,.477,.147),vapour);
	POSITION = PROJECTION_MATRIX*vec4(p,1.);
}

void fragment() {
	vec2 uv = (UV-.5)*2.;
	float falloff = max(.0,1.-dot(uv,uv));
	ALBEDO = tint;
	ALPHA = opacity*mix(falloff,falloff*falloff,vapour);
}
