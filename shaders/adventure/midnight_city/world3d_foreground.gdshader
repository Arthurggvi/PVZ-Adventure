shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://shaders/adventure/midnight_city/world3d_optical.gdshaderinc"
uniform sampler2D under_scene : hint_screen_texture, filter_nearest, repeat_disable;
uniform sampler2D shutter_center : filter_nearest, repeat_disable;
uniform sampler2D shutter_before : filter_nearest, repeat_disable;
uniform sampler2D shutter_after : filter_nearest, repeat_disable;
uniform float shutter_uv=.006;
uniform bool motion_enabled=true;
uniform float halation_gain=1.0;
// Separate near-lens optical response: strong but generated exclusively
// from actual near scene radiance. HUD is composed later.
uniform sampler2D near_soft : filter_nearest, repeat_disable;
uniform sampler2D near_wide : filter_nearest, repeat_disable;
uniform bool near_optics_enabled=true;
uniform float near_glare_gain=3.8;

vec4 sample_open(sampler2D tex,vec2 p){
	if(any(lessThan(p,vec2(0)))||any(greaterThan(p,vec2(1)))){return vec4(0);}
	return rad_sample_coverage(tex,p);
}
vec4 exposure_segment(sampler2D tex,vec2 p,vec2 d){
	// Samples of the continuous shutter segment at equal time spacing.
	return (sample_open(tex,p-d)+sample_open(tex,p)+sample_open(tex,p+d))/3.0;
}
void fragment(){
	vec4 c;
	if(motion_enabled){
		// Three actual spatial sub-exposures. Average linear radiance and
		// premultiplied coverage, not RGB of transparent background texels.
		vec2 d=vec2(shutter_uv,0);
		vec4 before=exposure_segment(shutter_before,UV,d*.32);
		vec4 after=exposure_segment(shutter_after,UV,d*.32);
		vec4 center=sample_open(shutter_center,UV);
		// Reuse the exact centre sample already required for core coverage.
		vec4 middle=(sample_open(shutter_center,UV-d*.32)+center+sample_open(shutter_center,UV+d*.32))/3.0;
		vec4 integrated=before*.24+middle*.52+after*.24;
		// Anchor the solid body in the actual center exposure. A single
		// side sample is only a swept edge, never a second full silhouette.
		float core=smoothstep(.25,.94,center.a);
		float tail=integrated.a*.52;
		float coverage=mix(tail,center.a,core);
		vec3 current=center.rgb/max(center.a,.0001);
		vec3 sweep=integrated.rgb/max(integrated.a,.0001);
		vec3 rgb=mix(sweep,current,core*.91);
		c=vec4(rgb*coverage,coverage);
	}else{
		c=rad_sample_coverage(shutter_center,UV);
	}
    // The battle is display-referred. Tone-map the opaque shutter body,
    // then apply lens scatter across *both* covered and uncovered pixels.
    // Never use the silhouette alpha as an attenuation of optical glare.
    vec3 radiance=c.rgb/max(c.a,.0001);
    vec3 soft=vec3(0.),wide=vec3(0.);
    if(near_optics_enabled){
        soft=rad_sample(near_soft,UV);
        wide=rad_sample(near_wide,UV);
    }
    vec3 glare=(soft*1.30+wide*1.95)*near_glare_gain*halation_gain;
    float peak=max(glare.r,max(glare.g,glare.b));
    if(c.a<.0005&&peak<.0005){discard;}
    vec3 underneath=pow(clamp(texture(under_scene,SCREEN_UV).rgb,0.0,1.0),vec3(2.2));
    vec3 foreground=pow(film_display(radiance,UV,true),vec3(2.2));
    vec3 result=mix(underneath,foreground,clamp(c.a,0.0,1.0));
    // Chromatic veiling glare with a bounded film shoulder. The bright
    // source briefly loses sharp local contrast as its halo sweeps by.
    // Color is derived from the source; no scripted full-screen flash.
    if(peak>.0001){
        vec3 tint=glare/peak;
        float veil=1.0-exp(-peak*.78);
        vec3 luminous=mix(tint,vec3(1.),smoothstep(.70,5.5,peak)*.32);
        result=mix(result,luminous,veil*.86);
        result+=(1.-result)*tint*veil*.18;
    }
    COLOR=vec4(pow(clamp(result,0.0,1.0),vec3(1.0/2.2)),1.0);
}
