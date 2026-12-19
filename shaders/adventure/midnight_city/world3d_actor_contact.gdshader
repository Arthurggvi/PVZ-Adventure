shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/adventure/midnight_city/world3d_road_field.gdshaderinc"
uniform sampler2D scene_light_data : filter_nearest, repeat_disable;
uniform bool enabled=true;
varying vec2 world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,0.0,1.0)).xy;}
void fragment(){
    vec4 c=COLOR;
    if(enabled){
        vec3 p=field_on_deck(world,1.95);
        float route=texelFetch(scene_light_data,ivec2(3,7),0).x;
        vec3 e=field_face(p,route,4);
        float strength=clamp(dot(e,vec3(.2126,.7152,.0722))*.37,0.0,.38);
        c.a=clamp(c.a*(1.10+strength),0.0,1.0);
        c.rgb*=vec3(.85,.90,1.0);
    }
    COLOR=c;
}
