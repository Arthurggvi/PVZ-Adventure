// 回拨中的樱桃爆焰仍由原卡产生。收光时在原碎屑上运算，留住原来的火舌、烟团和火星。
shader_type canvas_item;
render_mode unshaded,skip_vertex_transform;

uniform vec4 journey; // 前两项为真实爆心，后两项为受击时的角膜或右舷印座。
uniform float elapsed; // 以反击开始为零，跨倍速仍跟随第一、第二响擒纵。
varying vec2 offset; // 变形前像素到引信的距离，噪声不会跟着整张画布漂移。

void vertex(){
	vec2 original=(MODEL_MATRIX*vec4(VERTEX,.0,1.)).xy; // 每帧继续采用原版火球的移动和转角。
	offset=original-journey.xy;
	vec2 direction=journey.zw-journey.xy; // 本次爆心到擒纵轴的连线。
	float span=length(direction); // 右舷第七枚印记靠近爆心时不向两边炸开。
	vec2 tangent=span>.1?direction/span:vec2(.0,-1.); // 同心时按原地吸收处理。
	vec2 across=vec2(-tangent.y,tangent.x); // 对应断面。
	float close=smoothstep(.071,.326,elapsed); // 炽光由外沿退向引信。
	float pull=smoothstep(.175,.461,elapsed); // 第一齿扣住后，第二齿将余火收回眼底。
	float swing=4.*pull*(1.-pull); // 弧高和最大拉伸在行程中央。
	vec2 core=journey.xy+direction*pull+across*(min(27.,span*.113)*swing); // 爆心到表轴间的弦。
	float stretch=1.-.967*close+.284*swing*min(1.,span*.006); // 保留少量沿轨迹的惯性。
	float narrow=1.-.946*close; // 横向先收窄，末段只剩聚焦的火丝。
	VERTEX=core+across*dot(across,offset)*narrow+tangent*dot(tangent,offset)*stretch;
}

void fragment(){
	vec4 fire=COLOR; // 来自樱桃自身的原生颗粒和卷烟。
	float distance_in=length(offset); // 距离爆心的世界像素。
	float angular=atan(offset.y,offset.x+.0001); // 十三齿沿爆焰各自的棱边扣合。
	float crest=sin(angular*13.+distance_in*.032+.297*sin(angular*31.)); // 错开的齿尖。
	float front=distance_in+elapsed*587.-114.+crest*6.47; // 先是琥珀色，反转后冷光从外缘压进来。
	float chill=smoothstep(-23.,19.,front); // 凝结成银白色。
	float light=dot(fire.rgb,vec3(.26,.617,.123)); // 纹理中的阴影在退火后仍然可辨。
	float flicker=.12+.88*pow(max(.0,crest),4.); // 刃口反光。
	vec3 shade=mix(vec3(.058,.119,.282),vec3(.734,.954,1.),smoothstep(.12,.874,light)); // 暗部透蓝，亮部接近银白。
	vec3 rim=vec3(.286,.749,1.)*(.355+.634*flicker)*exp(-abs(front)*.063); // 冷热交界。
	float trailing=1.-smoothstep(.284,.463,elapsed); // 到达镜面时收回，不改变原卡的回收时刻。
	COLOR=vec4(mix(fire.rgb,shade,chill)+rim,fire.a*trailing);
}
