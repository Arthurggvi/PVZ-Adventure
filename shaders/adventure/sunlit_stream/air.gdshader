// 水下气泡。在同一片水草间以不同速度升起，保留弧形全反射与下缘的针尖亮点。
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, fog_disabled, shadows_disabled;
uniform float seconds; // 漂流时钟。
uniform float start; // 潜水时钟原点。
uniform sampler2D grove : filter_linear, repeat_disable; // 头顶的林冠。
varying float distance_to_surface; // 水线附近收掉小泡。
varying float kind; // 小于一半是悬浮微粒。

void vertex() {
	float t = seconds-start; // 沿当地水深循环上升。
	float seed = INSTANCE_CUSTOM.x; // 一次性的初始高度。
	float speed = INSTANCE_CUSTOM.y; // 米每秒。
	float radius = INSTANCE_CUSTOM.z; // 当前半径。
	kind = INSTANCE_CUSTOM.w;
	float height = fract(seed+t*speed); // 归一化水深。
	distance_to_surface = min(height,1.-height);
	vec3 anchor = MODEL_MATRIX[3].xyz; // 溪底位置。
	anchor.y += height*.79;
	anchor.x += t*.061+.027*sin(t*3.+17.*seed);
	anchor.z += .021*cos(t*2.3+seed*5.);
	VERTEX = VERTEX*radius*vec3(1.,.88,1.)+anchor-MODEL_MATRIX[3].xyz;
}

void fragment() {
	float edge=1.-abs(dot(normalize(NORMAL),VIEW)); // 气水交界处出现的亮轮廓。
	float rim=smoothstep(.237,.72,edge); // 临界角以外更亮。
	vec3 normal=normalize(NORMAL)*sign(dot(NORMAL,VIEW)); // 气泡最接近镜头的表面。
	float spark=pow(max(dot(normal,normalize(vec3(-.48,.53,.64))),.0),72.); // 能看见的透光点。
	vec3 sky=texture(grove,vec2(.5)+NORMAL.xy*.45).rgb; // 内部的反向倒影。
	vec3 color=mix(vec3(.076,.192,.20),vec3(.57,.88,.92),rim)+spark*1.7+sky*.19; // 气泡中心透光，边缘偏青。
	ALBEDO = mix(vec3(.77,.991,.82),color,step(.5,kind));
	float wet = 1.-smoothstep(-.089,.025,CAMERA_POSITION_WORLD.y); // 镜片入水以后才能正面看见透明的气泡。
	ALPHA = wet*(kind<.5 ? .24 : min(.95,.043+rim*.37+spark))*smoothstep(.0,.115,distance_to_surface);
}
