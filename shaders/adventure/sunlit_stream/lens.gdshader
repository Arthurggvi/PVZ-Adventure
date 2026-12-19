// 显示端微距镜头；焦点照常解析，离焦区域才使用圆形光圈与高光加权。
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D bloom : filter_linear, repeat_disable; // 像面上稀疏亮源。
uniform sampler2D foliage : filter_linear, repeat_disable; // 实际拍摄的前景树枝和离焦覆盖率。
uniform sampler2D blurred : filter_linear, repeat_disable; // 较大光圈来自缩小画幅。
uniform float focus = .54; // 焦线在取景框内的纵向位置。
uniform float aperture; // 片头近摄时张开。
uniform float fade; // 逆光离场。
uniform float submerge; // 沉入水下的退场。
uniform float underwater; // 镜头玻璃的入水界面。
uniform vec4 weather; // 夕光离场保留蓝紫色调。
uniform float seconds; // 只在离场水幕使用。

void fragment() {
	vec2 p=UV; // 像面坐标。
	float submerged = .0; // 入水像素所处的透射介质。
	float crossing = .0; // 半浸镜头附近的弯月带。
	if (underwater>.0 || submerge>.0) {
		float line = 1.26-underwater*1.52+.067*sin(p.x*13.1+seconds*3.7)+.021*cos(p.x*31.-seconds*4.6); // 机身跨过水线。
		submerged = smoothstep(line-.07,line+.042,p.y);
		crossing = exp(-25.*abs(line-p.y));
		p.y += (submerge*.011+submerged*.00186)*sin(24.*p.x+seconds*4.)+.052*crossing;
	}
	float zone = abs(p.y-focus); // 距离焦平面。
	float coc = smoothstep(.128-.08*aperture,.545,zone)*(.006+.013*aperture); // 相对画幅高度的光圈半径。
	coc += .005*smoothstep(.33,.51,abs(p.x-.5))*smoothstep(.21,.55,zone);
	coc += .017*max(max(submerge,fade),crossing);
	vec3 color = texture(TEXTURE,p).rgb; // 正焦的实景完整保留。
	float out_of_focus = smoothstep(.00024,.0036,coc)*(1.-.79*submerged*(1.-submerge)*(1.-crossing)); // 重叠区使用连续景深。
	if (out_of_focus>.0) { // 焦平面内的清晰区域无需读取散焦缓冲。
		color = mix(color,textureLod(blurred,p,.0).rgb,out_of_focus);
	}
	vec3 mist = texture(bloom,p).rgb; // 柔和的辉光核心。
	// 让晕光进入暗像素；连续的白花和信纸保留原来的层次。
	color+=mist*(1.-smoothstep(vec3(.26),vec3(.95),color)*.94);
	vec4 branch = texture(foliage,p); // 只对前景进行景深扩散，被遮住的水面仍然完整。
	color = color*(1.-branch.a)+branch.rgb+mist*.177*branch.a;
	color = (color-vec3(.28,.34,.35))*vec3(1.036,1.029,1.051)+vec3(.279,.34,.35);
	color *= 1.025-.20*dot(p-.5,p-.5);
	if (underwater>.0 || submerge>.0) { // 水上镜头不需要水下光柱和出水轮廓。
		color = mix(color,color*vec3(.662,.946,1.)+vec3(.021,.104,.124)*(1.-p.y),submerged);
		if (submerged>.0) {
			float shaft = p.x+.348*p.y; // 太阳方向的投影。
			float mask = .51+.23*cos(shaft*20.+.38*seconds)+.26*sin(shaft*39.1-.48*seconds); // 透过叶隙的光柱。
			color += vec3(.56,.94,.84)*(.022+.176*mask*mask)*submerged*pow(max(.0,1.-p.y),1.51);
		}
		color += crossing*vec3(.194,.286,.276);
		color = mix(color,vec3(.012,.055,.083),submerge);
	}
	if (fade!=.0) { // 保留结算全幅渐变，平时不算光束距离。
		float beam = 1.-smoothstep(.0,1.12,length(p-vec2(.194,.18))); // 沿斜射阳光渐白。
		vec3 veil = mix(vec3(1.,.997,.924),vec3(.369,.52,.771),weather.y); // 晚间跟随暮光穿过花瓣。
		color = mix(color,veil,clamp(fade+.81*beam*fade*(1.-fade),.0,1.));
	}
	COLOR=vec4(color,COLOR.a);
}
