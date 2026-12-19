// 后台的太阳机，前景拱门之间只透出一整块光晕和一个大菱形。深夜反转成食日。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

uniform vec4 gel : source_color; // 铜管和乐队共用色片。
uniform vec4 wash; // 侧灯开度、强奏、休止、拍点。
uniform vec4 notes; // 低音、镲片、中音及瞬时起音。
uniform float late; // 全开代表深夜。

void fragment(){
	vec2 p = (UV-0.5)*vec2(4500.0,2800.0); // 到背后转轴的实际距离。
	float wave = cos(wash.w*PI*0.25); // 左右扇叶在八拍内张开一次。
	float radius = 183.0+12.0*wave+23.0*notes.x+41.0*wash.y; // 小节重音拍大一圈。
	float r = length(p)/radius; // 相对半径。
	float edge = max(0.002,fwidth(r)); // 边缘抗锯齿。
	float day = 1.0-smoothstep(0.992-edge,1.0+edge,r); // 日轮的裁纸边。
	float angle = atan(p.y,p.x); // 背板不受升降台移动影响。
	float fan = smoothstep(-0.06,0.028,cos(8.0*angle+wave*0.51)); // 八块大扇叶。
	vec3 paper = mix(vec3(1.0,0.36,0.16),vec3(1.0,0.11,0.25),late); // 夕阳底色。
	vec3 amber = mix(paper,gel.rgb,0.43); // 漏出一部分灯片的本色。
	vec3 sky = vec3(0.076,0.011,0.079)+amber*0.52*exp2(-0.94*r)*(0.61+0.16*fan); // 暗场背后的空气。
	vec3 sunset = mix(vec3(1.0,0.75,0.43),amber,smoothstep(-0.87,0.56,p.y/radius)); // 半张日落的海报。
	float gem = (abs(p.x)*1.82+abs(p.y)*0.96)/radius; // 菱形开口的距离。
	vec3 moon = vec3(0.038,0.007,0.065)+amber*(0.28+0.36*notes.z)*(1.0-smoothstep(0.66,0.723,gem)); // 深夜只留下虹膜。
	vec3 body = mix(sunset,moon,late); // 由正片切换成负片。
	float corona = exp2(-11.0*abs(r-1.05)); // 冒出门楣的一层光。
	vec3 sun = mix(sky,body,day)+amber*(0.34+0.52*late)*corona; // 外晕。
	sun += vec3(1.0,0.71,0.45)*(0.83+0.11*wash.y)*(1.0-smoothstep(0.017,0.028+edge,abs(r-1.14)));
	ALBEDO = sun*(0.61+0.18*wash.x+0.14*notes.z+0.19*wash.y-0.36*wash.z);
}
