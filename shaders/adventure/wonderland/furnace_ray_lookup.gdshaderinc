// Two finite-distance Schwarzschild crossings; secondary table is cropped offline.
uniform sampler2D lens0 : filter_nearest, repeat_disable;
uniform sampler2D lens1 : filter_nearest, repeat_disable;
uniform vec4 lens1_region=vec4(0.,0.,1.,1.);
vec4 secondary_ray(vec2 uv){
    vec2 p=(uv-lens1_region.xy)/lens1_region.zw;
    if(any(lessThan(p,vec2(0.)))||any(greaterThanEqual(p,vec2(1.))))return vec4(0.);
    return texture(lens1,p);
}
