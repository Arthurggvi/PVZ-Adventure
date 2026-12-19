// 帷幕正面。背投把实录与实况印在同一匹百褶红绒上，白底的反光落在褶峰。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

uniform sampler2D plate : source_color, filter_linear, repeat_disable; // 已录的事故或实时皮影。
uniform sampler2D gaze : source_color, filter_linear, repeat_disable; // 扔节目单时的同一双眼。
uniform vec4 score; // 绝对拍位、撞光、锤击与静场。
uniform vec4 spot; // 光圈中心、通电量、剪影强度。
uniform vec4 ink; // 木刻量、回放、触地曝光、两翼开度。
varying float nap; // 丝绒褶面的相位。
varying vec2 cloth; // 未被重力和锤击拉长之前的实际画幅。

void vertex() {
	cloth = (UV-0.5)*vec2(2304.0,538.0)+vec2(800.0,61.0);
	float line = UV.x*110.0+1.47*sin(UV.x*38.0); // 织物宽褶。
	float tug = sin(0.78*score.x+UV.x*24.0-UV.y*3.0); // 上端被吊杆压住。
	nap = line+UV.y*(0.48*tug+0.88*score.z);
	float fold = sin(nap)+0.24*sin(2.0*nap-0.63); // 锐利的暗面和向外拱的亮面。
	VERTEX.z += 10.0*fold+UV.y*(6.2*tug+4.3*score.y);
	VERTEX.y += UV.y*UV.y*(3.8*fold+5.7*tug+score.z*17.0*cos(0.48*line-score.x*3.0));
}

void fragment() {
	vec3 black = vec3(0.035,0.014,0.068); // 印版最深的紫黑。
	vec3 paper = vec3(1.0,0.904,0.724); // 泛黄的硝酸片。
	vec3 red = vec3(0.99,0.023,0.123); // 两道红油墨只留一种主色。
	float crest = 0.5+0.5*cos(nap+0.72); // 只在褶峰留下极窄的亮丝。
	float pleat = 0.58+0.37*crest+0.096*cos(2.0*nap+0.3); // 侧逆光。
	vec2 p = cloth+vec2(3.1*sin(nap),0.82*cos(nap)); // 投影在转折处的短移。
	float breath = 1.0-0.46*score.w; // 喊话、停顿时调低环境光。
	vec2 eye = (p-vec2(800.0,158.0))/vec2(596.0,397.3)/(1.0+score.y*0.047); // 镜头切回上台时的双眼。
	float cut = abs(eye.y+0.19*abs(eye.x)-0.024); // 两侧向上挑的片窗。
	float slit = (1.0-smoothstep(0.154,0.199,cut))*(1.0-smoothstep(0.32,0.48,abs(eye.x))); // 不露出矩形素材边。
	vec3 face = texture(gaze,eye+vec2(0.5,0.393)).rgb; // 横向完整的怒视。
	vec3 veil = mix(vec3(0.105,0.009,0.083),vec3(0.64,0.004,0.095),crest*crest*0.58+0.25*score.y); // 丝绒本色。
	vec3 col = mix(veil,face*vec3(1.7,0.63,0.65)+red*0.053,slit); // 两柜后方的监视者。
	if (spot.z>0.0) {
		vec2 d = p-spot.xy; // 弧灯瞄准人像后方，打破两翼对称。
		float radius = length(d*vec2(0.87,1.07)); // 透视后的椭圆。
		float r = 161.0+score.y*29.0+49.0*spot.w+ink.z*137.0; // 按下重拍时投影光斑先张开。
		float arc = atan(d.y,d.x)+0.035*floor(score.x*5.0); // 五格一拍的万花筒。
		float star = smoothstep(0.41,0.48,cos(arc*13.0+sin(arc*3.0))); // 大片状锐利放射。
		float disc = 1.0-smoothstep(r-1.2,r+1.5,radius); // 乳白片面。
		float ring = 1.0-smoothstep(1.0,2.5,abs(radius-r-7.0)); // 照片滚边。
		float edge = exp2(-0.0000063*radius*radius); // 向两翼的大幕衰减。
		vec3 dye = mix(red,vec3(0.68,0.009,0.13),ink.x); // 电影转木刻时用暗红。
		vec3 halo = mix(veil*0.36,dye,edge*(0.45+0.55*star)); // 放映机的光刺。
		halo = mix(halo,paper,max(disc,ring*0.79)*mix(0.83,1.0,spot.w)); // 逆光照出人物轮廓。
		vec2 uv = (p-vec2(160.0,-54.0))/vec2(1280.0,384.0); // 独立片门的左上角。
		vec4 raw = texture(plate,uv); // 同一个原画演员和道具层。
		float border = smoothstep(0.0,0.047,min(min(uv.x,1.0-uv.x),min(uv.y,1.0-uv.y))); // 限制瞬间越过画框的道具。
		float k = dot(raw.rgb,vec3(0.34,0.56,0.10)); // 网点合并前的明度。
		vec3 cel = mix(black,dye,smoothstep(0.262,0.287,k)); // 暗部套黑。
		cel = mix(cel,paper,smoothstep(0.534,0.577,k)); // 高光露纸。
		cel = mix(cel,mix(black,red*0.62,smoothstep(0.81,0.89,k)*0.57),spot.w); // 实况话筒用近黑剪影。
		vec3 lit = mix(halo,cel,raw.a*border); // 朱黑双版。
		col = mix(veil*0.33,lit,spot.z);
	}
	float shade = mix(pleat,0.89+0.094*crest,spot.z); // 白面仍能看见幕纹。
	float trim = smoothstep(307.0,312.0,cloth.y)-smoothstep(315.0,318.0,cloth.y); // 缀在下沿的金线。
	col = mix(col,paper*0.93,trim*0.52);
	ALBEDO = col*shade*max(breath,0.86*slit)+vec3(0.006,0.002,0.012);
}
