// 只在过场取景，用现场的演员、布景、灯阵和观众做短焦跟拍。
// 单位、掉落和卡片恢复操控时撤掉整层，因此任何定位都无需逆变换。
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D stage : hint_screen_texture, filter_linear, repeat_disable; // 此刻的实景。
uniform vec2 axis = vec2(0.5); // 透视中心在画幅中的比例。
uniform vec3 keyhole = vec3(0.0); // 家门镜头的偏心量和镀膜强度。其他镜头按原位取景。
uniform vec4 focal; // 从前到后为倾角、曲率、俯仰透视、追加推近。
uniform vec3 shake; // 在画幅中实际位移的比例和冲击余振。
uniform float flare; // 反光板曝光补偿。

void fragment() {
	vec2 aspect = vec2(1.0,0.5625); // 屏幕校正为等距成像。
	vec2 off = (SCREEN_UV-axis)*aspect; // 到光轴的方向。
	float s = sin(focal.x); // 倾斜的纵投影。
	float c = cos(focal.x); // 倾斜的横投影。
	vec2 plane = mat2(vec2(c,s),vec2(-s,c))*off; // 真实相机已移动到焦面。
	plane /= max(0.32,1.0+focal.z*plane.y);
	float r = dot(plane,plane); // 局部曲率取决于光程。
	vec2 span = (plane*(1.0+focal.y*r))/(aspect*focal.w); // 鱼眼投射回当前实景。
	vec2 uv = axis+keyhole.xy+span+shake.xy; // 机身受踹时的偏移。
	float bound = min(min(uv.x,1.0-uv.x),min(uv.y,1.0-uv.y)); // 超出原画收至暗角。
	vec3 print_cel = texture(stage,uv).rgb; // 中央帧始终清晰。
	if (shake.z>0.0) {
		vec2 delta = span*min(0.14,r*0.31)*shake.z; // 急推时的快门拖影。
		vec3 lead = texture(stage,uv-0.22*delta).rgb; // 同一机位的前一段曝光。
		vec3 tail = texture(stage,uv-delta).rgb; // 最外圈印过来的影子。
		print_cel = print_cel*vec3(0.55,0.65,0.75)+lead*vec3(0.26,0.27,0.19)+tail*vec3(0.19,0.08,0.06);
	}
	float field = smoothstep(-0.022,0.014,bound)*(1.0-0.42*smoothstep(0.076,0.36,r)); // 画面四角的光圈。
	vec3 color = mix(vec3(0.03,0.003,0.042),print_cel,field); // 边缘保持底片色。
	if (keyhole.z > 0.0) {
		float ring = smoothstep(0.019,0.037,r); // 让底下的桌角和木板收进铜边。
		float ghost = exp2(-abs(r-0.030)*378.0)*smoothstep(0.035,0.169,-plane.y-plane.x*0.5); // 左上弧折进的一线光。
		vec3 brass = color*vec3(1.13,1.06,0.994)*(1.0-0.65*ring) + vec3(1.0,0.652,0.424)*ghost*0.228;
		color = mix(color,brass,keyhole.z);
	}
	COLOR = vec4(color+vec3(1.0,0.49,0.36)*flare,1.0);
}
