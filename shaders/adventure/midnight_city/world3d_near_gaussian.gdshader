shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://shaders/adventure/midnight_city/world3d_radiance.gdshaderinc"
// Energy-normalized separable Gaussian. Filtering takes place in decoded
// scene radiance, never in the compressed storage format.
uniform vec2 axis=vec2(1.,0.);
uniform float radius=1.;
vec3 get_light(sampler2D tex,vec2 p){
    if(any(lessThan(p,vec2(0.)))||any(greaterThan(p,vec2(1.)))){return vec3(0.);}
    return rad_sample(tex,p);
}
void fragment(){
    vec2 d=axis*radius/vec2(textureSize(TEXTURE,0));
    vec3 c=get_light(TEXTURE,UV)*.227027;
    c+=(get_light(TEXTURE,UV+d*1.384615)+get_light(TEXTURE,UV-d*1.384615))*.316216;
    c+=(get_light(TEXTURE,UV+d*3.230769)+get_light(TEXTURE,UV-d*3.230769))*.070270;
    COLOR=vec4(rad_encode(c),1.);
}
