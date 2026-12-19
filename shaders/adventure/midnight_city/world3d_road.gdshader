shader_type spatial;
render_mode unshaded, fog_disabled;
// 高架平面位于 Z = -53.5 ± 9.7 米，镜头从 Z = 0 看向路面。
// 整段视线都在体积光图的近侧，保留同一组近场气溶胶积分与车道光场。
#define CITY_WET_ROAD
#include "res://shaders/adventure/midnight_city/world3d_light.gdshaderinc"
#include "res://shaders/adventure/midnight_city/world3d_radiance.gdshaderinc"
#include "res://shaders/adventure/midnight_city/drift_asphalt.gdshaderinc"
uniform sampler2D asphalt_surface : filter_linear_mipmap, repeat_enable;
uniform sampler2D reflection_image : filter_linear, repeat_disable;
uniform bool reflection_enabled = true;
uniform float route_x = 0.0;
uniform float rain_amount=0.0;
uniform float surface_wetness=.32;
uniform float weather_clock=0.0;
uniform float shutter_distance = 0.16;
uniform vec4 vehicle_contact[8];
varying vec3 wpos;
varying vec3 wnormal;
void vertex(){
	wpos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	wnormal=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
vec3 reflected_at(vec2 p){
    return rad_sample_coverage(reflection_image,road_mirror_uv(clamp(p,vec2(.001),vec2(.999)),reflection_image)).rgb;
}
float dash_primitive(float x){
	float t=(x+1.35)/7.6;
	return floor(t)*2.7+clamp(fract(t)*7.6,0.0,2.7);
}
void fragment(){
	vec2 ground=vec2(wpos.x-route_x,wpos.z);
	vec2 coarse_uv=ground*vec2(.046,.086);
	vec2 fine_uv=ground*.96;
	vec3 coarse=texture(asphalt_surface,coarse_uv).rgb;
	vec3 fine=texture(asphalt_surface,fine_uv).rgb;
	if(shutter_distance>.001){
		vec2 a=vec2(shutter_distance*.046*.70,0);
		vec2 b=vec2(shutter_distance*.96*.68,0);
		coarse=coarse*.38+(texture(asphalt_surface,coarse_uv-a).rgb+texture(asphalt_surface,coarse_uv+a).rgb)*.31;
		fine=fine*.34+(texture(asphalt_surface,fine_uv-b).rgb+texture(asphalt_surface,fine_uv+b).rgb)*.33;
	}
	float macro_wet=texture(asphalt_surface,ground*vec2(.023,.13)+vec2(.37,.11)).g;
	// A sharp wet/dry material split: the aggregate is dark and broad,
    // standing water has a coherent near-mirror response.
    // Broad connected wet patches, with thin film between depressions.
    // Use the low-frequency unblurred field for the wet mask itself.
    float wet_field=texture(asphalt_surface,ground*vec2(.024,.056)+vec2(.17,.39)).r;
    float puddle=smoothstep(mix(.60,.45,surface_wetness),mix(.78,.64,surface_wetness),wet_field*.73+macro_wet*.27);
    float film=smoothstep(.30,.73,macro_wet);
    float wet=(.10+.32*film+.58*puddle)*mix(.69,1.15,surface_wetness);
    float rough=mix(.91,.16,puddle);
    rough=mix(rough,.68,film*(1.0-puddle)*.52);
	vec2 rip=(texture(asphalt_surface,ground*vec2(.33,.63)+.13).gb-.5)*.006;
    vec2 lattice=ground*1.8;
    vec2 cell=floor(lattice);
    float seed=city_hash(cell);
    float age=fract(weather_clock*2.7+seed);
    vec2 drop=(fract(lattice)-vec2(.22+.56*seed,.22+.56*city_hash(cell+3.7)))/1.8;
    float radius=.016+age*.19;
    float dist=length(drop);
    float ring=exp(-pow((dist-radius)/(.014+fwidth(dist)),2.0))*(1.0-age)*puddle*rain_amount;
    vec2 ripple=drop/max(dist,.002)*ring*.012;
    vec3 n=normalize(wnormal+vec3((fine.g-.5)*.060+rip.x+ripple.x,0,(fine.b-.5)*.075+rip.y+ripple.y)*(1.0-puddle*.62));
	// Real road surface and actual distance travelled. The virtual shutter
	// widens horizontal dash edges rather than blurring the entire battle.
	float lane=abs(fract((banked_line(wpos)+61.9)/3.35+0.5)-0.5)*3.35;
	float aa=max(fwidth(wpos.z),0.014);
	float stripe=1.0-smoothstep(0.040,0.040+aa,lane);
	float half_width=max(shutter_distance+.5*fwidth(ground.x),.02);
	float dash=clamp((dash_primitive(ground.x+half_width)-dash_primitive(ground.x-half_width))/(2.0*half_width),0.0,1.0);
	float edge=1.0-smoothstep(0.070,0.070+aa,min(abs(banked_line(wpos)+61.9),abs(banked_line(wpos)+45.2)));
	float marking=max(stripe*dash,edge*0.82);
	vec3 diffuse=vec3(.19,.195,.215)*(.76+.44*fine.b)*mix(1.0,.52,wet);
	// Mineral aggregate, narrow repairs and the drier tire paths give
	// the asphalt material a recognizable structure even without reflection.
	float aggregate=texture(asphalt_surface,ground*1.72).r;
	diffuse*=.88+.24*aggregate;
	float tire_track=exp(-pow((lane-.78)/.32,2.0))+exp(-pow((lane-1.33)/.34,2.0));
	diffuse*=1.0-.07*clamp(tire_track,0.0,1.0);
	float repair=1.0-smoothstep(.026,.066,abs(fract((ground.x+coarse.r*.3)/12.0)-.5)*12.0);
	diffuse*=1.0-.12*repair;
	diffuse=mix(diffuse,vec3(0.45,0.45,0.42),marking*(0.75+fine.g*0.21));
	vec3 V=normalize(CAMERA_POSITION_WORLD-wpos);
	float nv=max(dot(n,V),0.02);
	vec3 radiance=city_surface_ex(city_linear(diffuse),n,wpos,CAMERA_POSITION_WORLD,rough,0.035,0.95,0.53);
	if(reflection_enabled&&!reduced_quality){
		// The mirrored camera renders the same world, including the vehicles.
		// Samples are decoded individually: no re-gamma of tone-mapped pixels.
		vec2 uv=vec2(SCREEN_UV.x,1.0-SCREEN_UV.y);
		float dx=.00065+rough*rough*.0036;
		float dy=.0013+rough*rough*.0114;
		uv+=rip*.11+vec2(ripple.x,ripple.y)*.10;
		vec3 rr=reflected_at(uv)*.44;
		rr+=(reflected_at(uv+vec2(dx,0))+reflected_at(uv-vec2(dx,0)))*.12;
		rr+=(reflected_at(uv+vec2(0,dy))+reflected_at(uv-vec2(0,dy)))*.16;
		float fresnel=0.040+0.96*pow(1.0-nv,5.0);
		// Low amplitude rough wet film, stronger only inside actual puddles.
		float strength=min(.72,fresnel*wet*(.20+.80*puddle)*(1.0-marking*.90)*1.34);
		// Keep the reflection physically subordinate to the diffuse
		// aggregate unless a real shallow puddle is present. Preserve
		// hue and shape; softly compress isolated intense source samples.
		float peak=max(rr.r,max(rr.g,rr.b));
		rr/=1.0+peak*.075;
		radiance=radiance*(1.0-strength*.60)+rr*strength*(.62+.50*puddle);
	}
	// Brief light trails from the actual moving vehicle lamp records,
	// confined to wet ground. No streak is painted over the battle.
	if(reflection_enabled&&!reduced_quality){
		for(int j=4;j<6;j++){
			vec4 lamp=light_data(j,0),power=light_data(j,1);
			vec2 delta=vec2(wpos.x-lamp.x,wpos.z-lamp.z);
			float along=exp(-pow(delta.x/2.8,2.0)-pow(delta.y/1.65,2.0));
			float fresnel=pow(1.0-nv,2.5);
			radiance+=power.rgb*power.a*along*wet*fresnel*.073;
		}
	}
	if(reflection_enabled && !reduced_quality){
		radiance += drift_reflections(ground, wet, marking, vec2(SCREEN_UV.x,1.0-SCREEN_UV.y), reflection_image);
	}
	float contact=1.0;
	for(int i=0;i<8;i++){
		vec4 v=vehicle_contact[i];
		if(v.z<=0.0){continue;}
		vec2 q=abs(vec2(wpos.x-v.x,wpos.z-v.y))/max(v.zw,vec2(0.1));
		float core=1.0-smoothstep(0.74,1.18,max(q.x,q.y));
		contact*=1.0-core*0.80;
	}
	radiance=passing_road(radiance,wpos,ground,wet);
	radiance*=contact;
	ALBEDO=city_encode(city_air(radiance,wpos,CAMERA_POSITION_WORLD));
}
