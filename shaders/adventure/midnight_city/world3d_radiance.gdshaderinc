// Encoded radiance is a storage format, not a linear filtering space.
// Decode each texel before interpolation, preserving alpha as coverage.
#include "res://shaders/adventure/midnight_city/world3d_radiance_encoding.gdshaderinc"
vec4 rad_coverage(vec4 c){
	float a=clamp(c.a,0.0,1.0);
	return vec4(rad_decode(clamp(c.rgb/max(a,0.0001),0.0,1.0))*a,a);
}
ivec2 rad_coord(ivec2 p,ivec2 size){return clamp(p,ivec2(0),size-ivec2(1));}
vec3 rad_sample(sampler2D tex,vec2 uv){
	ivec2 size=textureSize(tex,0);
	vec2 p=clamp(uv,vec2(0),vec2(1))*vec2(size)-0.5;
	ivec2 i=ivec2(floor(p));vec2 f=fract(p);
	vec3 a=rad_decode(texelFetch(tex,rad_coord(i,size),0).rgb);
	vec3 b=rad_decode(texelFetch(tex,rad_coord(i+ivec2(1,0),size),0).rgb);
	vec3 c=rad_decode(texelFetch(tex,rad_coord(i+ivec2(0,1),size),0).rgb);
	vec3 d=rad_decode(texelFetch(tex,rad_coord(i+ivec2(1,1),size),0).rgb);
	return mix(mix(a,b,f.x),mix(c,d,f.x),f.y);
}
vec4 rad_sample_coverage(sampler2D tex,vec2 uv){
	ivec2 size=textureSize(tex,0);
	vec2 p=clamp(uv,vec2(0),vec2(1))*vec2(size)-0.5;
	ivec2 i=ivec2(floor(p));vec2 f=fract(p);
	vec4 a=rad_coverage(texelFetch(tex,rad_coord(i,size),0));
	vec4 b=rad_coverage(texelFetch(tex,rad_coord(i+ivec2(1,0),size),0));
	vec4 c=rad_coverage(texelFetch(tex,rad_coord(i+ivec2(0,1),size),0));
	vec4 d=rad_coverage(texelFetch(tex,rad_coord(i+ivec2(1,1),size),0));
	return mix(mix(a,b,f.x),mix(c,d,f.x),f.y);
}
