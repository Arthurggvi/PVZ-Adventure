// 风片用钢面上的三维投影提供外形，密度纹只负责把粉尘边缘和迎风折线打散。
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D grain : filter_linear,repeat_disable;
uniform float clock=0.;
void fragment(){
 vec2 flow=vec2(UV.x*1.7-clock*.53,UV.y*.32+UV.x*.39); // 在每条气流的表面坐标内平流。
 float broad=texture(grain,(vec2(70.5,138.5)+fract(flow)*63.)/544.).r; // 使用现有密度图的一张无缝切片。
 float grainlet=texture(grain,(vec2(206.5,2.5)+fract(flow*2.9)*63.)/544.).g; // 卷缘被分成细股，但仍是一片尘幕。
 float dust=smoothstep(.15,.72,broad*.64+grainlet*.36); // 成片烟尘的浓淡。
 float side=UV.y+(broad-.5)*.23; // 气流外廓随密度起伏，消除网格的硬切边。
 float feather=smoothstep(-.02,.31,side)*(1.-smoothstep(.68,1.,side));
 float strands=.5+.5*cos(UV.y*24.+broad*8.+grainlet*4.+UV.x*3.9); // 顺风拉长的尘丝。
 float wisps=mix(.48,1.,strands*strands);
 COLOR=vec4(COLOR.rgb,COLOR.a*feather*(.34+.66*dust)*wisps);
}
