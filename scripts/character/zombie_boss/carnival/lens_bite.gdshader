// 扑向镜片的特写。在掌心周围加凸透视、洋红色差和反光，边界始终取透明。
shader_type canvas_item;
render_mode unshaded;

// 0 为切入预备，1 为手触镜片。
uniform float touch : hint_range(0.0, 1.0) = 0.0;
// 扑到镜头的短时间闪光，只打一拍。
uniform float shock : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 ratio = vec2(1.78,1.0); // 原画宽高校正。
	vec2 glove = vec2(0.7,0.494); // 透镜轴在黑手套上。
	vec2 p = (UV-glove)*ratio; // 相对触点的单位高度。
	float r = length(p); // 贴近手指的径向距离。
	float lens = 1.0-smoothstep(0.08,0.64,r); // 远离手套的头发不跟着放大。
	vec2 coord = glove + p*(1.0-touch*0.26*lens)/ratio; // 鱼眼成像。
	vec2 split = p*(0.008*touch+0.012*shock)/ratio; // 玻璃边缘重影。
	vec4 face = texture(TEXTURE,coord); // 真实轮廓取中央曝光。
	face.r = texture(TEXTURE,coord+split).r;
	face.b = texture(TEXTURE,coord-split).b;
	float glint = smoothstep(0.34,0.4,r)*(1.0-smoothstep(0.4,0.46,r)); // 镜筒上的一圈高光。
	face.rgb += vec3(1.0,0.64,0.38)*(glint*0.35+0.16)*shock;
	COLOR = face;
}
