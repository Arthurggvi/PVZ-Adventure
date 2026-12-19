shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://shaders/adventure/midnight_city/world3d_optical.gdshaderinc"
uniform sampler2D bloom_image : filter_nearest, repeat_disable;
uniform bool optical_enabled=true;
uniform float halation_gain=1.0;
uniform sampler2D bloom_wide : filter_nearest, repeat_disable;
// 城市画面的光圈与湿空气散射在原生演员层的后面完成。
uniform vec4 city_phase;
uniform float air_seconds;
uniform vec4 orchestra;
uniform vec4 downbeat;
// 沿高架飘移的潮气。背景和灯的散射先合成，近景、人物、车道保留独立的空气距离。
float vapor(vec2 p){
	return .5+.25*sin(p.x+.89*sin(p.y))+.16*cos(1.82*p.y-.9*sin(p.x))+.09*sin(p.x*3.1+p.y*.6);
}
void fragment(){
	vec3 radiance=composite_scene(TEXTURE,UV);
	if(optical_enabled){
		vec3 g=rad_sample(bloom_image,UV);
        vec3 broad=rad_sample(bloom_wide,UV);
        vec3 anam=rad_sample(bloom_image,UV+vec2(.023,0))+rad_sample(bloom_image,UV-vec2(.023,0));
        // Source-selective halation in the existing two-scale optical buffers.
        // Bright cores produce broad spill; ordinary windows stay below the knee.
        // Local high-radiance source mask, with chromatic spill preserved.
        // Reflection highlights contribute only when physically bright;
        // ordinary white albedo has no synthetic bloom.
        radiance+=optical_scatter(radiance,g,broad,anam,halation_gain);
	}
	if(city_phase.x>.001 && optical_enabled){
		vec3 veil=rad_sample(bloom_wide,UV);
		vec3 bank=rad_sample(bloom_wide,UV+vec2(.016,-.024))+rad_sample(bloom_wide,UV-vec2(.016,-.024));
		vec2 wind=vec2(air_seconds*.46,-air_seconds*.091);
		float cloud=vapor(UV*vec2(7.,19.)-wind)*.66+vapor(UV*vec2(16.,36.)-wind*1.61)*.34;
		float altitude=1.-smoothstep(.32,.51,UV.y);
		float mist=altitude*city_phase.x*(.36+cloud*.8);
		vec3 scatter=(.69*veil+.38*bank)*vec3(.73,.93,1.25);
		vec3 water=vec3(.032,.063,.103)*(.54+.57*cloud);
		if(city_phase.y>.5){
			// 接管直播时仅沿真实亮源产生光晕。远楼关闭照明后雾里保留冷水汽。
			float peak=max(veil.r,max(veil.g,veil.b));
			float lit=smoothstep(.015,.46,peak);
			float energy=.61+.26*orchestra.x+.19*orchestra.w;
			float pocket=vapor(UV*vec2(3.2,11.8)-vec2(wind.x*.44,-wind.y*.32));
			vec3 key=vec3(.66,.85,1.)+downbeat.rgb*downbeat.a*.24;
			scatter*=key*energy*(.54+.47*lit+.29*pocket);
			water=mix(vec3(.012,.026,.058),vec3(.003,.008,.022),city_phase.z)*(.24+.78*cloud);
			scatter+=vec3(.84,.037,.015)*city_phase.z*(veil.r+.21*bank.r)*(.14+.31*pocket);
			mist*=.43+.37*pocket;
		}
		radiance=mix(radiance,water+scatter+radiance*.62,mist);
	}
	vec3 plate=film_display(radiance,UV,optical_enabled);
	float pavement=smoothstep(.304,.53,UV.y);
	if(city_phase.y>.5){
		// 让暴雨中的高光从建筑自己透出来。报警灯写进三维材质，近景只受实景照度影响。
		float peak=max(plate.r,max(plate.g,plate.b));
		float lamp=smoothstep(.31,.83,peak);
		float floor_gain=mix(.94,.72,pavement);
		float tenebrae=(1.-.31*city_phase.z)*(1.-.077*orchestra.x);
		plate*=mix(floor_gain*tenebrae,1.,lamp);
	}
	// 逆光中保留车体轮廓和格缝，白幕只吃掉远处的街景。
	plate=mix(plate,mix(vec3(1.,.986,.962),vec3(.35,.404,.453)+plate*.26,smoothstep(.415,.904,UV.y)),max(city_phase.w,0.));
	COLOR=vec4(plate*(1.+min(city_phase.w,0.)*.87),1);
}
