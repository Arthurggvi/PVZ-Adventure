#ifndef MIDNIGHT_COMMERCIAL_SIGNAL
#define MIDNIGHT_COMMERCIAL_SIGNAL
// One shared native-aspect atlas, one compact per-panel playback table.
// The state is uploaded at 20 Hz; no per-screen viewport or movie decoder.
uniform sampler2D commercial_atlas : filter_linear_mipmap, repeat_disable;
uniform sampler2D commercial_state : filter_nearest, repeat_disable;
uniform float commercial_clock=0.0;
vec4 campaign_state(int id,int row){return texelFetch(commercial_state,ivec2(id,row),0);}
vec3 campaign_image(int id,vec2 uv,float panel_aspect){
    vec4 state=campaign_state(id,2);
    float art_aspect=state.z;
    // Crop to fill only for pre-existing curved displays whose geometry
    // differs slightly from the nearest authored aspect. Never letterbox ads.
    vec2 crop=vec2(min(1.0,panel_aspect/art_aspect),min(1.0,art_aspect/panel_aspect));
    vec2 pos=(uv-.5)*crop+.5;
    vec4 playback=campaign_state(id,3);
    float time=playback.w>.5?0.0:commercial_clock+playback.y;
    int motion=int(playback.x+.5);
    int kind=int(state.w+.5);
    // Continuous motions on native atlas frames. Tickers repeat with
    // correct aspect; portrait shots pan gently and product shots dolly.
    if(motion==1){
        pos.x=fract(pos.x*(kind==4?4.0:1.0)-time*.115);
    }else if(motion==2){
        // Animate the authored product region alone: copy and wordmarks
        // outside its visual aperture remain locked to the display.
        bool upright=art_aspect<1.0;
        vec2 pivot=upright?vec2(.50,.52):vec2(.745,.50);
        vec2 q=pos-pivot;
        float mask=upright?smoothstep(.19,.26,pos.y)*(1.0-smoothstep(.78,.85,pos.y)):smoothstep(.49,.59,pos.x)*(1.0-smoothstep(.96,1.0,pos.x));
        float yaw=sin(time*.78);
        vec2 warped=q;
        warped.x/=mix(1.0,.78,abs(yaw));
        warped.y/=1.0+.035*cos(time*.93);
        warped.x+=yaw*.024*(1.0-smoothstep(.0,.26,abs(q.x)));
        pos=mix(pos,pivot+warped,mask);
    }else if(motion==3){
        pos=(pos-.5)*(.955+.025*sin(time*.47))+.5;
        pos.x+=sin(time*.34)*.018;
    }
    pos=clamp(pos,vec2(0.0),vec2(1.0));
    vec4 a=campaign_state(id,0),b=campaign_state(id,1);
    vec3 ca=city_linear(texture(commercial_atlas,a.xy+pos*a.zw).rgb);
    vec3 cb=city_linear(texture(commercial_atlas,b.xy+pos*b.zw).rgb);
    return mix(ca,cb,state.x);
}
vec3 campaign_radiance(int id,vec2 uv,float aspect){
    vec4 state=campaign_state(id,2);
    int kind=int(state.w+.5);
    vec3 c=campaign_image(id,uv,aspect);
    float k=kind==1?1.18:(kind==4?1.6:2.05);
    c*=k;
    float gain=state.y;
    // Preserve highlight detail with a chromatic shoulder instead of a
    // per-channel hard white clip; acrylic and LED have separate response.
    float lum=dot(c,vec3(.2126,.7152,.0722));
    float peak=max(c.r,max(c.g,c.b));
    c*=gain/(1.0+lum*.23+max(0.0,peak-1.1)*.10);
    if(kind==1){
        float edge=min(min(uv.x,uv.y),min(1.0-uv.x,1.0-uv.y));
        c*=.86+.14*smoothstep(.006,.085,edge);
    }
    return c;
}
#endif
