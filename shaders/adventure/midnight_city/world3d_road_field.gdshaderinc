// Encoded offline irradiance on the expressway. Periodic X, eight Z samples,
// five directional lobes, two heights. CPU sampler uses the exact same layout.
#ifndef MIDNIGHT_ROAD_FIELD
#define MIDNIGHT_ROAD_FIELD
uniform sampler2D road_irradiance : filter_nearest, repeat_disable;
uniform float city_period=1800.0;
vec3 field_decode(vec3 c){
    // 两张光场均是归一化的 PNG 数据；平方后仍在零到一，q 最大为 16/17.25。
    vec3 q=(c*c)*16.0/17.25;
    return 1.25*q/(1.0-q);
}
// 复用同一片元两层的周期横坐标、纵向格点和插值权重。仍先按各自辐射度解码，再插值。
vec3 field_level(int a,int b,int row,int next,vec2 blend){
    vec3 s0=texelFetch(road_irradiance,ivec2(a,row),0).rgb;
    vec3 s1=texelFetch(road_irradiance,ivec2(b,row),0).rgb;
    vec3 s2=texelFetch(road_irradiance,ivec2(a,next),0).rgb;
    vec3 s3=texelFetch(road_irradiance,ivec2(b,next),0).rgb;
    return mix(mix(field_decode(s0),field_decode(s1),blend.x),mix(field_decode(s2),field_decode(s3),blend.x),blend.y);
}
vec3 field_face(vec3 p,float route,int face){
    int width=textureSize(road_irradiance,0).x;
    float x=fract((p.x-route+city_period*.5)/city_period)*float(width)-.5;
    float z=clamp((p.z+67.0)/27.0,0.0,1.0)*7.0;
    int ix=int(floor(x)),iz=int(floor(z));
    // 周期坐标乘宽度再减半格，左侧格点只会落在 -1 到 width-1。
    int a=ix<0?width-1:ix,b=ix==width-1?0:ix+1;
    int row=face*8+iz;
    int hi=face*8+min(iz+1,7);
    vec2 blend=vec2(fract(x),fract(z));

    // 首先询问近地层是否参与混合，仅在跨层区间读取两层。
    vec3 lower=vec3(0.);
    if(p.y<6.0){
        lower=field_level(a,b,row,hi,blend);
        if(p.y<=1.0){return lower;}
    }
    vec3 upper=field_level(a,b,row+40,hi+40,blend);
    if(p.y>=6.0){return upper;}
    return mix(lower,upper,clamp((p.y-1.0)/5.0,0.0,1.0));
}
// Artistic response of actual sampled directional irradiance.
 // CPU actor_tone uses the same bounded energy curve; no synthetic screen color.
vec3 field_photometric(vec3 energy){
    float peak=max(energy.r,max(energy.g,energy.b));
    return energy/(1.0+peak*.24)*1.32;
}
vec3 field_irradiance(vec3 p,vec3 n,float route){
    vec3 w=abs(n);
    vec3 a=field_face(p,route,n.x>=0.0?0:1);
    vec3 b=field_face(p,route,n.z>=0.0?2:3);
    vec3 c=field_face(p,route,4)*(n.y>=0.0?1.0:.12);
    return (a*w.x+b*w.z+c*w.y)/max(w.x+w.y+w.z,.001);
}
float city_lamp_distribution(vec3 p,vec4 source,float type,vec3 target){
    vec3 delta=source.xyz-p;
    float d=length(delta),r=max(source.w,.1);
    float ratio=d/r;
    float fall=(1.0-smoothstep(.52,1.8,ratio))/(.28+ratio*ratio);
    vec3 ray=-delta/max(d,.001);
    if(type>.5&&type<1.5){
        vec3 aim=normalize(target-source.xyz);
        fall*=smoothstep(.93,.989,dot(ray,aim));
    }else if(type>=2.5){
        // Azimuth of the actual emitter facet, not a universal front plane.
        float angle=type-3.0;
        vec3 normal=vec3(sin(angle),0.0,cos(angle));
        fall*=pow(max(dot(ray,normal),0.0),.65);
    }else if(type>=1.5){
        // Actual luminaire faces down and toward the road from the far curb.
        fall*=smoothstep(.39,.86,dot(ray,normalize(vec3(0,-.57,.82))));
    }
    return fall;
}
vec3 field_on_deck(vec2 s,float h){
    float a=radians(35.0),si=sin(a),co=cos(a);
    vec3 dir=vec3((s.x-711.0)/3100.0,-si+co*(400.0-s.y)/3100.0,-co-si*(400.0-s.y)/3100.0);
    return vec3(0,43,0)+dir*(h-43.0)/min(dir.y,-.001);
}
#endif
