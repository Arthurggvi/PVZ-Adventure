// 各跨先后通电，材料随车灯和开口反光。均在场景内直接投影，包含道路镜像。
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
#include "res://shaders/adventure/midnight_city/world3d_radiance_encoding.gdshaderinc"
varying vec3 p;
varying vec3 world;
varying vec3 normal;
varying vec3 lacquer;
varying float neon;
void vertex(){
    p=VERTEX;
    world=(MODEL_MATRIX*vec4(p,1.)).xyz;
    normal=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    lacquer=pow(max(COLOR.rgb,vec3(.0)),vec3(2.15));
    neon=UV.x;
}
void fragment(){
    if(CAMERA_POSITION_WORLD.y<0. && world.y<.01){discard;}
    float reach=1.-smoothstep(4.,37.,abs(world.x));
    float bevel=.5+.5*sin(p.x*.7854+world.y*.14);
    float panel=.5+.5*cos(p.x*1.57);
    vec3 cue=mix(vec3(.21,.014,.82),vec3(.004,.57,.93),panel*panel);
    float light=.062+.31*bevel+.49*abs(normal.y);
    vec3 paint=lacquer*light+cue*(.016+.084*panel+.08*abs(normal.x));
    float chase=.22+.78*exp(-abs(world.x-3.)*.142);
    float cut=1.-smoothstep(2.,9.,min(p.x,128.-p.x));
    vec3 neon_light=neon*lacquer*(.36+chase*1.33);
    // 入口只有翼板朝开口的掠射面接天光，背光面保留深色金属质感。
    float rim=cut*reach*(.08+.74*max(normal.y,0.)+.19*abs(normal.x));
    ALBEDO=rad_encode(paint+neon_light+vec3(.097,.153,.247)*rim);
}
