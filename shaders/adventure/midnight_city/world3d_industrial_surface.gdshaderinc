// Shared vehicle/close-industry surface response. The original truck and
// new metalwork use exactly the same physical-scale surface texture and
// wear model; material-specific roughness and wear amount remain distinct.
#ifndef MIDNIGHT_INDUSTRIAL_SURFACE
#define MIDNIGHT_INDUSTRIAL_SURFACE
uniform sampler2D vehicle_surface : filter_linear_mipmap, repeat_enable;

void industrial_surface(vec2 uv,vec3 color,float strength,float is_glass,
    inout vec3 n,inout float rough,float metal,out vec3 base){
    vec3 micro=texture(vehicle_surface,uv*.76).rgb;
    vec3 fine=texture(vehicle_surface,uv*2.90).rgb;
    float grime=smoothstep(.38,.80,micro.g)*smoothstep(.23,.78,rough)*strength;
    float scratch=smoothstep(.12,.36,fine.b)*smoothstep(.21,.70,metal)*strength;
    base=pow(max(color,vec3(0)),vec3(mix(1.,.92,strength)))*(1.+(-.10+micro.r*.18)*strength);
    base=mix(base,base*vec3(.60,.56,.50),grime*.31);
    base=mix(base,vec3(.45,.46,.47),scratch*.22);
    rough=clamp(rough+(micro.g-.5)*.17*strength-scratch*.12-metal*.075*strength,.065,1.);
    // Project the perturbation to the actual tangent plane. Continuous
    // exported curve normals remain continuous under the same fine grain.
    vec3 delta=vec3((fine.r-.5)*.026,(fine.g-.5)*.030,(fine.b-.5)*.026);
    delta-=n*dot(n,delta);
    n=normalize(n+delta*(1.-is_glass)*.72*strength);
}
vec2 industrial_uv(vec3 p,vec3 n){
    vec3 a=abs(n);
    if(a.y>=max(a.x,a.z)){return p.xz;}
    return a.z>a.x?p.xy:p.zy;
}
#endif
