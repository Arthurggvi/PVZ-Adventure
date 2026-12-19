// 雨中的公共投影，几何分段与 build_run.py 对应。横纹和星图在同一张曲面上滑动。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
#include "res://shaders/adventure/midnight_city/world3d_radiance_encoding.gdshaderinc"
uniform float seconds;
uniform float presence;
varying vec3 skin;
varying vec3 world;
varying vec3 facing;
varying flat float organ;

void vertex(){
    vec3 p=VERTEX;
    skin=p;
    organ=UV2.x;
    float t=seconds*2.47;
    float bend=smoothstep(-3.1,8.,p.x);
    float beat=t-p.x*.389;
    if(organ>3.5){
        p.x+=.62*sin(seconds+p.z*16.);
        p.y+=.51*cos(beat+p.z*27.);
    }else if(abs(organ-1.)<.5){
        p.y+=1.09*sin(beat-.3)*UV.x*UV.x;
        p.x+=.31*cos(beat)*UV.x;
    }
    p.y+=1.37*bend*sin(beat)+.12*cos(t*.67);
    p.z+=.76*bend*cos(beat*.71);
    VERTEX=p;
    world=(MODEL_MATRIX*vec4(p,1.)).xyz;
    facing=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
float dust_hash(vec2 p){
    vec3 a=fract(p.xyx*vec3(.1031,.11369,.13787));
    a+=dot(a,a.yzx+19.19);
    return fract((a.x+a.y)*a.z);
}
void fragment(){
    vec3 sight=normalize(CAMERA_POSITION_WORLD-world);
    float rim=pow(1.-abs(dot(sight,normalize(facing))),2.31);
    float a=UV.x;
    float u=UV.y;
    float t=seconds;
    float trail=sin(skin.y*360.+skin.x*2.1+seconds*4.);
    float scan=.83+.17*cos((world.y-world.z*.61)*68.+t*5.);
    float wave=.5+.5*sin(14.*a-2.15*t+u*3.);
    float lift=exp(-abs(fract(a*.78-t*.185)-.55)*31.);
    vec3 teal=mix(vec3(.005,.25,.89),vec3(.018,.97,1.42),wave);
    float opacity=.0;
    vec3 lit=teal;
    if(organ<.5){
        if(dot(sight,facing)<.0){discard;}
        float throat=(1.-smoothstep(-3.2,-.12,skin.x))*(1.-smoothstep(-.33,-.18,skin.y));
        float furrows=.5+.5*sin((u+skin.x*.008)*322.);
        float back=smoothstep(-.34,1.37,skin.y);
        float jaw_y=.31-.153*(skin.x+8.)-.36*exp(-pow(abs(skin.x+5.14)*1.25,2.));
        float jaw=(1.-smoothstep(.01,.058,abs(skin.y-jaw_y)))*(1.-smoothstep(-5.28,-4.77,skin.x));
        float eye=length(vec2((skin.x+4.74)*.76,skin.y+.028));
        vec2 stars=UV*vec2(116.,61.);
        float seed=dust_hash(floor(stars));
        float star=(1.-smoothstep(.018,.36,length(fract(stars)-.5)))*smoothstep(.87,1.,seed);
        float stripe=pow(.5+.5*sin((u+.014*sin(a*13.+t*.66))*119.),7.);
        lit=mix(teal,vec3(.152,.038,.84),back*.82);
        lit+=vec3(.22,.72,.94)*(.39*stripe+.05*throat+1.32*rim+.36*lift);
        lit+=vec3(.14,.84,1.)*furrows*throat*.51;
        lit+=vec3(.62,.96,1.)*star*3.;
        // 三个下缘光阑各自扫描，背面散射转紫，腹部保留明显朝向。
        float field=min(abs(skin.x+5.06),min(abs(skin.x+.74),abs(skin.x-3.66)));
        float lightwell=exp(-field*.8)*smoothstep(-.66,.51,-normalize(facing).y);
        float filaments=pow(.5+.5*cos(skin.x*23.+skin.y*4.+t*1.7),4.);
        lit*=.68+.49*max(.0,-normalize(facing).y);
        lit+=vec3(.17,.99,1.56)*lightwell*(.32+.46*filaments);
        lit+=vec3(.45,.12,.73)*rim*back;
        opacity=.446+rim*.45+.137*stripe+throat*.058+star*.65+.18*lift+.23*lightwell;
        lit*=1.-.94*jaw;
        opacity=max(opacity,.73*jaw);
        lit=mix(lit,vec3(.001,.009,.06),1.-smoothstep(.112,.145,eye));
        lit+=vec3(.87,1.14,1.3)*(exp(-abs(eye-.159)*88.)+2.*exp(-eye*38.));
        opacity=max(opacity,1.-smoothstep(.16,.23,eye));
    }else if(organ<3.5){
        float edge=exp(-min(u,1.-u)*19.)+pow(a,5.);
        float fibers=pow(.5+.5*sin(55.*u+sin(a*16.)*.56),3.);
        lit=mix(vec3(.071,.063,.65),teal,a)+vec3(.13,.91,1.)*(.33*fibers+1.67*edge);
        opacity=.414+.34*edge+.15*fibers;
    }else{
        lit=vec3(.48,1.66,2.8);
        opacity=(1.-smoothstep(.02,1.24,length(UV)))*(.5+.5*cos(t*2.6+skin.z*51.))*(1.-smoothstep(5.,14.,skin.x));
    }
    ALBEDO=rad_encode(lit*(.89+.04*trail));
    ALPHA=clamp(opacity*presence*scan,0.,.96);
}
