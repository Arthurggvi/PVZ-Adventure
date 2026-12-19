// 棋盘每格至多一盏路灯花。xy 为真实灯心，z 为半径，w 为从种下到点亮的进度。
uniform vec4 lanterns[55];
uniform int lamp_count;

// 使用最近的灯缘，重叠灯区不叠加曝光。返回清雾比例和灯罩散射强度。
// 保护半径内完全透光，气流只改变半径外沿的烟丝。
vec2 lantern_light(vec2 pixel,float turbulence){
	if(lamp_count==0)return vec2(0.);
	float nearest=3.;
	for(int i=0;i<lamp_count;i++){
		vec4 lamp=lanterns[i];
		vec2 d=(pixel-lamp.xy)/max(1.,lamp.z*lamp.w);
		nearest=min(nearest,dot(d,d));
	}
	float fringe=clamp(turbulence,-.62,.62)*smoothstep(1.,1.73,nearest);
	float open=1.-smoothstep(1.,2.14,nearest+fringe);
	float warmth=exp(-nearest*5.6)*.64+exp(-nearest*42.)*.36;
	return vec2(open,warmth);
}
