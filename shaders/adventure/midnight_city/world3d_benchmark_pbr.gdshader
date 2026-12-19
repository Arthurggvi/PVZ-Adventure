shader_type spatial;
render_mode unshaded, fog_disabled;
#include "res://shaders/adventure/midnight_city/world3d_light.gdshaderinc"
#include "res://shaders/adventure/midnight_city/world3d_cinematic_projection.gdshaderinc"
#include "res://shaders/adventure/midnight_city/world3d_media_reflection.gdshaderinc"

// Physical surface maps are imported from the explicit CC0 source manifest.
// No legacy building-material lighting supplements are used by this shader.
uniform sampler2D pbr_base : filter_linear_mipmap, repeat_disable;
uniform sampler2D pbr_normal : filter_linear_mipmap, repeat_disable;
uniform sampler2D pbr_arm : filter_linear_mipmap, repeat_disable;
uniform sampler2D local_light : filter_nearest, repeat_disable;
uniform sampler2D local_direction : filter_nearest, repeat_disable;
varying vec4 fixture_direction;
varying vec3 world_p;
varying vec3 world_n;
varying vec3 mesh_p;
varying vec2 metric_uv;
varying vec4 pigment;
varying flat float material_id;

void vertex(){
    world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    mesh_p=VERTEX;
    baked_local=VERTEX;
    metric_uv=UV;
    pigment=COLOR;
    material_id=round(UV2.x);
    int k=int(round(UV2.y));
    ivec2 dims=textureSize(local_light,0);
    vec4 a=texelFetch(local_light,ivec2(k%dims.x,k/dims.x),0);
    dedicated_light=vec4(a.rgb*a.rgb*8.,a.a);
    vec4 d=texelFetch(local_direction,ivec2(k%dims.x,k/dims.x),0);
    fixture_direction=vec4(d.rgb*2.-1.,d.a);
    POSITION=cinematic_position(world_p,VIEW_MATRIX,PROJECTION_MATRIX,CAMERA_POSITION_WORLD);
}

