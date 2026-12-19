shader_type spatial;
render_mode unshaded, fog_disabled;
#include "res://shaders/adventure/midnight_city/world3d_light.gdshaderinc"
#include "res://shaders/adventure/midnight_city/world3d_cinematic_projection.gdshaderinc"

uniform sampler2D micro_surface : filter_linear_mipmap, repeat_enable;
varying vec3 wpos;
varying vec3 wnorm;
varying vec2 surface_uv;
varying vec4 surface_color;
varying flat vec2 semantic;

void vertex(){
    wpos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
    wnorm=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    surface_uv=UV;
    surface_color=COLOR;
    semantic=vec2(round(UV2.x),UV2.y);
    baked_local=VERTEX;
    dedicated_light=vec4(0.0,0.0,0.0,1.0);
    POSITION=cinematic_position(wpos,VIEW_MATRIX,PROJECTION_MATRIX,CAMERA_POSITION_WORLD);
}

void fragment(){
    if(reflected_lens(CAMERA_POSITION_WORLD)&&wpos.y<.012){discard;}
    vec3 eye=optical_eye(wpos,CAMERA_POSITION_WORLD);
    vec3 n=normalize(wnorm);
    vec3 v=normalize(eye-wpos);
    float depth=clamp((-wpos.y-18.15)/63.0,0.0,1.0);
    float kind=semantic.x;
    vec3 c=surface_color.rgb;
    vec3 detail=texture(micro_surface,surface_uv*.22).rgb;
    vec3 base=city_linear(c*mix(.82,1.13,detail.r));
    float sky=(.34+.66*max(n.y,0.0))*mix(1.0,.44,depth);
    vec3 result=base*(vec3(.19,.24,.32)*sky+vec3(.036,.034,.032));
    if(kind==81.0){
        // Each pool is registered to the actual 22m pole spacing and the
        // longitudinal/lateral coordinates emitted by the geometry compiler.
        float layer=clamp(round(semantic.y)-1.0,0.0,5.0);
        float halfwidth=layer<.5?7.5:(layer<1.5?5.8:(layer<2.5?5.5:(layer<3.5?6.0:(layer<4.5?5.25:4.4))));
        float longitudinal=abs(mod(surface_uv.x,22.0)-11.0);
        float across=abs(abs(surface_uv.y)-(halfwidth-1.65));
        float pool=exp(-longitudinal*longitudinal/53.0-across*across/15.0);
        vec3 lamp=layer==2.0||layer==4.0||layer==5.0?vec3(1.0,.62,.32):vec3(.52,.76,1.0);
        float wet=smoothstep(.38,.82,detail.g);
        float fresnel=pow(1.0-max(dot(n,v),0.0),3.0);
        result+=base*lamp*pool*2.75+lamp*pool*wet*fresnel*.095;
        result+=base*lamp*.28;
    }else if(kind==82.0){
        result+=base*vec3(.21,.23,.27)*mix(1.0,.44,depth);
    }else if(kind==83.0||kind==87.0||kind==88.0){
        float rim=pow(1.0-max(dot(n,v),0.0),3.0);
        result+=base*vec3(.18,.25,.34)*rim;
    }else if(kind==84.0){
        result=city_linear(c)*mix(3.4,1.9,depth);
    }else if(kind==85.0){
        // Window light is subordinate to traffic light and descends with the
        // structure. No artificial full-screen glow or depth-colored overlay.
        result=city_linear(c)*mix(.40,.19,depth);
    }else if(kind==86.0){
        result*=.23;
    }
    if(wpos.y>-21.0 && kind!=84.0&&kind!=85.0){
        result+=city_surface_ex(base,n,wpos,eye,.75,.07,.93,0.0)*.60;
    }
    float lower_air=exp(-depth*.38);
    result=result*lower_air+vec3(.008,.014,.023)*(1.0-lower_air);
    ALBEDO=city_encode(city_air(result,wpos,eye));
}
