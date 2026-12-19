// 翅脉通过翅膜参数坐标生成，外缘与翅痣随同一振翅骨架移动。
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://shaders/adventure/sunlit_stream/current.gdshaderinc"

uniform sampler2D grove : source_color, filter_linear, repeat_disable; // 翅膜中的青色天光。
varying float sky; // 从树梢透下的直射光。
varying float motion; // 连续扑翼的透明程度。

void vertex(){
	vec2 push; // 共享的水平扰动量。
	vec3 wave = river(INSTANCE_CUSTOM.xy,push); // 与身体相同的叶面高度。
	vec3 point = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz; // 各自沿翅根运动的四枚狭翼。
	point.y += wave.z*INSTANCE_CUSTOM.z;
	sky = clearing(point);
	motion = INSTANCE_CUSTOM.w;
	POSITION = PROJECTION_MATRIX*VIEW_MATRIX*vec4(point,1.);
}

void fragment(){
	float u = UV.x; // 从根到翅尖。
	float v = .5+.5*UV.y; // 前缘到后缘。
	float width = max(fwidth(v),.008); // 细脉端部的取样宽度。
	float pitch = max(fwidth(u),.004); // 横向支脉的最小宽度。
	float rib = v*4.8-.62*u+.126*sin(u*5.); // 五条渐弯纵脉。
	float crossvein = u*18.+.31*floor(rib)+.64*v; // 错落的横脉格。
	float main = 1.-smoothstep(.054,.081+width*2.3,abs(fract(rib)-.5)); // 翅室长边。
	float twig = 1.-smoothstep(.041,.063+pitch*7.3,abs(fract(crossvein)-.5)); // 短边。
	float edge = 1.-smoothstep(.05,.085+width*.45,min(v,1.-v)); // 硬质前缘。
	float mark = (1.-smoothstep(.034,.04+pitch,abs(u-.847)))*smoothstep(.683,.819,v); // 深色的翅痣。
	float web = clamp((main*.49+twig*.42)*min(1.,.09/width),.0,1.); // 远处细线按覆盖衰减。
	vec3 n = normalize(NORMAL); // 入射光线的局部法线。
	vec3 sky_color = texture(grove,n.xy*.36+.5).rgb; // 翅面反射。
	float flash = pow(abs(dot(n,normalize(vec3(.031,.62,.78)))),14.); // 迎光时短暂的闪烁。
	vec3 membrane = mix(vec3(.51,.887,.846),sky_color,.31)*(.79+.32*sky); // 透亮薄膜。
	ALBEDO = skylight(mix(membrane,vec3(.047,.198,.217),min(.96,web+.52*edge+mark))+flash*vec3(.82,.71,.54),sky);
	ALPHA = min(.93,.166+.263*web+.249*edge+.56*mark+.71*flash)*(1.-.31*motion);
}
