shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://shaders/adventure/midnight_city/world3d_radiance.gdshaderinc"
// Broad veiling glare and soft horizontal optical streaks. Directional
// motion has already been captured in the source's three exposures.
vec3 at(sampler2D tex,vec2 p){
    if(any(lessThan(p,vec2(0.)))||any(greaterThan(p,vec2(1.)))){return vec3(0.);}
    return rad_sample(tex,p);
}
void fragment(){
    vec2 d=1./vec2(textureSize(TEXTURE,0));
    vec3 c=at(TEXTURE,UV)*.18;
    for(int i=0;i<8;i++){
        float a=6.2831853*float(i)/8.;
        vec2 v=vec2(cos(a),sin(a));
        c+=at(TEXTURE,UV+v*d*5.)*.0625;
        c+=at(TEXTURE,UV+v*d*11.)*.02875;
    }
    c+=(at(TEXTURE,UV+vec2(d.x*18.,0.))+at(TEXTURE,UV-vec2(d.x*18.,0.)))*.045;
    COLOR=vec4(rad_encode(c),1.);
}
