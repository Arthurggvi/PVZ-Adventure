shader_type spatial;
render_mode unshaded, fog_disabled;
#include "res://shaders/adventure/midnight_city/world3d_light.gdshaderinc"
#include "res://shaders/adventure/midnight_city/world3d_cinematic_projection.gdshaderinc"

uniform sampler2D urban_light : filter_linear, repeat_enable;
uniform sampler2D micro_surface : filter_linear_mipmap, repeat_enable;
uniform bool ground_plane=false;
uniform float avenue_lamp_offset=0.0;
varying vec3 wpos;
varying vec3 wnorm;
varying vec2 detail_uv;
varying vec3 local_pos;
varying vec4 material_color;
varying flat vec2 semantic;

void vertex(){
    wpos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
    wnorm=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    baked_local=VERTEX;
    dedicated_light=vec4(0.0,0.0,0.0,1.0);
    detail_uv=UV;
    local_pos=VERTEX;
    material_color=COLOR;
    semantic=vec2(round(UV2.x),UV2.y);
    POSITION=cinematic_position(wpos,VIEW_MATRIX,PROJECTION_MATRIX,CAMERA_POSITION_WORLD);
}

vec3 urban_sample(vec2 q,int axis,int height_slice){
    // All rows share the same 5 m world spacing. Clamp within a lobe's
    // slice so filtering cannot mix unrelated directions at the boundary.
    vec2 size=vec2(textureSize(urban_light,0));
    float slice=size.y/12.0;
    float y=clamp(q.y*slice,.5,slice-.5);
    return textureLod(urban_light,vec2(q.x,(float(height_slice*6+axis)*slice+y)/size.y),0.0).rgb;
}
vec3 urban_lobe(vec2 q,int axis,float altitude){
    return mix(city_decode(urban_sample(q,axis,0)),city_decode(urban_sample(q,axis,1)),altitude);
}
vec3 ground_irradiance(vec2 q,vec3 n,float altitude){
    vec3 result=vec3(0.0);
    if(abs(n.x)>.002){result+=urban_lobe(q,n.x>0.0?0:1,altitude)*abs(n.x);}
    if(abs(n.z)>.002){result+=urban_lobe(q,n.z>0.0?2:3,altitude)*abs(n.z);}
    if(n.y>.002){result+=urban_lobe(q,4,altitude)*n.y;}
    return result/max(abs(n.x)+abs(n.y)+abs(n.z),.001);
}
float joint(vec2 q,float width){
    vec2 f=fract(q);
    vec2 d=min(f,1.0-f);
    vec2 aa=max(fwidth(q),vec2(.001));
    return min(smoothstep(width,width+aa.x,d.x),smoothstep(width,width+aa.y,d.y));
}

