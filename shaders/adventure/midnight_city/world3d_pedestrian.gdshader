shader_type spatial;
render_mode unshaded, fog_disabled;
#include "res://shaders/adventure/midnight_city/world3d_light.gdshaderinc"
#include "res://shaders/adventure/midnight_city/world3d_cinematic_projection.gdshaderinc"
uniform float city_clock=0.0;
uniform bool escalator_mode=false;
varying vec3 wpos;
varying vec3 wnorm;
varying vec3 albedo;
varying float lamp_seed;
varying float rider_coverage;
void vertex(){
    vec3 p=VERTEX;
    vec3 n=NORMAL;
    float phase=INSTANCE_CUSTOM.x;
    float path=INSTANCE_CUSTOM.y*64.0;
    float speed=(INSTANCE_CUSTOM.z-.5)*5.0;
    float style=INSTANCE_CUSTOM.w*5.0;
    float time=reduced_quality?0.0:city_clock;
    // Each independently phased pedestrian has a bounded, reversible
    // walk along its own actual floor path. No navigation or collision.
    float walk=step(.03,abs(speed))*step(.06,path);
    float t=mod(phase*2.0+time*speed/max(path,.1),2.0);
    float travel=(1.0-abs(t-1.0))*path*walk;
    float dir=(t<1.0?1.0:-1.0)*sign(speed);
    dir=mix(1.0,dir,walk);
    float gait=time*abs(speed)*6.9+phase*37.0;
    float swing=sin(gait)*.43*walk;
    float part=UV2.x;
    float hip=part<2.5?.80:1.32;
    float angle=(part==1.0||part==4.0?swing:-swing);
    if(part>.5&&part<4.5){
        vec2 q=p.xy-vec2(0.0,hip);
        float c=cos(angle),s=sin(angle);
        mat2 rot=mat2(vec2(c,-s),vec2(s,c));
        p.xy=rot*q+vec2(0.0,hip);
        n.xy=rot*n.xy;
    }
    p.y+=abs(sin(gait))*.037*walk*step(.56,p.y);
    // Turn naturally at an endpoint, keeping the silhouette vertical.
    p.xz*=dir;n.xz*=dir;
    rider_coverage=1.0;
    if(escalator_mode){
        float direction=INSTANCE_CUSTOM.y>.5?1.0:-1.0;
        float f=fract(phase+time*.052*direction);
        p=VERTEX;
        n=NORMAL;
        p.xz*=direction;n.xz*=direction;
        p.y+=1.12+10.36*f;
        p.z+=8.65-12.65*f;
        travel=0.0;
        rider_coverage=smoothstep(.0,.06,f)*(1.0-smoothstep(.94,1.0,f));
    }
    wpos=(MODEL_MATRIX*vec4(p,1.0)).xyz;
    wpos.x+=travel;
    wnorm=normalize(MODEL_NORMAL_MATRIX*n);
    vec3 palette=mix(vec3(.68,.83,1.0),vec3(1.20,.77,.62),fract(style*.618));
    albedo=COLOR.rgb*palette;
    lamp_seed=phase;
    POSITION=cinematic_position(wpos,VIEW_MATRIX,PROJECTION_MATRIX,CAMERA_POSITION_WORLD);
}
void fragment(){
    if(reflected_lens(CAMERA_POSITION_WORLD)&&wpos.y<.012){discard;}
    if(escalator_mode&&rider_coverage<.99&&city_hash(floor(FRAGCOORD.xy))>rider_coverage){discard;}
    vec3 n=normalize(wnorm),eye=optical_eye(wpos,CAMERA_POSITION_WORLD);
    // The silhouettes remain subordinate to architecture. Interior
    // glazing and platform light give a low, directional visible edge.
    vec3 rgb=city_surface_light(city_linear(albedo),n,wpos,eye,.8,.02,.88);
    rgb+=city_linear(albedo)*(.25+.12*max(n.y,0.0));
    rgb+=vec3(.065,.075,.092)*pow(max(dot(n,vec3(.2,.48,.85)),0.0),2.0);
    ALBEDO=city_encode(city_air(rgb,wpos,eye));
}
