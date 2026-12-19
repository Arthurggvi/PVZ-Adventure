shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, depth_test_disabled, cull_disabled;
#include "res://shaders/adventure/midnight_city/world3d_radiance_encoding.gdshaderinc"
#include "res://shaders/adventure/midnight_city/drift_air.gdshaderinc"
uniform sampler2D city_screen : hint_screen_texture, filter_nearest, repeat_disable;
uniform sampler2D city_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform float motion_metres=.43;
uniform bool motion_enabled=true;
void vertex(){POSITION=vec4(VERTEX.xy,1.0,1.0);}
float view_depth(vec2 uv,mat4 inv){
    float z=textureLod(city_depth,uv,0.0).r;
    vec4 p=inv*vec4(uv*2.0-1.0,z*2.0-1.0,1.0);
    return clamp(-p.z/max(abs(p.w),.0000001),1.0,3600.0);
}
void fragment(){
    vec2 uv=SCREEN_UV;
    vec3 center=rad_decode(textureLod(city_screen,uv,0.0).rgb);
    float d=view_depth(uv,INV_PROJECTION_MATRIX);
    bool combined=abs(abs(CAMERA_POSITION_WORLD.y)-43.0)<.05;
    float pix=1.0/VIEWPORT_SIZE.x;
    // Unified main depth is normalized to the board focal length. Skip
    // the vehicle, board and road, and preserve far-city silhouette detail.
    float close_gate=combined?smoothstep(80.0,112.0,d)*(1.0-smoothstep(340.0,950.0,d)):1.0-smoothstep(115.0,420.0,d);
    float reach=min(.011,motion_metres*PROJECTION_MATRIX[0][0]*.25/max(d,1.0))*close_gate;

    // 按城市镜头的等效深度收短媒体立面的曝光，保留前景交通与远楼的运动轨迹。
    float facade=smoothstep(102.,136.,d)*(1.-smoothstep(229.,334.,d));
    if(combined){reach*=mix(1.,.34,facade);}
    vec3 resolved = center; // 先完成城市快门，再按对应深度做散射。
    if(!motion_enabled||reach<pix*.35){resolved=center;}
    else{
        // Keep a sharp core on bright billboard typography; still integrate
        // physically moving edges and the rest of the city.
        float source_core=smoothstep(.60,2.8,max(center.r,max(center.g,center.b)));
        float center_weight=mix(3.0,5.0,source_core);
        vec3 sum=center*center_weight;float weights=center_weight;
        for(int i=-3;i<=3;i++){
            if(i==0){continue;}
            float t=float(i)/3.0;
            vec2 q=clamp(uv+vec2(t*reach,0),vec2(0),vec2(1));
            float nd=view_depth(q,INV_PROJECTION_MATRIX);
            float gate=combined?smoothstep(80.0,112.0,nd)*(1.0-smoothstep(340.0,950.0,nd)):1.0-smoothstep(115.0,420.0,nd);
            float nr=motion_metres*PROJECTION_MATRIX[0][0]*.25/max(nd,1.0)*gate;
            float coverage=1.0-smoothstep(max(nr-pix*.65,0.0),nr+pix*.85,abs(t*reach));
            float occlusion=abs(nd-d)>max(3.0,d*.065)?0.0:1.0;
            float w=coverage*occlusion*(1.0-.42*abs(t));
            if(w>0.0){
                sum+=rad_decode(textureLod(city_screen,q,0.0).rgb)*w;
                weights+=w;
            }
        }
        resolved=sum/weights;
    }
    if(motion_enabled && combined && d>81.0){
        resolved=drift_atmosphere(resolved,uv,d,CAMERA_POSITION_WORLD.y<0.0,city_screen);
    }
    ALBEDO=rad_encode(resolved);
}
