// 镜面台板是透出倒影的薄漆。越向后越暗，台口上保留两道脚灯的反射。
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, fog_disabled;

uniform vec4 gel : source_color; // 台灯颜色。
uniform vec4 wash; // 侧灯开度、强奏、休止、拍点。
uniform float band; // 掀盖后两侧琴架的反光强度，闭合时严格为零。
uniform float late; // 夜场用更冷的玻璃。
varying vec3 pos; // 镜面材料在台面的真实位置。

void vertex(){
	pos = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

void fragment(){
	vec2 p = pos.xz; // 台面坐标，向观众方向为正。
	float near = smoothstep(-570.0,134.0,p.y); // 远处台板几乎完全黑。
	float x = abs(p.x); // 分区边缘。
	vec2 tile = (p-vec2(0.0,19.0))*mat2(vec2(0.006,0.006),vec2(0.006,-0.006)); // 交替切向的半透明地砖。
	float check = step(1.0,mod(floor(tile.x)+floor(tile.y),2.0)); // 中间只走一整块深色。
	float glare = exp2(-0.000023*(x-313.0)*(x-313.0)); // 两套灯架下的反射。
	float halo = length(p/vec2(169.0,106.0)); // 圆台背光区域。
	vec3 dark = mix(vec3(0.112,0.029,0.092),vec3(0.058,0.049,0.119),late); // 周边不止是黑色。
	vec3 ink = dark*(0.59+near*0.54+0.32*check); // 低对比菱格。
	float slip = sin(0.034*p.x+0.019*p.y); // 灯光在漆面的横向形变。
	float shimmer = 1.0-smoothstep(2.0,6.0,abs(p.y-74.0)); // 幕框的窄长高光。
	ink += gel.rgb*((0.027+0.085*wash.x)*glare*(1.0+0.15*slip)+0.06*shimmer)*near;
	ink += vec3(0.26,0.042,0.061)*exp2(-max(0.0,halo-1.0)*7.0);
	if(band>0.001){
		vec2 rel = vec2(x,p.y)-vec2(362.4,11.5); // 从右琴柜中心量起，左柜在镜面对称位置。
		float u = dot(rel,vec2(0.77,0.638)); // 琴键沿长轴排列。
		float v = dot(rel,vec2(-0.638,0.77)); // 越靠前的地板越少接到散光。
		float cover = (1.0-smoothstep(170.0,244.0,abs(u)))*smoothstep(8.0,37.0,v); // 琴底与两端的暗缝。
		float haze = exp2(-0.000034*(v-54.0)*(v-54.0)); // 带光的薄漆。
		float polished = (1.0-smoothstep(0.38,0.49,abs(fract((u+31.0+slip*2.0)/62.0)-0.5)))*exp2(-0.00032*(v-52.0)*(v-52.0)); // 白瓷键沿的窄反射。
		vec3 spill = p.x<0.0 ? vec3(0.486,0.129,0.039) : vec3(0.025,0.214,0.407); // 左侧蜜色和右侧翠色分别渗入黑漆。
		ink += (haze*spill*0.51+polished*vec3(0.123,0.070,0.054))*band*cover;
	}
	ALBEDO = ink;
	ALPHA = 1.0-(0.09+0.09*wash.x)*near;
}