void fragment(){
    if(reflected_lens(CAMERA_POSITION_WORLD)&&wpos.y<.012){discard;}
    vec3 eye=optical_eye(wpos,CAMERA_POSITION_WORLD);
    vec3 n=normalize(wnorm);
    vec3 v=normalize(eye-wpos);
    float route=light_data(3,7).x;
    vec2 stable=vec2(wpos.x-route,wpos.z);
    float kind=ground_plane?78.0:semantic.x;
    float seed=semantic.y;
    vec3 c=material_color.rgb;
    if(ground_plane){c=vec3(.23,.25,.27);}
    vec2 q=ground_plane?stable:detail_uv;
    vec3 m=texture(micro_surface,q*.31).rgb;
    vec3 macro=texture(micro_surface,q*.043+vec2(seed*.73,.14)).rgb;
    float grain=mix(.80,1.16,m.r);
    vec3 base=c*grain;
    float rough=.79,metal=.025,ao=.94;
    vec3 emission=vec3(0.0);
    float wet=0.0;
    // Physical surfaces use distinct roughness and construction patterns.
    if(kind==20.0||kind==61.0){
        wet=smoothstep(.29,.76,macro.g*.72+m.g*.28);
        base=mix(vec3(.255,.265,.280),c*.86,.36)*mix(.78,1.10,m.r);
        base*=mix(1.0,.72,wet);
        rough=mix(.88,.30,wet);
        // Patched sections and longitudinal wear, in actual ground metres.
        float patch=texture(micro_surface,stable*vec2(.075,.028)).g;
        base*=mix(.81,1.07,smoothstep(.29,.71,patch));
    }else if(kind==60.0){
        float tile=joint(q/vec2(1.10,.69),.019);
        float grout=mix(.63,1.0,tile);
        base=c*grain*grout*mix(.84,1.12,macro.r);
        wet=smoothstep(.48,.86,macro.g);
        rough=mix(.87,.46,wet);
        ao=.95;
    }else if(kind==21.0||kind==70.0){
        base=c*mix(.69,1.0,m.g);
        rough=.78;
        wet=.14;
    }else if(kind==29.0||kind==62.0){
        base=c*mix(.83,1.11,m.r);
        rough=.80;
        ao=.91;
    }else if(kind==63.0||kind==74.0){
        float panel=joint(q/vec2(2.8,1.35),.010);
        float streak=texture(micro_surface,q*vec2(.18,.027)).r;
        float base_dirt=1.0-.27*exp(-max(wpos.y+18.15,0.0)/.82);
        base=c*grain*mix(.72,1.06,streak)*mix(.80,1.0,panel)*base_dirt;
        rough=kind==74.0?.92:.80;ao=.91;
    }else if(kind==64.0){
        vec2 bq=q/vec2(.43,.22);
        bq.x+=.5*mod(floor(bq.y),2.0);
        float mortar=joint(bq,.042);
        float brick=city_hash(floor(bq)+seed);
        base=mix(c*.64,c*mix(.72,1.13,brick),mortar)*grain;
        rough=.91;ao=.92;
    }else if(kind==9.0||kind==65.0){
        float brushed=texture(micro_surface,q*vec2(.16,2.2)).g;
        base=c*mix(.72,1.16,brushed);rough=.37+.22*m.r;metal=.77;
    }else if(kind==66.0||kind==75.0){
        // Each pane exists as an actual recessed geometric surface.
        // Shelf/sill silhouettes and occupancy appear only within glazing.
        float dark=dot(c,vec3(.2126,.7152,.0722));
        float mullion=joint(q/vec2(1.32,2.55),.018);
        float shelf=1.0-smoothstep(.045,.09,abs(fract(q.y*.76)-.38));
        float goods=step(.46,city_hash(floor(q*vec2(3.1,1.7))+seed*11.0));
        float bay=city_hash(floor(q/vec2(2.7,2.7))+seed*13.0);
        float grazing=pow(1.0-max(dot(n,v),0.0),3.0);
        base=mix(vec3(.043,.060,.075),c*.25,mullion);
        rough=.22+.10*m.g;metal=.045;ao=.95;
        float occupied=smoothstep(.26,.55,dark);
        float room=mix(.30,1.0,bay)*(1.0-.67*shelf)*mix(.62,1.0,goods);
        // Window-depth falloff and dark recesses break the glowing-box
        // appearance; the physical shop frame continues to block light.
        float window_edge=joint(q/vec2(1.32,2.55),.045);
        room*=mix(.42,1.0,window_edge);
        emission=city_linear(c)*occupied*room*mullion*(1.0-.72*grazing)*(kind==66.0?1.22:.65);
    }else if(kind==67.0){
        float shutter=.73+.27*smoothstep(.08,.25,fract(q.y*8.5));
        base=c*shutter*grain;metal=.34;rough=.60;ao=.85;
    }else if(kind==68.0){
        base=c*mix(.53,1.15,m.g);rough=.96;metal=.0;ao=.78;
    }else if(kind==7.0||kind==69.0){
        base=c*.24;
        emission=city_linear(c)*2.45;rough=.22;
    }else if(kind==71.0){
        base=c*.30;emission=city_linear(c)*1.35;rough=.28;
    }else if(kind==72.0||kind==78.0){
        float seams=joint(q/vec2(1.9,4.1),.014);
        base=c*mix(.71,1.08,macro.r)*mix(.75,1.0,seams);
        wet=smoothstep(.56,.86,macro.g)*.62;rough=mix(.91,.54,wet);ao=.92;
    }else if(kind==73.0){
        float vent=.41+.59*smoothstep(.08,.25,fract(q.y*8.0));
        base=c*vent;rough=.57;metal=.49;ao=.83;
    }else if(kind==76.0){
        base=c*grain;rough=.46;metal=.06;
    }else if(kind==77.0){
        base=c*grain*.70;rough=.98;ao=.82;
    }else{
        base=c*grain;rough=.82;ao=.88;
    }

    vec3 albedo=city_linear(base);
    vec3 result=city_surface_ex(albedo,n,wpos,eye,rough,metal,ao,kind==61.0?.20:0.0);
    if(wpos.z< -75.9 && wpos.z> -756.1 && wpos.y<9.0){
        vec2 address=vec2(fract((stable.x+city_period*.5)/city_period),
                          clamp((wpos.z+756.0)/680.0,0.0,1.0));
        float altitude=clamp((wpos.y+17.83)/5.23,0.0,1.0);
        vec3 irradiance=ground_irradiance(address,n,altitude);
        float high_fade=1.0-smoothstep(-6.5,9.0,wpos.y);
        // Diffuse lighting is independent of the expressway's field.
        result+=albedo*irradiance*(.88*ao*high_fade);
        // Broad, rough-surface reflection from the baked incident light
        // directions. The existing expressway retains its real planar mirror.
        if(rough<.76&&high_fade>.001){
            vec3 axis=mix(urban_sample(address,5,0),urban_sample(address,5,1),altitude)*2.0-1.0;
            float coherent=clamp(length(axis),0.0,1.0);
            vec3 reflection=reflect(-v,n);
            float spec=pow(max(dot(reflection,axis/max(coherent,.001)),0.0),mix(4.0,28.0,1.0-rough));
            float fresnel=.05+.95*pow(1.0-max(dot(n,v),0.0),5.0);
            float gloss=(1.0-rough)*(.30+.70*wet);
            vec3 pool=urban_lobe(address,4,altitude);
            result+=pool*spec*coherent*gloss*fresnel*high_fade*.92;
        }
    }
    // Subtle high-altitude ambient, never a uniform emissive lift of the
    // street. Keep deep shaded areas dark and preserve the nearby lamps.
    // The 5m field carries visibility and colored bounce. Preserve the
    // near-lamp footprint analytically at the actual existing lamp heads.
    if(avenue_lamp_offset>0.0 && (kind==20.0||kind==29.0||kind==21.0) && n.y>.5){
        float x=abs(abs(local_pos.x)-avenue_lamp_offset);
        float z=abs(mod(local_pos.z+18.0+16.0,32.0)-16.0);
        float pool=exp(-x*x/43.0-z*z/65.0);
        result+=albedo*vec3(.86,.59,.35)*pool*.48;
        if(kind==20.0){
            float glint=exp(-x*x/10.0-z*z/85.0);
            result+=vec3(.13,.088,.046)*glint*wet*pow(1.0-max(dot(n,v),0.0),1.7);
        }
    }
    // Night sky and distant window bounce lift only the real exposed
    // surfaces of the street layer. The dark faces retain their contrast.
    result+=albedo*vec3(.102,.133,.196)*(.30+.70*max(n.y,0.0))*ao;
    result+=emission;
    ALBEDO=city_encode(city_air(result,wpos,eye));
}
