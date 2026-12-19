// 一次触敌激起的奶泡折射环。仅在窄环范围读取共享战场快照，保留敌人轮廓。
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// 来自原震颤宿主的屏幕快照。
uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear;
// 满半径世界尺寸、画布余量、战斗时钟、真实波前、消退进度、强度与位置相位。
uniform vec2 half_extent;
uniform float surface_margin;
uniform float clock_seconds;
uniform float front_radius;
uniform float fade_progress;
uniform float intensity;
uniform float phase;

void fragment() {
	vec2 p = (UV*2.0-1.0)*surface_margin; // 椭圆坐标。
	float r = length(p); // 归一化距离。
	float offset = r-front_radius-fade_progress*0.14; // 到有效折射面的有符号距离。
	if (offset > 0.062 || offset < -0.18 || r < 0.004) {
		discard;
	}
	vec2 direction = normalize(p/half_extent); // 世界坐标下的椭圆法线。
	float theta = atan(p.y,p.x); // 环上方位。
	float t = phase + clock_seconds*4.2; // 纹样旋转相位。
	float petal = 0.5+0.5*cos(12.0*theta+t); // 十二瓣奶泡。
	float lace = abs(offset+0.066+0.067*petal); // 在外圈内侧浮起的贝壳花纹。
	float rim = exp(-abs(offset)*132.0); // 白色波峰。
	float silk = exp(-lace*144.0)*(0.4+0.6*petal); // 断续的第二道釉线。
	float bead = pow(max(0.0,sin(36.0*theta-t)),8.0)*exp(-abs(offset+0.037)*88.0); // 珍珠刻点。
	float lens = exp(-abs(offset)*30.0); // 水膜折射厚度。
	float fade = intensity*(1.0-smoothstep(0.0,1.0,fade_progress))*(1.0-0.39*front_radius); // 同帧多圈时只保留浅色高光。
	vec2 shift = direction*SCREEN_PIXEL_SIZE*(6.0*lens*sin(offset*72.0)); // 向法线两侧折光。
	vec3 under = texture(scene_color, SCREEN_UV+shift).rgb; // 限定在原水圈读屏区域。
	vec3 glint = vec3(1.0,0.85,0.46)*(rim*1.3+bead*0.78) + vec3(0.38,0.95,0.94)*silk*0.89; // 金边和青瓷反光。
	float alpha = fade * min(0.79,lens*0.74+silk*0.32); // 窄带保留景物。
	COLOR = vec4(under*alpha+glint*fade,alpha);
}
