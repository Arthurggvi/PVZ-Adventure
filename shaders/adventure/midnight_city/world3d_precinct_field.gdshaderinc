// Metric high-altitude directional transport; same companding as the road
// field, separate sampling range. No screen-relative or clamped road light.
#ifndef MIDNIGHT_PRECINCT_FIELD
#define MIDNIGHT_PRECINCT_FIELD
uniform sampler2D precinct_irradiance : filter_nearest, repeat_disable;
uniform bool precinct_enabled=false;
const int PRECINCT_NZ=17;
const int PRECINCT_NY=5;
const float PRECINCT_Y0=8.0;
const float PRECINCT_Y1=24.0;
const float PRECINCT_Z0=-96.0;
const float PRECINCT_Z1=-8.0;
vec3 precinct_level(vec3 p,float route,int face,int level){
    int width=textureSize(precinct_irradiance,0).x;
    float x=fract((p.x-route+city_period*.5)/city_period)*float(width)-.5;
    float z=clamp((p.z-PRECINCT_Z0)/(PRECINCT_Z1-PRECINCT_Z0),0.0,1.0)*float(PRECINCT_NZ-1);
    int ix=int(floor(x)),iz=int(floor(z));
    int a=(ix+width)%width,b=(ix+width+1)%width;
    int row=(level*6+face)*PRECINCT_NZ+iz;
    int next=(level*6+face)*PRECINCT_NZ+min(iz+1,PRECINCT_NZ-1);
    vec3 s0=field_decode(texelFetch(precinct_irradiance,ivec2(a,row),0).rgb);
    vec3 s1=field_decode(texelFetch(precinct_irradiance,ivec2(b,row),0).rgb);
    vec3 s2=field_decode(texelFetch(precinct_irradiance,ivec2(a,next),0).rgb);
    vec3 s3=field_decode(texelFetch(precinct_irradiance,ivec2(b,next),0).rgb);
    return mix(mix(s0,s1,fract(x)),mix(s2,s3,fract(x)),fract(z));
}
vec3 precinct_face(vec3 p,float route,int face){
    float y=clamp((p.y-PRECINCT_Y0)/(PRECINCT_Y1-PRECINCT_Y0),0.0,1.0)*float(PRECINCT_NY-1);
    int a=int(floor(y)),b=min(a+1,PRECINCT_NY-1);
    return mix(precinct_level(p,route,face,a),precinct_level(p,route,face,b),fract(y));
}
vec3 precinct_directional(vec3 p,vec3 direction,float route){
    vec3 w=abs(direction);
    vec3 a=precinct_face(p,route,direction.x>=0.0?0:1);
    vec3 b=precinct_face(p,route,direction.z>=0.0?2:3);
    vec3 c=precinct_face(p,route,direction.y>=0.0?4:5);
    return (a*w.x+b*w.z+c*w.y)/max(w.x+w.y+w.z,.001);
}
// The high-altitude field has sources within a few metres of the
// receiver. A bounded chroma-preserving shoulder prevents nearby large
// emitters from flattening a whole metal surface while retaining dim bounce.
vec3 precinct_photometric(vec3 energy){
    float peak=max(energy.r,max(energy.g,energy.b));
    return energy*1.32/(1.0+peak*.24+max(peak-.48,0.0)*.32);
}
float precinct_zone(vec3 p){
    return smoothstep(5.0,8.0,p.y)*(1.0-smoothstep(24.0,28.0,p.y))
        *smoothstep(-101.0,-96.0,p.z)*(1.0-smoothstep(-8.0,-4.0,p.z));
}
#endif
