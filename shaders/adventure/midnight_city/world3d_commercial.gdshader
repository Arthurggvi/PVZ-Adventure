shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
#include "res://shaders/adventure/midnight_city/world3d_light.gdshaderinc"
#include "res://shaders/adventure/midnight_city/world3d_cinematic_projection.gdshaderinc"
#include "res://shaders/adventure/midnight_city/world3d_commercial_signal.gdshaderinc"
varying vec3 wpos;
varying vec3 wnorm;
varying flat vec2 media;
varying vec3 frame_color;
void vertex(){
    wpos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
    wnorm=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    media=UV2;
    frame_color=COLOR.rgb;
    POSITION=cinematic_position(wpos,VIEW_MATRIX,PROJECTION_MATRIX,CAMERA_POSITION_WORLD);
}
void fragment(){
    if(reflected_lens(CAMERA_POSITION_WORLD)&&wpos.y<.012){discard;}
    vec3 eye=optical_eye(wpos,CAMERA_POSITION_WORLD);
    int id=int(media.x+.5);
    vec3 n=normalize(wnorm);
    vec3 rgb;
    if(media.y<.5){
        vec4 state=campaign_state(id,2);
        float aspect=state.z;
        rgb=campaign_radiance(id,UV,aspect);
        // LED matrix resolves only in close shots, acrylic remains smooth.
        if(state.w<.5||state.w>3.5&&state.w<4.5){
            vec2 cells=UV*vec2(390.0,190.0);
            float pix=max(fwidth(cells.x),fwidth(cells.y));
            rgb*=mix(.91+.09*smoothstep(.045,.18,min(fract(cells.x),fract(cells.y))),1.0,smoothstep(.22,.90,pix));
        }
        vec2 edge=min(UV,1.0-UV);
        rgb*=.88+.12*smoothstep(0.0,.012,min(edge.x,edge.y));
        float face=max(dot(n,normalize(eye-wpos)),.05);
        rgb*=mix(.62,1.0,pow(face,.36));
    }else if(media.y>1.5){
        // Individual extruded luminous letter faces and neon tubes.
        // Their opaque backing and edges remain metal in the other branch.
        float power=media.y>2.5?3.3:1.55;
        float gain=campaign_state(id,2).y;
        float shimmer=media.y>2.5?.98+.02*sin(commercial_clock*1.4+float(id)):1.0;
        rgb=city_linear(frame_color)*power*gain*shimmer;
    }else{
        // Visible sheet metal housings and real wall brackets, not
        // emissive silhouettes. Shared environment light/atmosphere.
        rgb=city_surface_light(city_linear(frame_color),n,wpos,eye,.51,.55,.82);
        rgb+=city_linear(frame_color)*vec3(.045,.055,.074);
    }
    ALBEDO=city_encode(city_air(rgb,wpos,eye));
}