vec2 map_uv(vec2 q,int tile){
    // Wrapped 16 texel gutters preserve bilinear/mipmap continuity.
    return (vec2(float(tile%2),float(tile/2))*1024.+vec2(16.)+fract(q)*992.)/2048.;
}
vec3 sample_map(sampler2D tex,vec2 q,int tile){
    return textureGrad(tex,map_uv(q,tile),dFdx(q)*992./2048.,dFdy(q)*992./2048.).rgb;
}
vec3 mapped_normal(vec3 n,vec2 uv,vec3 ts,float intensity){
    // Derivative TBN, valid for rotated and swept mesh surfaces. No
    // world-axis noise perturbation and no tangent-space seam guessing.
    vec3 dx=dFdx(world_p),dy=dFdy(world_p);
    vec2 ux=dFdx(uv),uy=dFdy(uv);
    float det=ux.x*uy.y-ux.y*uy.x;
    if(abs(det)<1e-8)return n;
    vec3 t=(dx*uy.y-dy*ux.y)/det;
    t=t-n*dot(n,t);
    if(dot(t,t)<1e-8)return n;
    t=normalize(t);
    vec3 b=(dy*ux.x-dx*uy.x)/det;
    b=b-n*dot(n,b)-t*dot(t,b);
    if(dot(b,b)<1e-8)b=cross(n,t);
    else b=normalize(b);
    return normalize(n*max(ts.z,.06)+t*ts.x*intensity+b*ts.y*intensity);
}
float luminance(vec3 c){return dot(c,vec3(.2126,.7152,.0722));}
vec3 pbr_direct(vec3 albedo,float metal,float rough,vec3 n,vec3 v,vec3 l){
    float nl=max(dot(n,l),0.);
    float nv=max(dot(n,v),.025);
    if(nl<.0001)return vec3(0.);
    vec3 h=normalize(l+v);
    float nh=max(dot(n,h),.001),vh=max(dot(v,h),0.);
    vec3 f0=mix(vec3(.04),albedo,metal);
    vec3 F=f0+(1.-f0)*pow(1.-vh,5.);
    float a=max(.085,rough*rough),a2=a*a;
    float denom=nh*nh*(a2-1.)+1.;
    float D=a2/max(3.14159265*denom*denom,.001);
    float k=(rough+1.)*(rough+1.)*.125;
    float G=(nv/(nv*(1.-k)+k))*(nl/(nl*(1.-k)+k));
    vec3 spec=F*D*G/max(4.*nv*nl,.01);
    return ((1.-F)*(1.-metal)*albedo*.31831+spec)*nl;
}
void fragment(){
    if(reflected_lens(CAMERA_POSITION_WORLD)&&world_p.y<.012){discard;}
    vec3 eye=optical_eye(world_p,CAMERA_POSITION_WORLD);
    vec3 n0=normalize(world_n);
    vec3 n=n0;
    vec3 v=normalize(eye-world_p);
    float kind=material_id;
    int tile=2;float scale=2.;
    if(kind==94.||kind==20.||kind==21.){tile=0;scale=2.1;}
    else if(kind==26.||kind==99.){tile=1;scale=4.;}
    else if(kind==93.||kind==101.){tile=2;scale=2.;}
    else if(kind==95.){tile=3;scale=1.;}
    vec2 uv=metric_uv/scale;
    vec3 base=city_linear(sample_map(pbr_base,uv,tile));
    vec3 arm=sample_map(pbr_arm,uv,tile);
    vec3 nm=sample_map(pbr_normal,uv,tile)*2.-1.;
    float rough=clamp(arm.g,.35,.96);
    float metal=clamp(arm.b,0.,1.);
    float ao=clamp(arm.r,.30,1.)*dedicated_light.a;
    float normal_strength=.8;
    vec3 emission=vec3(0.);
    if(tile==0){
        // Dark dry aggregate, not a mirror. A slight localized damp
        // shoulder can reflect light without turning every pixel oily.
        float gray=luminance(base);
        base=mix(vec3(gray),base,.12)*.99;
        rough=max(.78,rough);metal=0.;normal_strength=.38;
    }else if(tile==1){
        base*=.67;rough=max(.76,rough);metal=0.;normal_strength=.83;
    }else if(tile==2){
        float grey=luminance(base);
        base=mix(vec3(grey),base,.32)*1.05;
        rough=clamp(rough,.58,.87);metal=min(metal,.12);
        if(kind==91.||kind==97.){
            // Actual galvanized/brushed rails: neutral metal, rough enough
            // to reveal shape without broad white plastic reflections.
            base=mix(base,vec3(.27,.29,.30),.54);
            rough=clamp(arm.g*.65+.26,.46,.73);metal=.75;
            normal_strength=.42;
        }else{
            base*=mix(.72,1.20,luminance(pigment.rgb));
        }
    }else{
        // A neutral industrial anti-slip coating; retain actual stamped relief and wear.
        float gray=luminance(base);base=mix(vec3(gray),base,.15)*2.7;
        metal=min(metal,.25);rough=max(.72,rough);normal_strength=.58;
    }
    if(kind==21.){
        base=city_linear(vec3(.68,.65,.56))*(.76+.24*arm.r);
        rough=.84;metal=0.;normal_strength=.38;
    }
    if(kind==7.||kind==19.){
        base=city_linear(pigment.rgb)*.055;rough=.48;metal=0.;
        emission=city_linear(pigment.rgb)*(kind==7.?3.2:5.);
        normal_strength=0.;
    }
    if(kind==93.||kind==100.||kind==101.){
        base*=.28;rough=.88;metal=0.;
    }
    n=mapped_normal(n,uv,nm,normal_strength);
    // One diffuse ambient term and one bounded rough specular environment.
    // The exact local fixture/AO bake is a separate direct-irradiance term.
    vec3 ambient=vec3(.090,.112,.147)*(.36+.64*max(n.y,0.));
    float elevated=precinct_zone(world_p);
    vec3 broad=precinct_photometric(precinct_directional(world_p,n,light_data(3,7).x));
    ambient+=broad*.30*elevated;
    vec3 f0=mix(vec3(.04),base,metal);
    float nv=max(dot(n,v),.025);
    vec3 R=reflect(-v,n);
    vec3 F=f0+(1.-f0)*pow(1.-nv,5.);
    vec3 env=vec3(.047,.059,.077)+precinct_photometric(precinct_directional(world_p,R,light_data(3,7).x))*.18*elevated;
    vec3 radiance=(1.-metal)*(1.-F)*base*(ambient*ao+dedicated_light.rgb);
    radiance+=env*F*(1.-rough*.75)*ao;
    // Real precomputed incident direction carries a bounded local specular
    // response. Diffuse already lives in the irradiance atlas, so don't
    // evaluate a second diffuse lobe.
    if(fixture_direction.a>.05&&length(fixture_direction.rgb)>.05){
        vec3 l=normalize(fixture_direction.rgb);
        float nl=max(dot(n,l),.0);
        float nd=max(dot(n0,l),.18);
        vec3 h=normalize(l+v);
        float nh=max(dot(n,h),.001),vh=max(dot(v,h),0.);
        float a=max(.085,rough*rough),a2=a*a;
        float denom=nh*nh*(a2-1.)+1.;
        float D=a2/max(3.14159265*denom*denom,.001);
        float k=(rough+1.)*(rough+1.)*.125;
        float G=(nv/(nv*(1.-k)+k))*(nl/(nl*(1.-k)+k));
        vec3 Fh=f0+(1.-f0)*pow(1.-vh,5.);
        vec3 spec=Fh*min(D*G/max(4.*nv*nl,.01),1.8);
        radiance+=spec*dedicated_light.rgb*(nl/nd)*fixture_direction.a*.80;
    }
    // Local static lighting was calculated on geometry, so only dynamic
    // traffic and changing displays supplement it. Don't double the
    // CENTRAL's own static sign/canopy source.
    int count=int(light_data(0,7).x+.5);
    for(int i=0;i<10;i++){
        if(i>=count)break;
        vec4 lamp=light_data(i,0),power=light_data(i,1),extra=light_data(i,2);
        if(extra.z<.5)continue;
        vec3 delta=lamp.xyz-world_p;float dist=length(delta);
        if(dist<.07)continue;
        float fall=city_lamp_distribution(world_p,lamp,extra.w,light_data(2,7).xyz);
        if(fall<.001)continue;
        // Static panel at the benchmark hub is already represented in the
        // local direct field; prevent counting the same surface twice.
        if(extra.w>3.&&abs(mesh_p.x)<6.&&abs(world_p.z+36.)<5.&&abs(lamp.z+34.33)<.4&&abs(lamp.y-16.2)<.4&&abs(delta.x)<8.)continue;
        float shadow=extra.y>.5?city_visibility(world_p,n,lamp.xyz):1.;
        radiance+=pbr_direct(base,metal,rough,n,v,delta/dist)*power.rgb*power.a*fall*shadow;
    }
    if(media_reflection_enabled&&rough<.68){
        radiance+=media_surface_reflection(world_p,R,rough)*F*(1.-rough)*.32;
    }
    ALBEDO=city_encode(city_air(radiance+emission,world_p,eye));
}
