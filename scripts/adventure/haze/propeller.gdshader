// 螺旋桨真实旋转。薄圆面补快门时长里经过同一点的残影，外梢为断续的磨损黄漆。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;
uniform float clock;
varying flat float engine;

void vertex(){
	engine=INSTANCE_CUSTOM.r;
}

void fragment(){
	vec2 q=UV*2.-1.;
	float r=length(q);
	float t=clock*(49.3+engine*2.27)+engine*7.5+(engine>2.?1.:-1.)*mod(engine-1.,2.)*.832;
	float phi=fract((atan(-q.y,q.x)-t+r*.084)*.4774648+.5)-.5;
	float trail=smoothstep(-.5,-.062,phi)*(1.-smoothstep(-.033,.14,phi));
	float tips=smoothstep(.918,.94,r);
	ALBEDO=mix(vec3(.113,.17,.204),vec3(.372,.319,.197),tips);
	ALPHA=(1.-smoothstep(.978,1.,r))*smoothstep(.16,.3,r)*(.036+.28*trail)*(1.28-.41*r);
}
