shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, blend_mix, depth_draw_never;
#include "res://shaders/adventure/midnight_city/world3d_light.gdshaderinc"
#include "res://shaders/adventure/midnight_city/world3d_cinematic_projection.gdshaderinc"
uniform sampler2D portrait_open : filter_linear_mipmap, repeat_disable;
uniform sampler2D portrait_closed : filter_linear_mipmap, repeat_disable;
uniform float city_clock=0.0;
uniform vec2 holo_size=vec2(23.0,40.0);
uniform bool neon_projection=false;
uniform float phase_offset=0.0;
varying vec3 wpos;
varying vec3 wnorm;
varying float turn;
void vertex(){
    vec3 p=VERTEX;
    float t=(reduced_quality?0.0:city_clock)+phase_offset;
    float head=neon_projection?smoothstep(.22,.34,UV.y)*(1.0-smoothstep(.64,.77,UV.y)):smoothstep(.32,.48,UV.y)*(1.0-smoothstep(.78,.94,UV.y));
    float yaw=sin(t*.42)*.25+sin(t*.17)*.075;
    float c=cos(yaw*head),s=sin(yaw*head);
    // Head swivels on the relief surface; shoulders retain their position.
    p.xz=mat2(vec2(c,-s),vec2(s,c))*p.xz;
    float edge=smoothstep(.18,.49,abs(UV.x-.5));
    float hair=smoothstep(.49,.82,UV.y)*edge;
    p.x+=sin(t*1.4+UV.y*5.0+UV.x*4.0)*hair*.73;
    p.z+=sin(t*.94+UV.y*6.0)*hair*.62;
    p.y+=sin(t*.7)*.20*(1.0-UV.y);
    turn=yaw;
    wpos=(MODEL_MATRIX*vec4(p,1.0)).xyz;
    wnorm=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    POSITION=cinematic_position(wpos,VIEW_MATRIX,PROJECTION_MATRIX,CAMERA_POSITION_WORLD);
}
void fragment(){
    if(reflected_lens(CAMERA_POSITION_WORLD)&&wpos.y<.012){discard;}
    float t=(reduced_quality?0.0:city_clock)+phase_offset;
    vec2 uv=UV;
    // Slow asymmetric facial parallax, independently moving lower hair.
    float head=neon_projection?smoothstep(.22,.34,uv.y)*(1.0-smoothstep(.64,.77,uv.y)):smoothstep(.32,.48,uv.y)*(1.0-smoothstep(.78,.94,uv.y));
    uv.x+=turn*.062*head*sin(uv.x*3.14159);
    uv.x+=sin(t*1.1+uv.y*7.0)*.005*smoothstep(.2,.49,abs(uv.x-.5))*smoothstep(.51,.83,uv.y);
    float b=mod(t+1.65,5.1);
    float blink=smoothstep(0.0,.075,b)*(1.0-smoothstep(.12,.24,b));
    vec4 a=mix(texture(portrait_open,uv),texture(portrait_closed,uv),blink);
    if(!reduced_quality){
        float shift=light_data(5,7).x/max(holo_size.x,1.0)*.32;
        vec4 l=mix(texture(portrait_open,uv-vec2(shift,0)),texture(portrait_closed,uv-vec2(shift,0)),blink);
        vec4 r=mix(texture(portrait_open,uv+vec2(shift,0)),texture(portrait_closed,uv+vec2(shift,0)),blink);
        float cov=a.a*.72+(l.a+r.a)*.14;
        a.rgb=(a.rgb*a.a*.72+(l.rgb*l.a+r.rgb*r.a)*.14)/max(cov,.001);
        a.a=cov;
    }
    if(a.a<.013){discard;}
    vec2 px=1.0/vec2(textureSize(portrait_open,0));
    float left=texture(portrait_open,uv-vec2(px.x*2.0,0)).a;
    float right=texture(portrait_open,uv+vec2(px.x*2.0,0)).a;
    float outline=clamp(abs(left-right)*.9,0.0,1.0);
    float scan=sin(uv.y*720.0-t*2.4)*.5+.5;
    float resolve=1.0-smoothstep(.55,1.5,fwidth(uv.y)*115.0);
    float sweep=exp(-pow((uv.y-fract(t*.082))/.035,2.0));
    vec3 art=city_linear(a.rgb);
    vec3 tint=mix(vec3(.72,.86,1.2),vec3(1.22,.58,.91),smoothstep(.08,.90,uv.x));
    if(neon_projection){
        tint=mix(vec3(.48,.78,1.48),vec3(1.32,.40,1.12),smoothstep(.04,.97,uv.x));
    }
    vec3 rgb=(art*(neon_projection?1.8:1.25)+.045)*tint;
    rgb+=vec3(.24,.56,.94)*outline*.42+vec3(.10,.18,.36)*sweep*.20;
    rgb*=.97+.03*scan*resolve;
    float cutoff=1.0-smoothstep(.84,1.0,uv.y)*.78;
    // Solid face detail, lighter extremities: avoid a uniformly faded
    // billboard, while letting the original facade show through edges.
    float face_core=exp(-pow((uv.x-.51)/.34,2.0)-pow((uv.y-(neon_projection?.51:.67))/.22,2.0));
    float opacity=a.a*cutoff*(.55+.29*face_core+.055*scan*resolve+.06*sweep);
    vec3 eye=optical_eye(wpos,CAMERA_POSITION_WORLD);
    ALBEDO=city_encode(city_air(rgb,wpos,eye));
    ALPHA=clamp(opacity,0.0,.91);
}
