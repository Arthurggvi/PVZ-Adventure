// 复用真实暖光的扰动与衰减公式；此处只做昼间彩色表现，不产生额外光场视口。
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
uniform float battle_time = 0.0;
varying flat vec4 stamp;
varying flat vec4 tint;
void vertex() {
	stamp = INSTANCE_CUSTOM;
	tint = COLOR;
}
void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * 1.09;
	float r = length(p);
	float seed = stamp.r * TAU;
	float ripple = sin(dot(p, vec2(4.6,7.0)) + seed) * sin(dot(p,vec2(7.1,-3.3)) - seed);
	float edge = 1.0 + (0.053 * ripple - 0.034) * smoothstep(0.26,0.77,r);
	float d = r / edge;
	float coverage = exp2(-3.8*d*d)*(1.0-smoothstep(0.25,1.0,d))*(1.0-(0.14-0.10*ripple)*smoothstep(0.15,0.73,r));
	// 只在实际光照阈值内提亮边缘，避免硬圆盘和伪造范围。
	float fringe = smoothstep(0.0039215686,0.065,coverage);
	float breath = 0.92 + 0.08*sin(battle_time*2.0 + seed);
	float glint = 0.94 + 0.06*sin(9.0*p.x + 12.0*p.y + battle_time*0.8 + seed);
	float alpha = tint.a * fringe * (0.12 + 0.43*sqrt(max(0.0,coverage))) * breath * glint;
	alpha *= 0.75 + 0.25 * stamp.g;
	// 转职光的中心在各自色系里泛白，边缘继续使用原来的透明衰减。
	vec3 center_tint = mix(vec3(1.0,0.98,0.78),mix(tint.rgb,vec3(1.0),0.70),stamp.b);
	vec3 color = mix(tint.rgb,center_tint,pow(max(0.0,coverage),1.8)*0.62);
	COLOR = vec4(color*alpha,alpha);
}
