// One bounded batched, world-space wake, with physical tire contact and city irradiance.
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;
#include "res://shaders/adventure/midnight_city/world3d_light.gdshaderinc"
uniform float rain_amount=0.0;
uniform float wetness=0.0;
uniform float weather_clock=0.0;
varying vec3 wpos;
varying vec4 instance_info;
void vertex(){
	wpos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	instance_info=INSTANCE_CUSTOM;
}
float h(vec2 x){return fract(sin(dot(x,vec2(127.1,311.7)))*43758.5453);}
float n2(vec2 p){
	vec2 i=floor(p),f=fract(p);f=f*f*(3.0-2.0*f);
	return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+1.0),f.x),f.y);
}
void fragment(){
	float x=UV.x,y=UV.y-.5;
	float plume=exp(-pow(y/(.10+.35*x),2.0));
	float life=smoothstep(0.0,.07,x)*(1.0-smoothstep(.40,1.0,x));
	vec2 p=vec2(x*7.0-weather_clock*(2.9+instance_info.x),y*5.5+instance_info.y*17.0);
	float mist=n2(p)*.57+n2(p*2.65+4.8)*.43;
	float curl=smoothstep(.26,.79,mist);
	float alpha=plume*life*curl*instance_info.x*rain_amount*wetness*.47;
	vec3 light=field_photometric(field_face(wpos,light_data(3,7).x,4));
	vec3 col=vec3(.24,.32,.42)+sqrt(max(light,vec3(0)))*.36;
	ALBEDO=city_encode(col);
	ALPHA=clamp(alpha,0.0,.38);
}
