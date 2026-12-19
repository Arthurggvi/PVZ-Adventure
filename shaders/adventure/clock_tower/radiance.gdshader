// 仅对高亮部分扩散，轴向双线性抽样。不反馈到物件本身。
shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D source : filter_linear, repeat_disable;
uniform sampler2D carriage : filter_linear, repeat_disable;
uniform vec2 step_uv;
uniform bool extract;
uniform bool empty;
vec3 tap(vec2 p) {
	vec3 c = texture(source,p).rgb;
	if (extract) {
		if (!empty) {
			vec4 d = texture(carriage,p);
			c = c*(1.-d.a)+d.rgb;
		}
		float h = max(max(c.r,c.g),c.b);
		c *= smoothstep(.58,1.,h) * (.32+.72*dot(c,vec3(.299,.587,.114)));
	}
	return c;
}
void fragment() {
	vec3 sum = tap(UV)*.227027;
	sum += .316216*(tap(UV+step_uv*1.384615)+tap(UV-step_uv*1.384615));
	sum += .070270*(tap(UV+step_uv*3.230769)+tap(UV-step_uv*3.230769));
	COLOR = vec4(sum,1.);
}
