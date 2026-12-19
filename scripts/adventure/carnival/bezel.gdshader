// 台口的铜边是一架活动假牙。中间的琴键短，鬓角处的长出两颗犬齿。
// 舞台曲线、上下咬合、遮齿的红唇分别求距离，投影靠近时仍保留细墨线。
shader_type canvas_item;
render_mode unshaded;

uniform float glum; // 整副假牙跟她一同绝望的程度。
uniform float show; // 机关从灯带内探出的行程。
uniform float jaw; // 咬合缝的高度。紧闭时仍能分清两排瓷面。
uniform float shiver; // 音头引起两次快速颤动后收稳。
uniform float second; // 剧场时钟控制镀金边上的反光。
uniform float night; // 深夜的牙根透出冷色。

// 瓷片。p 为沿咬合线和垂直方向的坐标，upper 区分上下齿列，d 为同一位置到齿根的距离。
// 返回沿纸边绘制的亮面和透明度，尖牙可以越过中缝。
vec4 enamel(vec2 p, float upper, float d) {
	float l = abs(p.x); // 齿缝沿拱形向两边压缩。
	float cells = (0.0136+0.0046*l)*p.x*615.0+0.48*(1.0-upper); // 上排从门牙中心起算，下排错一个齿距。
	float index = floor(abs(cells)); // 分派犬齿和错行的银牙。
	float u = fract(abs(cells)); // 单片表面坐标。
	float w = abs(u-0.5)*2.0; // 从中心到描边。
	float fang = (1.0-step(0.5,abs(index-6.0)))*upper; // 刚好落在舞台两边的灯框下。
	float cap = (1.0-step(0.5,abs(index-8.0)))*step(p.x,0.0); // 用金色补一颗缺牙。
	float tip = 0.62+0.39*sin(index*7.9+upper); // 没有整齐切平的切缘。
	float edge = 2.2*pow(w,6.0)-tip*1.55-fang*(1.0-pow(w,0.72))*min(37.0,0.95*d); // 犬齿向下弯。
	float overlap = p.y-edge; // 到齿冠外缘的有向距离。
	float inlay = min(overlap,(1.0-w)*26.0-0.63); // 取齿缝和咬合边的交集。
	float matte = smoothstep(-0.45,0.86,inlay); // 一像素抗锯齿。
	vec3 lilac = mix(vec3(0.78,0.38,0.54),vec3(0.58,0.16,0.56),night); // 胶片阴影。
	vec3 ivory = mix(vec3(1.0,0.80,0.73),vec3(1.0,0.99,0.90),upper); // 上排更亮。
	ivory = mix(ivory,vec3(1.0,0.65,0.13),cap);
	ivory = mix(ivory,lilac,0.22*pow(w,3.0)+0.42*smoothstep(0.38,1.04,p.y/max(4.0,d))); // 瓷片圆度。
	ivory = mix(ivory,vec3(0.26,0.04,0.19),0.47*(1.0-smoothstep(0.5,3.1,inlay)));
	float sheen = (1.0-smoothstep(0.0,0.082,abs(u-0.25-p.y*0.009)))*smoothstep(1.6,4.2,overlap); // 同排小高光。
	ivory += sheen*vec3(0.14,0.18,0.18)*(1.0-smoothstep(0.44,0.72,p.y/max(d,1.0)));
	return vec4(ivory,matte);
}

void fragment() {
	vec2 p = UV*vec2(1320.0,164.0)-vec2(660.0,0.0); // 台唇中轴的台面坐标，画布从 y=237 开始。
	float span = min(1.32,abs(p.x)/615.0); // 两端延伸到幕边之前。
	float travel = smoothstep(0.0,1.0,show); // 露出高度。
	float root = pow(span,3.7); // 只有嘴角猛地扬起。
	float arc = mix(140.0,131.0-111.0*root,travel)-shiver*(0.8+span); // 外轮廓中心。
	float open = max(0.0,travel*(21.0+62.0*pow(span,2.21))*(1.0-smoothstep(0.598,1.028,span))); // 向两翼渐次翻开。
	float glower = smoothstep(0.0,1.0,glum)*travel; // 收起两颗尖牙后把嘴角甩向下方。
	arc = mix(arc,91.0+58.0*pow(span,2.4)+1.7*sin(p.x*0.066+floor(second*12.0)),glower);
	open = mix(open,14.2*(1.0-smoothstep(0.712,0.978,span)),glower);
	float y = p.y-arc; // 以局部咬合线为横轴。
	float depth = mix(open,min(open,mix(156.0-61.0*pow(span,3.0),154.0,glower)-arc),travel); // 不越过木台和第一路棋格的接缝。
	float border = min(min(open+y,depth-y),(1.0-span)*490.0); // 黑边与红唇共用这一条曲线。
	float curl = 3.6*smoothstep(0.82,0.97,span); // 两头收尖。
	float thickness = 6.0-curl; // 两道漆边的宽度。
	float visible = smoothstep(-1.0,0.8,border+1.45)*smoothstep(0.0,3.0,open); // 外轮廓。
	float slit = 0.08+jaw*min(14.0,open*0.37); // 轻咬时透出一点口腔。
	float lean = y*0.0011+sin(span*9.7+second)*0.00098; // 上下齿的收口透视。
	float seam = (depth-open)*0.47+0.68+shiver; // 牙缝随弹簧压下。
	vec4 lower = enamel(vec2(p.x/615.0*(1.0-lean),y-seam-slit),0.0,depth-seam-slit); // 下排。
	vec4 upper = enamel(vec2(p.x/615.0*(1.0-lean),seam-y-slit),1.0,open+seam-slit); // 上排。
	vec3 black = vec3(0.066,0.006,0.068); // 喉部阴影。
	vec3 red = vec3(0.87,0.013,0.21); // 红釉。
	vec3 paint = mix(black,vec3(0.63,0.009,0.14),0.48*smoothstep(-4.0,11.0,y-seam)); // 暗中有一截舌头。
	paint = mix(paint,lower.rgb,lower.a);
	paint = mix(paint,upper.rgb,upper.a);
	float glare = p.x+1.5*y-mod(second*770.0,2280.0)+966.0; // 斜掠两侧的反光。
	paint += vec3(0.29,0.24,0.18)*exp2(-0.0009*glare*glare)*max(upper.a,lower.a);
	paint = mix(vec3(0.15,0.003,0.08),paint,smoothstep(thickness+1.5,thickness+3.0,border));
	float ring = smoothstep(0.2,1.5,border)*(1.0-smoothstep(thickness-1.3,thickness,border)); // 唇上金线。
	vec3 metal = mix(red,vec3(1.0,0.41,0.19),0.39+0.24*cos(p.x*0.012)); // 铜线转红。
	paint = mix(paint,metal+vec3(0.25,0.44,0.29)*(1.0-smoothstep(0.0,1.6,abs(border-2.3))),ring);
	COLOR = vec4(paint,visible);
}
