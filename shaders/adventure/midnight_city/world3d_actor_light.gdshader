shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/adventure/midnight_city/world3d_road_field.gdshaderinc"
uniform sampler2D scene_light_data : filter_nearest, repeat_disable;
uniform bool enabled=true;
#include "res://scripts/adventure/midnight_city/heart/incident.gdshaderinc"
varying vec2 key_axis;
varying vec3 key_tone;
varying float key_strength;
float luminance(vec3 c){return dot(c,vec3(.2126,.7152,.0722));}
void vertex(){
    vec3 house_light;
    vec2 house_dir;
    float green;
    incident_at((MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy,house_light,house_dir,green);
    key_light=house_light;
    key_direction=house_dir;
    green_plate=green;
    vec2 world=(MODEL_MATRIX*vec4(VERTEX,0.0,1.0)).xy;
    vec3 p=field_on_deck(vec2(world.x,clamp(world.y,350.0,720.0)),2.85);
    float route=texelFetch(scene_light_data,ivec2(3,7),0).x;
    vec3 left=field_photometric(field_face(p,route,1));
    vec3 right=field_photometric(field_face(p,route,0));
    vec3 city=field_photometric(field_face(p,route,3));
    vec3 top=field_photometric(field_face(p,route,4));
    vec2 moment=vec2(luminance(right-left),-luminance(city*.62+top*.35));
    vec3 energy=(left+right+city+top)*.25;
    float total=luminance(energy)+.04;
    int count=int(texelFetch(scene_light_data,ivec2(0,7),0).x+.5);
    vec3 target=texelFetch(scene_light_data,ivec2(2,7),0).xyz;
    for(int i=0;i<10;i++){
        if(i>=count){break;}
        vec4 lamp=texelFetch(scene_light_data,ivec2(i,0),0);
        vec4 power=texelFetch(scene_light_data,ivec2(i,1),0);
        float type=texelFetch(scene_light_data,ivec2(i,2),0).w;
        float e=city_lamp_distribution(p,lamp,type,target)*power.a*.18;
        vec3 d=normalize(lamp.xyz-p);
        vec3 c=power.rgb*e;
        float w=luminance(c);
        moment+=vec2(d.x,-d.y*.82-d.z*.57)*w;
        total+=w;
        energy+=c;
    }
    key_axis=moment/max(length(moment),.001);
    key_strength=clamp(length(moment)/max(total,.025),0.0,1.0)*smoothstep(.035,.40,total);
    key_tone=energy/max(max(energy.r,max(energy.g,energy.b)),.025);
}
void fragment(){
    vec4 c=COLOR;
    if(enabled&&c.a>.003){
        vec2 dxuv=vec2(TEXTURE_PIXEL_SIZE.x*1.4,0);
        vec2 dyuv=vec2(0,TEXTURE_PIXEL_SIZE.y*1.4);
        vec4 a=texture(TEXTURE,UV-dxuv),b=texture(TEXTURE,UV+dxuv);
        vec4 d=texture(TEXTURE,UV-dyuv),e=texture(TEXTURE,UV+dyuv);
        vec2 edge=vec2(a.a-b.a,d.a-e.a);
        // Interior luminance gradient approximates low-frequency relief.
        // Do not treat transparent RGB or status colour as surface normal.
        vec2 relief=vec2(luminance(a.rgb)-luminance(b.rgb),luminance(d.rgb)-luminance(e.rgb));
        relief*=min(min(a.a,b.a),min(d.a,e.a));
        vec2 raw=edge*.92+relief*.43;
        vec2 dx=dFdx(UV)/max(TEXTURE_PIXEL_SIZE,vec2(.000001));
        vec2 dy=dFdy(UV)/max(TEXTURE_PIXEL_SIZE,vec2(.000001));
        vec2 grad=clamp(vec2(dot(raw,dx),dot(raw,dy))*2.0/max(length(dx)+length(dy),.001),vec2(-1),vec2(1));
        float align=clamp(dot(grad,normalize(key_axis+vec2(.0001))),-1.0,1.0);
        float l=luminance(c.rgb);
        float protect=1.0-smoothstep(.91,1.15,l);
        c.rgb*=1.0+align*.36*key_strength*protect;
        c.rgb+=sqrt(max(key_tone,vec3(0)))*max(align,0.0)*key_strength*.12*protect*c.a;
        if(theatre_count>0){
            if(green_plate>.005) c.rgb=spectral_leaf(c.rgb,texture(TEXTURE,UV).rgb);
            c.rgb=wet_rim(c.rgb,grad);
        }
    }
    COLOR=c;
}
