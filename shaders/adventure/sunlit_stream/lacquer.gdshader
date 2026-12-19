// 浮光的玉色底托。银线沿圆弧和水滴形边缘收口，反射来自同一帧的树梢倒影。
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D branches : filter_linear, repeat_disable; // 低分辨率倒影，供琉璃的弧面反光。
uniform vec2 size_px; // 材质实际尺寸，单位为逻辑像素。
uniform int style = 0; // 0 种子匣，1 工具，2 入口，3 头像，4 波次，5 暂停面板。
uniform float evening = 0.; // 真实蓝调时分，独立于操作状态。
uniform float light = 0.0; // 悬停时的局部反光强度。
varying vec4 dye; // 保留当前控件的调制和淡入。

void vertex() {
	dye = COLOR;
}

// 异径圆角矩形，p 为中心坐标，h 为半尺寸。
float shell(vec2 p, vec2 h, float radius) {
	vec2 d = abs(p) - h + radius; // 外圈距离。
	return length(max(d,vec2(0.0))) + min(max(d.x,d.y),0.0)-radius;
}

// 由水滴内外两条光线表达厚度，不需要贴图描边。
void fragment() {
	vec2 p = UV*size_px; // 左上角为原点。
	vec2 h = size_px*.5; // 弧线中轴。
	vec2 c = p-h; // 以托盘中心为原点。
	float d; // 到最外侧包边的有符号距离。
	float unit = style==3 ? 2.35 : 1.; // 档案面板自带缩放。
	if (style==0) {
		float rise = pow(abs(c.x/h.x),3.)*3.6; // 两端微收，配合流线压纹。
		d = shell(c+vec2(0.,rise*.5+1.),h-vec2(1.,1.6+rise*.5),c.x<0.?24.:11.);
	} else if (style==3) {
		// 取景框在头像外收成半圆弧，左右两边延伸为卷叶。
		vec2 k = (p-vec2(199.,120.))/vec2(1.09,1.); // 头像区域。
		d = length(k)-115.;
		d = min(d,shell(p-vec2(200.,202.),vec2(160.,23.),21.));
	} else {
		float radius = style==5?32.:min(h.y-1.8,style==1?25.:18.); // 各控件单独的倒角。
		d = shell(c,h-vec2(1.,1.6),radius);
	}
	d /= unit;
	float aa = max(.32,.49*fwidth(d)); // 逻辑像素转抗锯齿带宽。
	float rim = clamp(1.+d*.103,0.,1.); // 弧面反光范围。
	vec2 t = (UV-.5)*vec2(.43,.28)+.5+rim*rim*vec2(.062,-.08); // 反射采样方向。
	vec3 env = texture(branches, t).rgb; // 同一片林子的颜色。
	float fluting = sin(c.x*.079/unit+UV.y*2.2)*.5+.5; // 顺着长边的金属发丝。
	vec3 body = mix(vec3(.028,.176,.189),vec3(.063,.294,.265),UV.y); // 深湖底色。
	body += .13*env*vec3(.78,1.,1.) + vec3(.02,.065,.061)*fluting;
	body += (.13+light*.2)*exp(-9.*abs(UV.y-.1))*vec3(.65,.91,.94);
	body += (env*vec3(.22,.34,.31)+vec3(.01,.11,.084))*rim*rim;
	if (style==3 || style==5) {
		body *= .78;
	}
	vec3 metal = mix(vec3(.68,.61,.32),vec3(1.,.987,.74),.66*fluting+.34*rim); // 亮部偏象牙色。
	vec3 moon = vec3(body.r*.89+body.b*.166,body.g*.632,body.g*.43+body.b*.81); // 暮色里湖玉偏向黛蓝。
	body = mix(body,moon,evening);
	metal = mix(metal,mix(vec3(.47,.661,.837),vec3(.94,.956,.929),.59*fluting+.41*rim),evening);
	body *= 1.-.46*smoothstep(-2.9,-1.26,d);
	body = mix(body,metal,.96*(1.-smoothstep(.35,.35+aa,abs(d+1.17))));
	body = mix(body,metal,.45*(1.-smoothstep(.07,.31+aa,abs(d+3.98))));
	body = mix(body,vec3(.04,.112,.12),smoothstep(-.62,.12,d));
	body += vec3(.09,.153,.117)*light;
	float opacity = mix(style==3?.75:(style==5?.979:.89),1.,smoothstep(-3.,-2.,d)); // 文字下方压住高光。
	COLOR = vec4(body,opacity*(1.-smoothstep(-aa,aa,d)))*dye;
}
