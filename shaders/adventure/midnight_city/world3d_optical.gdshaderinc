// Rectilinear city/board registration. The physical road-edge line is
// matched analytically by both calibrated cameras; preserve straight lines.
// All resampling operates on decoded radiance rather than encoded values.
#include "res://shaders/adventure/midnight_city/world3d_radiance.gdshaderinc"
uniform sampler2D city_image : filter_nearest, repeat_disable;
uniform float city_fraction=0.55;
uniform bool city_supersample=true;
uniform float exposure=1.12;
vec3 optical_decode(vec3 c){return rad_decode(c);}
vec3 optical_encode(vec3 c){return rad_encode(c);}
vec2 city_project_uv(vec2 uv){
	return vec2(clamp(uv.x,0.0,1.0),clamp(uv.y/city_fraction,0.0,1.0));
}
vec3 composite_scene(sampler2D local_tex,vec2 uv){
    return rad_sample_coverage(local_tex,clamp(uv,vec2(0),vec2(1))).rgb;
}
vec3 optical_highlight(vec3 c){
    float peak=max(c.r,max(c.g,c.b));
    return c*smoothstep(1.05,3.4,peak);
}
vec3 optical_scatter(vec3 radiance,vec3 local_halo,vec3 broad_halo,vec3 horizontal,float gain){
    float peak=max(radiance.r,max(radiance.g,radiance.b));
    float core=smoothstep(1.3,7.2,peak);
    return (local_halo*.20+broad_halo*.205+horizontal*.034)*gain*(1.0-.27*core)
        +broad_halo*vec3(.031,.010,.004)*gain;
}
vec3 film_display(vec3 radiance,vec2 uv,bool grade){
	vec3 x=max(radiance*exposure,vec3(0));
	float lum=dot(x,vec3(.2126,.7152,.0722));
	float peak=max(x.r,max(x.g,x.b));
	// Luminance shoulder preserves bright source colour and separates the
    // intense emitter core from its colored fringe. No screen-wide tint.
    vec3 per=(x*(2.51*x+.03))/(x*(2.43*x+.59)+.14);
    float mapped_l=(lum*(2.51*lum+.03))/(lum*(2.43*lum+.59)+.14);
    vec3 chroma=x*(mapped_l/max(lum,.0001));
    float peak_map=max(chroma.r,max(chroma.g,chroma.b));
    chroma/=max(peak_map,1.0);
    // Convert scene radiance into the display-referred native battle
    // canvas. The common camera finish occurs AFTER the combat composite.
    // FX OFF keeps a readable tone map without the common optical pass.
    // Shoulder depends on source energy. Saturated LED artwork retains
    // chromatic detail; only extremely energetic lamp cores go neutral.
    vec3 mapped=mix(chroma,per,mix(.37,.48,smoothstep(.16,1.2,lum)));
    mapped*=mix(.65,1.0,smoothstep(.008,.18,lum));
    float neutral=smoothstep(7.0,31.0,peak)*.29;
    mapped=mix(mapped,vec3(max(mapped.r,max(mapped.g,mapped.b))),neutral);

	return pow(clamp(mapped,0.0,1.0),vec3(1.0/2.2));
}
