// 牙琴上方只有一双眼。两颗虹膜沿台上演员所在方向瞟动，眼线与发丝固定在墨版。
shader_type canvas_item;
render_mode unshaded;

// 剧中小人沿键盘的位置、琴键的冲量、合眼幅度和咬住时的推近量。
uniform vec4 gaze;
// 虹膜中心以外的发梢和上睫毛都用这幅定稿。
uniform sampler2D eyes : source_color, filter_linear_mipmap, repeat_disable;

void fragment(){
	// 屏幕上沿的宽片。预留上下遮幅，不让投影跟琴身一起俯仰。
	vec2 film = (UV - vec2(0.5, 0.287)) * vec2(0.925,1.245) / (1.0+gaze.w*0.28);
	film += vec2(0.5,0.542+gaze.y*0.006);
	// 左右虹膜原点。只在虹膜内的色片做二次采样，露白部分由同版上的纸色填补。
	float half_screen = step(0.5,film.x);
	vec2 pin = vec2(mix(0.2625,0.739,half_screen),0.543);
	vec2 local = (film-pin)*vec2(1.0,811.0/1939.0);
	float inner = (1.0-2.0*half_screen)*local.x;
	vec3 ink = texture(eyes,film).rgb;
	// 两条睑缘在底片上的四次曲线，局部单位为原画像素。换瞳时连旧的黑色菱形一起擦净。
	float x = inner*1939.0/220.0;
	float y = film.y*811.0;
	float high = 313.6+x*(25.16+x*(69.62+x*(15.4+0.165*x)));
	float low = 596.2+x*(-7.60+x*(-47.66+x*(28.14-1.33*x)));
	float edge = 1.0-smoothstep(1.11,1.19,abs(x));
	float open = min(smoothstep(high-1.0,high+1.0,y),1.0-smoothstep(low-1.0,low+1.0,y))*edge;
	// 眼球独立转动。保留中心原画，在睑缘背后补足被裁掉的深红圆环。
	vec2 q = (local*1939.0 - vec2(55.0*gaze.x,28.0+6.0*gaze.y))/(0.967+0.038*gaze.y);
	float radius = length(q);
	vec2 p = pin+q/vec2(1939.0,811.0);
	vec3 eye = texture(eyes,p).rgb;
	float arc = atan(q.y,q.x+0.00001);
	float points = smoothstep(137.0,142.0,radius+4.6*cos(arc*32.0));
	vec3 border = mix(vec3(0.93,0.01,0.249),vec3(0.087,0.0,0.062),points);
	float rim = (smoothstep(153.0,155.0,radius)-smoothstep(168.0,170.0,radius));
	border = mix(border,vec3(0.77,0.016,0.167),rim);
	eye = mix(eye,border,smoothstep(114.0,126.0,radius));
	eye = mix(eye,vec3(1.0,0.89,0.788),smoothstep(180.0,182.0,radius));
	ink = mix(ink,eye,open);
	// 闭合时上睑先落，眼尾仍保留一瞬，眼神光在重开前熄灭。
	float base = step(0.296,film.y)*step(film.y,0.761);
	float arch = local.y-3.6*inner*inner;
	float blink = smoothstep(0.13,0.14,arch+0.266*gaze.z);
	ink *= 1.0-base*max(blink,smoothstep(0.86,0.987,gaze.z));
	float vignette = 1.0-smoothstep(0.876,1.03,film.y);
	COLOR = vec4(ink*vignette,1.0);
}
