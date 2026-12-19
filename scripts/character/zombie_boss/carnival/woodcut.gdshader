// 上层实景的冲印。整栋剧场沿低音挤一下，在间奏变成三色木刻；不采棋盘屏幕。
shader_type canvas_item;
render_mode unshaded;

uniform vec3 carousel; // 三个节目由同一个失控按钮切换灯色。
uniform vec4 press; // 木刻强度、强拍、静场、砸下来的话筒。

void fragment() {
	vec2 lens = (UV-vec2(0.5,0.197))*vec2(2.0,1.125); // 镜头中心是两屏之间的空台。
	float r = dot(lens,lens); // 镜片半径平方。
	float bend = (0.015+0.053*press.y+0.062*press.w)*max(0.0,1.0-r); // 冲击时的短焦鼓胀。
	vec2 uv = UV-bend*lens*vec2(0.5,0.88889); // 贴边和片外不做偏移。
	vec3 stock = texture(TEXTURE,uv).rgb; // 两台镜柜和投影先在实景里曝光。
	float vignette = smoothstep(0.34,1.06,r); // 边角留黑以免亮点争抢视线。
	vec3 rich = max(vec3(0.0),stock*vec3(1.16,1.034,1.064)-vec3(0.018,0.018,0.018)); // 胶片底色。
	float luma = dot(stock,vec3(0.336,0.543,0.121)); // 留住原画白发和黑发的交界。
	vec3 ink = mix(vec3(0.025,0.008,0.049),vec3(0.93,0.025,0.12),smoothstep(0.206,0.247,luma)); // 第一套朱版。
	ink = mix(ink,vec3(1.0,0.91,0.74),smoothstep(0.49,0.538,luma)); // 第二套印版露出纸色。
	vec3 color = mix(rich,ink,press.x*0.93); // 背投的放映光也一起变色。
	vec3 silver = mix(vec3(0.026,0.031,0.118),vec3(0.06,0.58,0.87),smoothstep(0.104,0.36,luma)); // 冰雹时保留高光的冷色蓝本。
	silver = mix(silver,vec3(0.921,0.996,1.0),smoothstep(0.347,0.697,luma));
	color = mix(color,silver,0.71*carousel.y);
	color += vec3(0.072,0.47,0.021)*luma*carousel.z;
	color *= (1.0-0.61*vignette)*(1.0-0.29*press.z+0.087*press.y);
	COLOR = vec4(color,1.0);
}
