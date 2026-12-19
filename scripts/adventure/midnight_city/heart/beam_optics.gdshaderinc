// 与 city_deck_geometry.gd 的投影相同。光锥、焦平面和泛光共享相机射线，镜头放大时仍在甲板坐标内求交。
#include "rain_lens.gdshaderinc"
uniform vec4 track; // 灯口与落点的舞台坐标
uniform vec3 emitter_m; // 灯具前镜片位置，米
uniform vec4 focus_m; // 焦点和垂直光轴的截面半径，米
uniform vec4 hue : source_color;
uniform vec4 light; // 半径、强度、时间、瞬态
uniform vec4 mark; // 剩余比例、灯号、危险度、技能
uniform vec4 pulse; // 低音、高频、灯龄、精简
const float PUPIL=.134;
const vec3 EYE_M=vec3(0.,43.,0.);
varying vec2 at;
varying vec3 eye_ray;
varying vec3 axis_m;
varying float slope;

void vertex(){
	at=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;
	vec2 p=(at-vec2(711.,400.))/3100.;
	eye_ray=vec3(p.x,-.57357644-.81915204*p.y,-.81915204+.57357644*p.y);
	vec3 axis=focus_m.xyz-emitter_m;
	float distance_m=max(length(axis),.01);
	axis_m=axis/distance_m;
	slope=(focus_m.w-PUPIL)/distance_m;
}

vec3 on_plane(vec3 ray){
	return EYE_M+ray*((focus_m.y-EYE_M.y)/min(-.01,ray.y));
}

float glow(float d,float width){
	return exp(-abs(d)/width);
}
