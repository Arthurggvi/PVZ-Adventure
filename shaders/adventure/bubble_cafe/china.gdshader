// 巨锚皮肤的白瓷高光与沉没水线。用世界高度截面遮挡瓷壶，壶口和手柄随实际姿态没入。
shader_type canvas_item;
render_mode unshaded;
// 落点世界高度、距触地秒数，负值表示还在下坠。
uniform float surface_y;
uniform float contact_time = -0.78;
varying vec2 world; // 壶身像素的世界坐标。

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,0.0,1.0)).xy;
}

void fragment() {
	vec4 paint = COLOR; // 原画的透明边缘与调色。
	float t = contact_time; // 沉没从着地帧开始。
	float lip = world.y - surface_y - 4.0*sin(world.x*0.08+t*9.0) - 2.2*sin(world.x*0.18-t*7.0); // 两列不同波长的水纹。
	float wet = smoothstep(-16.0,0.0,lip)*step(0.0,t); // 反射只留在壶底。
	float gleam = exp(-abs(UV.x+0.46*UV.y-0.96*t-0.21)*59.0); // 弧形釉面掠过一线亮斑。
	paint.rgb += vec3(1.0,0.78,0.31)*(0.32*gleam + 0.48*wet);
	paint.rgb += vec3(0.25,0.155,0.083)*(1.0-smoothstep(0.0,0.18,abs(t))); // 接触帧的金色闪光。
	paint.a *= 1.0 - smoothstep(-1.0,2.0,lip)*step(0.0,t);
	COLOR = paint;
}
