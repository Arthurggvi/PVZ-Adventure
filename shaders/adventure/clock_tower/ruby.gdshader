// 光阑前的散射光晕，光芒以场景实际深度裁切。复眼合拢后完全熄灭。
shader_type spatial;
render_mode unshaded, blend_add, fog_disabled, cull_disabled, depth_draw_never, shadows_disabled;
uniform float exposure;
void vertex(){
	vec4 center = MODELVIEW_MATRIX[3];
	center.xy += VERTEX.xy*length(MODELVIEW_MATRIX[0].xyz);
	center.z += .131;
	POSITION = PROJECTION_MATRIX*center;
}
void fragment(){
	vec2 q = UV*2.-1.;
	float r = length(q);
	float hot = exp2(-499.*r*r);
	float fringe = exp2(-25.*r*r)+.486*exp2(-7.752*r*r);
	float diffract = exp2(-93.*abs(q.y-.043*q.x)-4.8*abs(q.x));
	float cross_ray = exp2(-64.*abs(q.x+.239*q.y)-14.72*abs(q.y));
	float alpha = 1.-smoothstep(.744,.986,r);
	vec3 flare = vec3(1.751,.859,.457)*hot+vec3(.946,.063,.034)*(diffract+.242*cross_ray);
	float opacity = min(1.,fringe+hot+diffract+.242*cross_ray);
	ALBEDO = (vec3(.671,.017,.028)*sqrt(fringe)+flare)*exposure;
	ALPHA = alpha*sqrt(opacity);
}
