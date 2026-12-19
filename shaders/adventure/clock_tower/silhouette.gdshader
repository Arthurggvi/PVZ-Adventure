// 二维角色在三维托盘上的接触投影，采样机台覆盖率，避免在井筒内悬空。
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D deck : filter_linear, repeat_disable;
uniform vec2 canvas_size;
uniform vec2 canvas_offset;
varying vec2 point;
varying float opacity;

void vertex() {
	point = ((MODEL_MATRIX * vec4(VERTEX,0.,1.)).xy-canvas_offset)/canvas_size;
	opacity = INSTANCE_CUSTOM.r;
}

void fragment() {
	vec2 p = (UV-.5)*2.;
	float base = pow(max(0.,1.-dot(p,p)),1.86);
	vec2 spread = (p-vec2(-.388,0.))*vec2(2.1,1.49);
	float penumbra = exp(-dot(spread,spread)*1.83);
	float mask = texture(deck,point).a;
	COLOR = vec4(.017,.021,.071,(base*.68+penumbra*.46)*opacity*mask);
}
