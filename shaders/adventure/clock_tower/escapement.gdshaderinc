// 每一齿收回一秒。只投射时间回拨的反照，不挪动角色的判定。
uniform vec4 winding; // 焦点 XY、反击到现在的演出秒、逆向啮合进度（0 至 3）。

float nocturne(float r) {
	float loss=.098*(1.-smoothstep(.0,917.,r)); // 最远处先暗，瞳孔最后合拢。
	return smoothstep(.0,.118,winding.z-loss)*(1.-smoothstep(.864+loss,1.239,winding.z));
}
vec4 recoil_fan(vec2 p){
	float d=length(p); // 到受击时真实光心的距离。
	float a=atan(p.y,p.x+.001); // 以瞳孔为转轴的本地极角。
	float index=fract(a*2.06901426+.037); // 十三段回拨机构。
	float tooth=1.-smoothstep(.124,.447,abs(index-.5)); // 各段中部露出刻线，榫头处收暗。
	float depth=d*(1.+.041*sin(3.*a+.328)+.018*cos(13.*a)+.082*sin(a)); // 掠射形成的非正圆弧。
	float lead=winding.z/.319; // 以真实落齿声锚定向内回收的三段行程。
	float edge=.0; // 暖白的里边。
	float bevel=.0; // 莹蓝的折射面。
	float lapse=.0; // 后随的暗面。
	for(int i=0;i<3;i++){ // 三段行程交叠，某处在每次扣齿前只亮一次。
		float moment=lead-float(i); // 以一次逆转为单位。
		if(moment<-.223 || moment>1.129)continue;
		float u=clamp((moment+.222)/1.308,.0,1.); // 放开到收束。
		float r=1297.*(1.-u)*(1.-.392*u); // 逐渐减速，最后抵达眼内。
		float x=depth-r; // 折射带以外的深度。
		float l=smoothstep(-.18,.114,moment)*(1.-smoothstep(.957,1.091,moment)); // 起卷与合拢。
		float h=1./(1.+.000161*x*x); // 宽而暗的远边。
		float line=x+.019*r*(index-.5)+2.9*sin(a*13.); // 避免形成平面的连续光圈。
		float crest=1./(1.+line*line*.231); // 迎着角膜的一线折光。
		edge+=l*crest*tooth;
		bevel+=l*(.613*h+.691/(1.+x*x*.0043))*(.672+.328*tooth);
		lapse+=l/(1.+(x-79.)*(x-79.)*.000169);
	}
	return vec4(edge,bevel,lapse,nocturne(d));
}
