shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, blend_mix, depth_draw_never;
#include "res://shaders/adventure/midnight_city/world3d_light.gdshaderinc"
#include "res://shaders/adventure/midnight_city/world3d_cinematic_projection.gdshaderinc"
#include "res://shaders/adventure/midnight_city/world3d_media_reflection.gdshaderinc"
uniform int precinct_half=0;
uniform float precinct_split_z=-80.0;
varying vec3 wpos;
varying vec3 wnorm;
varying vec3 pane_tint;
void vertex(){
    wpos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
    wnorm=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    pane_tint=COLOR.rgb;
    POSITION=cinematic_position(wpos,VIEW_MATRIX,PROJECTION_MATRIX,CAMERA_POSITION_WORLD);
}
void fragment(){
    if(precinct_half==1&&wpos.z>=precinct_split_z){discard;}
    if(precinct_half==2&&wpos.z<precinct_split_z){discard;}
    if(reflected_lens(CAMERA_POSITION_WORLD)&&wpos.y<.012){discard;}
    vec3 eye=optical_eye(wpos,CAMERA_POSITION_WORLD);
    vec3 n=normalize(wnorm),v=normalize(eye-wpos);
    float grazing=pow(1.0-abs(dot(n,v)),4.0);
    if(!precinct_enabled){
        float edge=smoothstep(.02,.23,abs(n.z));
        vec3 rgb=vec3(.058,.092,.13)+vec3(.20,.32,.47)*grazing;
        ALBEDO=city_encode(city_air(rgb,wpos,eye));
        ALPHA=.12+.32*grazing*edge;
    }else{
        // Laminated glass: reflected direction samples the actual spatial
        // field, and bright nearby moving signs contribute specular glints.
        if(dot(n,v)<0.0){n=-n;}
        vec3 ref=reflect(-v,n);
        float fresnel=.045+.955*pow(1.0-clamp(dot(n,v),0.0,1.0),5.0);
        vec3 reflected=vec3(.018,.026,.038)+precinct_photometric(
            precinct_directional(wpos,ref,light_data(3,7).x))*.36;
        reflected+=media_surface_reflection(wpos,ref,.14)*.78;
        int count=int(light_data(0,7).x+.5);
        for(int i=0;i<10;i++){
            if(i>=count){break;}
            vec4 lamp=light_data(i,0),power=light_data(i,1);
            vec3 delta=lamp.xyz-wpos;
            float d=max(length(delta),.1);
            float align=pow(max(dot(ref,delta/d),0.0),24.0);
            float fall=city_lamp_distribution(wpos,lamp,light_data(i,2).w,light_data(2,7).xyz);
            reflected+=power.rgb*power.a*align*fall*.33;
        }
        // Thin optical sheet: separate small absorption from Fresnel
        // reflection. No grey ambient veil on the transmitted battle.
        float alpha=clamp(.023+fresnel*.39,.023,.413);
        vec3 tint=city_linear(mix(vec3(.22,.25,.27),pane_tint,.38));
        vec3 rgb=(tint*.018+reflected*fresnel*.65)/max(alpha,.023);
        ALBEDO=city_encode(city_air(rgb,wpos,eye));
        ALPHA=alpha;
    }
}
