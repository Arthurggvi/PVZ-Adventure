// 斜亮的铜尘。以真实三维位置接受遮挡，擦过镜头的颗粒受焦距和快门运动影响。
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, blend_mix, depth_draw_never, cull_disabled;
uniform float hour;
uniform mat4 previous;
uniform vec3 exposure;
varying vec2 point;
varying vec3 light;
varying float glint;
void vertex(){
	// 实例的顶点位于钟井局部空间。第四拍前漂浮的碎屑和分针一同停住。
	vec3 p=INSTANCE_CUSTOM.xyz;
	float seed=INSTANCE_CUSTOM.w;
	float arrest=clamp((hour-2.91)/.974,.0,1.);
	float t=min(2.91,hour)+.974*(arrest-arrest*arrest*arrest*(1.-.5*arrest));
	float wind=1.344*seed+hour*.276;
	p.x+=.23*sin(2.03*t+31.177*seed)+.059*t;
	p.y-=.239*t+.202*sin(t+37.94*seed);
	p.z+=.087*t+.151*cos(3.21*t+9.284*seed);
	vec4 cam=MODELVIEW_MATRIX*vec4(p,1.);
	float gap=max(.1,-cam.z);
	vec4 film=PROJECTION_MATRIX*cam;
	vec4 before=PROJECTION_MATRIX*previous*cam;
	vec2 movement=(before.xy/max(.1,before.w)*exposure.y-film.xy/gap)*.5*VIEWPORT_SIZE;
	float speed=length(movement);
	vec2 u=speed>.0001?movement/speed:vec2(.707,.707);
	vec2 v=vec2(-u.y,u.x);
	float focus=abs(1./gap-1./max(.1,exposure.x));
	float disk=min(17.3,mix(207.,34.,exposure.z)*focus);
	float width=clamp((48.+196.*seed*seed)/gap,1.24,13.6);
	float extent=width+disk;
	float length_x=min(26.,speed*.58);
	vec2 shift=u*(VERTEX.x*(extent+length_x)+length_x)+v*(VERTEX.y*extent);
	film.xy+=shift*(2./VIEWPORT_SIZE)*film.w;
	POSITION=film;
	point=VERTEX.xy;
	float ray=smoothstep(.26,.963,cos(p.z*.173+p.x*.563+p.y*.207));
	float gold=smoothstep(.796,.996,sin(26.936*seed+2.88*t));
	float blaze=smoothstep(3.925,4.293,hour);
	float shade=smoothstep(2.432,3.461,hour)*(1.-blaze);
	float lightstep=.44+.56*smoothstep(.016,.788,cos(p.x*.43-p.y*.38+1.875*t));
	light=mix(vec3(.789,.742,.652),vec3(1.,.838,.579),gold)+vec3(.316,.239,.146)*blaze;
	glint=(.21+.46*gold+.306*ray)*(.71+.48*ray)*lightstep;
	glint*=smoothstep(1.,5.1,gap)*(1.-smoothstep(64.,164.,gap))*(1.-.819*shade);
	glint*=width/(extent+length_x*.49);
	glint*=.836+.136*sin(wind+21.53*seed);
}
void fragment(){
	float r=dot(point,point);
	float h=exp(-r*5.277)+.068*exp(-abs(r-.669)*11.);
	ALBEDO=light;
	ALPHA=h*glint*(1.-smoothstep(.763,.99,r));
}
