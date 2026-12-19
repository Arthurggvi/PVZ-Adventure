// Bounded real media-face specular proxy. These rectangles and their
// orientation come from the same compiled emitter geometry, and the
// reflected pixels use the real campaign timeline/atlas. Not a cubemap
// or screen-space painted streak. Directional baked environment remains
// the diffuse/rough reflection fallback.
#ifndef MIDNIGHT_MEDIA_REFLECTION
#define MIDNIGHT_MEDIA_REFLECTION
#include "res://shaders/adventure/midnight_city/world3d_commercial_signal.gdshaderinc"
uniform bool media_reflection_enabled=false;
vec3 media_surface_reflection(vec3 p,vec3 r,float rough){
    if(reduced_quality||!media_reflection_enabled){return vec3(0.);}
    int count=int(light_data(9,7).y+.5);
    float best=0.;
    vec3 result=vec3(0.);
    vec2 hit_uv=vec2(.5);
    int id=-1;
    float aspect=1.;
    vec4 meta=vec4(0.);
    float strength=0.;
    vec3 target=vec3(0.);
    for(int i=0;i<6;i++){
        if(i>=count){break;}
        vec4 a=light_data(i,10),b=light_data(i,11);
        vec3 normal=vec3(b.x,0.,b.y);
        float front=-dot(r,normal);
        if(front<.035){continue;}
        float t=dot(p-a.xyz,normal)/front;
        if(t<.18||t>260.){continue;}
        vec3 q=p+r*t-a.xyz;
        vec3 right=vec3(normal.z,0.,-normal.x);
        vec2 size=max(b.zw,vec2(.1));
        vec2 uv=vec2(dot(q,right)/size.x+.5,.5-q.y/size.y);
        // Roughness broadens the angular footprint without stretching
        // the actual screen image over the entire vehicle.
        vec2 spread=clamp(vec2(t*rough*rough*.15)/size,vec2(.012),vec2(.36));
        vec2 edge=abs(uv-.5);
        vec2 cover=1.-smoothstep(vec2(.5)-spread,vec2(.5)+spread,edge);
        float weight=cover.x*cover.y*sqrt(front)/(1.+t*.0025);
        if(weight>best){
            best=weight;id=int(a.w+.5);hit_uv=clamp(uv,vec2(.003),vec2(.997));
            aspect=size.x/size.y;meta=light_data(i,12);target=a.xyz+r*.02;
            strength=weight;
        }
    }
    if(id<0||best<.001){return result;}
    // Planar ad faces are exact; split/curved faces use their calibrated
    // mean rather than claiming an exact reflected panoramic image.
    vec3 signal=meta.w>.5?campaign_radiance(id,hit_uv,aspect):meta.rgb;
    float diffuse_mix=smoothstep(.16,.67,rough);
    result=mix(signal,meta.rgb,diffuse_mix)*strength;
    return result;
}
#endif
