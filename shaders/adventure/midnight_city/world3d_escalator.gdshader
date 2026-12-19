shader_type spatial;
render_mode unshaded, fog_disabled;
#include "res://shaders/adventure/midnight_city/world3d_light.gdshaderinc"
#include "res://shaders/adventure/midnight_city/world3d_cinematic_projection.gdshaderinc"
uniform float city_clock=0.0;
varying vec3 wpos;
varying vec3 wnorm;
varying vec3 col;
varying float stripe;
void vertex(){
    vec3 p=VERTEX;
    float t=reduced_quality?0.0:city_clock;
    // Moving horizontal treads travel along the real inclined rails.
    float direction=INSTANCE_CUSTOM.y>.5?1.0:-1.0;
    float f=fract(INSTANCE_CUSTOM.x+t*.052*direction);
    p.y+=1.02+10.36*f;p.z+=8.65-12.65*f;
    wpos=(MODEL_MATRIX*vec4(p,1.0)).xyz;
    wnorm=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    col=COLOR.rgb;stripe=UV2.x;
    POSITION=cinematic_position(wpos,VIEW_MATRIX,PROJECTION_MATRIX,CAMERA_POSITION_WORLD);
}
void fragment(){
    if(reflected_lens(CAMERA_POSITION_WORLD)&&wpos.y<.012){discard;}
    vec3 eye=optical_eye(wpos,CAMERA_POSITION_WORLD);
    vec3 rgb=city_surface_light(city_linear(col),normalize(wnorm),wpos,eye,.62,.48,.87);
    rgb+=city_linear(col)*(.12+stripe*.24);
    ALBEDO=city_encode(city_air(rgb,wpos,eye));
}
