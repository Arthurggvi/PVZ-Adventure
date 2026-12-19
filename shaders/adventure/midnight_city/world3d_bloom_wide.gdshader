shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://shaders/adventure/midnight_city/world3d_radiance.gdshaderinc"
void fragment(){
    vec2 d=1.0/vec2(textureSize(TEXTURE,0));
    vec3 c=rad_sample(TEXTURE,UV)*.20;
    for(int i=0;i<8;i++){
        float a=6.2831853*float(i)/8.0;
        vec2 axis=vec2(cos(a),sin(a));
        c+=rad_sample(TEXTURE,UV+axis*d*5.0)*.065;
        c+=rad_sample(TEXTURE,UV+axis*d*12.0)*.035;
    }
    COLOR=vec4(rad_encode(c),1);
}
