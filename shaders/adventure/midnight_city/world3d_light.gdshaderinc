// Compatibility-friendly radiance transport. Every spatial pass stores
// companded linear radiance in RGB8. Alpha is reserved for geometric coverage.
// Decode before reflection/optical filtering; tone-map only at final display.
// 先引入灯表的空间材质直接从同一行取得镜头参数。独立投影程序仍提供自己的采样器。
#define CITY_SCENE_LIGHTS
uniform sampler2D scene_light_data : filter_nearest, repeat_disable;
uniform bool reduced_quality = false;
uniform float exposure = 1.0;
// 离线楼体探针只属于立面材质。车流和路面仍接收同一套街道光场与动态照明。
#ifdef CITY_FACADE
uniform sampler2D baked_irradiance : filter_linear, repeat_disable;
#endif
uniform sampler2D city_volume : filter_linear, repeat_disable;
uniform sampler2D volume_direction : filter_linear, repeat_disable;
#include "res://shaders/adventure/midnight_city/world3d_radiance_encoding.gdshaderinc"
#include "res://shaders/adventure/midnight_city/world3d_road_field.gdshaderinc"
// 固定楼面不绑定轻轨光场，近景列车和站区保留完整的两套方向采样。
#ifdef CITY_FACADE
const bool precinct_enabled=false;
#else
#include "res://shaders/adventure/midnight_city/world3d_precinct_field.gdshaderinc"
#endif
uniform int baked_light_index = 0;
uniform vec3 baked_bounds_min = vec3(-1.0);
uniform vec3 baked_bounds_max = vec3(1.0);
varying vec3 baked_local;
// 楼面由建筑模板派生，全部使用烘焙照明。是否使用逐面图集仍由各楼单独决定。
#ifndef CITY_FACADE
const bool baked_architecture = false;
#else
const bool baked_architecture = true;
#endif
uniform bool surface_baked = false;
varying vec4 dedicated_light;
uniform vec3 district_hue = vec3(0.9,0.62,0.3);
vec3 city_encode(vec3 r) { return rad_encode(r); }
vec3 city_decode(vec3 c) { return rad_decode(c); }
vec3 city_linear(vec3 c) { return pow(max(c,vec3(0.0)),vec3(2.2)); }
float city_hash(vec2 p) {
	vec3 q=fract(vec3(p.xyx)*0.1031);
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
vec4 light_data(int x,int y){return texelFetch(scene_light_data,ivec2(x,y),0);}
// Sky-occlusion from the physical overhead deck / car envelopes.
// Same local rectangle distance and soft edges as the CPU actor sampler.
float precinct_transmission(vec3 p){
    if(reduced_quality||p.y>9.0||p.z<-70.0||p.z>-40.0){return 1.0;}
    int count=int(light_data(9,7).x+.5);
    float light=1.0;
    for(int j=0;j<10;j++){
        if(j>=count){break;}
        vec4 a=light_data(j,8),b=light_data(j,9);
        if(p.y>=b.z){continue;}
        vec2 d=p.xz-a.xy;
        vec2 v=abs(vec2(dot(d,a.zw),dot(d,vec2(-a.w,a.z))));
        float blur=.55+clamp((b.z-p.y)*.045,.0,.85);
        float coverage=(1.0-smoothstep(b.x-blur,b.x+blur,v.x))*(1.0-smoothstep(b.y-blur,b.y+blur,v.y));
        light*=1.0-b.w*coverage;
    }
    return max(light,.46);
}
float city_visibility(vec3 p,vec3 n,vec3 target) {
	if(reduced_quality){return 1.0;}
	vec3 origin=p+n*0.08;
	// 整段都在最近遮挡盒前方时，无需逐盒求交。边界随入选的遮挡物逐帧更新。
	if(min(origin.z,target.z)>light_data(2,7).w){return 1.0;}
	vec3 d=target-origin;
	vec3 inv=mix(vec3(-1.0),vec3(1.0),step(vec3(0.0),d))/max(abs(d),vec3(0.0001));
	int count=int(light_data(0,7).z+0.5);
	for(int j=0;j<8;j++){
		if(j>=count){break;}
		vec3 c=light_data(j,5).xyz;
		vec3 h=light_data(j,6).xyz;
		if(all(lessThan(abs(p-c),h+vec3(0.16)))||all(lessThan(abs(target-c),h+vec3(0.20)))){continue;}
		vec3 a=(c-h-origin)*inv,b=(c+h-origin)*inv;
		vec3 lo=min(a,b),hi=max(a,b);
		float t0=max(max(lo.x,lo.y),lo.z),t1=min(min(hi.x,hi.y),hi.z);
		if(t1>max(0.012,t0)&&t0<0.985&&t1>0.012){return 0.14;}
	}
	return 1.0;
}
#ifdef CITY_FACADE
// Atlas tiles store the baked surface irradiance, not display RGB.
// 16 x 32 spatial samples per face, with a two-texel boundary gutter.
vec3 city_baked_face(int face,vec2 uv){
	int tile=baked_light_index*5+face;
	vec2 px=vec2(float(tile%20)*20.0,float(tile/20)*36.0)+vec2(2.5)+clamp(uv,vec2(0),vec2(1))*vec2(15.0,31.0);
	vec2 q=px-0.5;ivec2 i=ivec2(floor(q));vec2 f=fract(q);
	vec3 a=texelFetch(baked_irradiance,i,0).rgb;
	vec3 b=texelFetch(baked_irradiance,i+ivec2(1,0),0).rgb;
	vec3 c=texelFetch(baked_irradiance,i+ivec2(0,1),0).rgb;
	vec3 d=texelFetch(baked_irradiance,i+ivec2(1,1),0).rgb;
	return mix(mix(a*a,b*b,f.x),mix(c*c,d*d,f.x),f.y)*3.0;
}
vec3 city_probe(vec3 n){
	vec3 f=clamp((baked_local-baked_bounds_min)/max(baked_bounds_max-baked_bounds_min,vec3(.01)),vec3(0),vec3(1));
	vec3 a=abs(n);
	// One selected face per axis avoids sampling all five tiles per fragment.
	vec3 x=city_baked_face(n.x>=0.0?0:1,f.zy);
	vec3 z=city_baked_face(n.z>=0.0?2:3,f.xy);
	vec3 y=n.y>=0.0?city_baked_face(4,f.xz):vec3(.014,.018,.029);
	return (x*a.x+z*a.z+y*a.y)/max(a.x+a.y+a.z,0.001);
}
#endif
// Anisotropic microfacet distribution (tangent aligned to road travel X and
// view-depth Z), scalar isotropic mode for all non-road surfaces.
vec3 city_surface_ex(vec3 albedo,vec3 n,vec3 p,vec3 camera,float rough,float metal,float ao,float anisotropy) {
	vec3 v=normalize(camera-p);
	float sky=0.31+0.69*max(n.y,0.0);
	vec3 ambient=vec3(0.14,0.19,0.30)*sky+vec3(0.026,0.022,0.020);
#ifdef CITY_FACADE
	if(baked_architecture){
		vec3 incident=surface_baked?dedicated_light.rgb:city_probe(n);
        float peak=max(incident.r,max(incident.g,incident.b));
        // Preserve direction/occlusion of baked light. Dark facades fall away;
        // the same geometry under a strong local emitter remains legible.
        float gain=mix(.56,1.72,smoothstep(.08,.85,peak));
        ambient=incident*gain+ambient*mix(.035,.13,1.0-smoothstep(90.0,330.0,length(camera-p)));
	}
#endif
	// Static facade light field is added exactly once on the expressway.
    float road_zone=(1.0-smoothstep(-42.0,-36.0,p.z))*smoothstep(-75.0,-67.0,p.z);
    road_zone*=smoothstep(-6.0,-1.0,p.y)*(1.0-smoothstep(6.0,16.0,p.y));
    vec3 urban_irr=vec3(0.0);
    if(!baked_architecture&&road_zone>.001){
        urban_irr=field_irradiance(p,n,light_data(3,7).x)*road_zone;
        urban_irr=field_photometric(urban_irr);
        ambient+=urban_irr*.74;
    }
#ifndef CITY_FACADE
    float precinct_weight=precinct_enabled?precinct_zone(p):0.0;
    vec3 elevated_irr=vec3(0.0);
    if(precinct_weight>.001){
        elevated_irr=precinct_photometric(precinct_directional(p,n,light_data(3,7).x));
        // Ambient and actual directional field are independent components.
        ambient=mix(ambient,vec3(.105,.132,.185)*sky+elevated_irr*.95,precinct_weight);
    }
#endif
	vec3 out_c=albedo*ambient*ao;
	vec3 f0=mix(vec3(0.038),albedo,metal);
	float nv=max(dot(n,v),0.025);
	vec3 ref=reflect(-v,n);
#ifdef CITY_FACADE
	vec3 env=baked_architecture?city_probe(ref):vec3(0.026,0.043,0.078)+vec3(0.11,0.065,0.035)*pow(max(ref.z,0.0),2.0);
#else
	vec3 env=vec3(0.026,0.043,0.078)+vec3(0.11,0.065,0.035)*pow(max(ref.z,0.0),2.0);
#endif
#ifndef CITY_FACADE
    if(precinct_weight>.001){
        vec3 high_ref=precinct_photometric(precinct_directional(p,ref,light_data(3,7).x));
        env=mix(env,vec3(.054,.073,.10)+high_ref*.32,precinct_weight);
    }
#endif
	env+=urban_irr*.35;
	float env_fresnel=pow(1.0-nv,5.0);
	out_c+=env*(f0+(1.0-f0)*env_fresnel)*(1.0-rough*0.78)*ao*0.82;
	float alpha=max(0.055,rough*rough);
	float a2=alpha*alpha;
	vec4 lights=light_data(0,7); // xyz 各表长度，w 为所有主灯最远的非零边界。
	int count=p.z<lights.w?0:int(lights.x+0.5);
	// 和 _shadow_mode 的保守接收盒一致。盒外、边界和不能排除遮挡的灯仍执行原求交。
	bool near_road=all(lessThan(abs(p-vec3(0.,4.,-52.)),vec3(32.,16.,21.)));
	for(int i=0;i<10;i++){
		if(i>=count){break;}
		vec4 s=light_data(i,0);
		// 在读取灯型、光谱和遮挡之前排除衰减严格为零的片元。
		vec3 delta=s.xyz-p; // 光源到接收点的反向矢量。
		float distance_sq=dot(delta,delta),r=max(s.w,0.1); // 点距平方、灯域半径。
		// 衰减在 1.8r 归零，取略大于 1.8² 的界，避免边缘舍入。
		if(distance_sq>3.25*r*r){continue;}
		float d2=max(distance_sq,0.04),dist=sqrt(d2);
		vec3 l=delta/dist;
		float nl=max(dot(n,l),0.0);
		if(nl<=0.0001){continue;}
		vec4 extra=light_data(i,2);
		// Static buildings already contain their offline light transport.
		// Only moving searchlight/vehicle lights can relight them here.
		if(baked_architecture&&extra.z<0.5){continue;}
		float falloff=city_lamp_distribution(p,s,extra.w,light_data(2,7).xyz);
		if(falloff<0.0005){continue;}
		vec4 power=light_data(i,1);
		bool check_shadow=extra.y>0.5&&(!near_road||extra.y<1.5); // 模式 2 仅在近路面内可省略。
		float shadow=check_shadow?city_visibility(p,n,s.xyz):1.0; // 遮挡倍率。
		vec3 h=normalize(l+v);
		float nh=max(dot(n,h),0.0),vh=max(dot(v,h),0.0);
		float denom=nh*nh*(a2-1.0)+1.0;
		float D=a2/max(3.14159265*denom*denom,0.0001);
		if(anisotropy>0.001){
			float ax=max(alpha*(1.0-anisotropy*0.75),0.045);
			float az=max(alpha*(1.0+anisotropy*2.8),0.08);
			float q=h.x*h.x/(ax*ax)+h.z*h.z/(az*az)+nh*nh;
			D=1.0/max(3.14159265*ax*az*q*q,0.0001);
		}
		float k=(rough+1.0)*(rough+1.0)*0.125;
		float G=(nv/(nv*(1.0-k)+k))*(nl/(nl*(1.0-k)+k));
		vec3 F=f0+(1.0-f0)*pow(1.0-vh,5.0);
		vec3 spec=F*min(D*G/max(4.0*nv*nl,0.001),3.1)*(1.0-anisotropy*0.34);
		vec3 diffuse=(1.0-metal)*albedo*(1.0-F)*0.31831;
		out_c+=(diffuse*1.70+spec)*power.rgb*power.a*falloff*shadow*nl*ao;
	}
	// Lower street traffic carries its own real moving light sources. Limit
	// this secondary budget to nearby transport surfaces.
#ifndef CITY_WET_ROAD
	if(!reduced_quality&&!baked_architecture&&p.z<-64.0&&p.y<13.0){
		int tc=int(light_data(0,7).y+.5);
		for(int i=0;i<6;i++){
			if(i>=tc){break;}
			vec4 s=light_data(i,3),c=light_data(i,4);
			vec3 d=s.xyz-p;
			float dist=length(d);
			if(dist>s.w*1.6){continue;}
			float fall=(1.0-smoothstep(.35,1.6,dist/s.w))/(.32+pow(dist/s.w,2.0));
			out_c+=albedo*c.rgb*c.a*fall*max(dot(n,d/max(dist,.01)),0.0)*.58;
		}
	}
#endif
	vec4 bridge=light_data(4,7);
	if(p.z>-65.0&&p.z<-42.0&&p.y<8.7){
		float covered=1.0-smoothstep(bridge.y-.7,bridge.y+2.0,abs(p.x-bridge.x));
		out_c*=1.0-covered*bridge.z;
	}
	out_c*=precinct_transmission(p);
	vec4 rotor=light_data(1,7);
	if(!reduced_quality&&rotor.z>0.001&&p.y>-0.5&&p.y<4.5){
		vec2 q=(p.xz-rotor.xy)/vec2(3.1,2.4);
		float radius=length(q),angle=atan(q.y,q.x)-rotor.w;
		float blade=exp(-pow(sin(angle*2.0)*radius*4.5,2.0));
		float hub=exp(-dot(q,q)*2.4);
		out_c*=1.0-rotor.z*(1.0-smoothstep(0.45,1.2,radius))*(hub*0.18+blade*0.13);
	}
	return out_c;
}
vec3 city_surface_light(vec3 a,vec3 n,vec3 p,vec3 c,float r,float m,float ao){return city_surface_ex(a,n,p,c,r,m,ao,0.0);}

// Offline BVH-traced scattering data. Periodic X, physical Z, nonuniform
// height slices. Slice interpolation never crosses atlas tile boundaries.
vec4 city_volume_slice(vec3 p,int layer,vec3 ray){
	float route=light_data(3,7).x;
	int width=textureSize(city_volume,0).x;
	float x=fract((p.x-route+city_period*0.5)/city_period)*float(width)-0.5;
	float z=clamp((p.z+1500.0)/1435.0*96.0-.5,0.0,95.0);
	int ix=int(floor(x));int iz=int(floor(z));
	// 两个相邻格点最多跨越一次横向周期，不需要两次整除取余。
	int xa=ix<0?width-1:ix,xb=ix==width-1?0:ix+1;
	int za=layer*96+iz,zb=layer*96+min(iz+1,95);
	vec4 a=texelFetch(city_volume,ivec2(xa,za),0);
	vec4 b=texelFetch(city_volume,ivec2(xb,za),0);
	vec4 c=texelFetch(city_volume,ivec2(xa,zb),0);
	vec4 d=texelFetch(city_volume,ivec2(xb,zb),0);
	a.rgb*=a.rgb;b.rgb*=b.rgb;c.rgb*=c.rgb;d.rgb*=d.rgb;
	vec4 v=mix(mix(a,b,fract(x)),mix(c,d,fract(x)),fract(z));
	vec3 s=v.rgb*.0168;
    // Baked mean incident-light direction and direct/scattered ratio.
    // Positive cos(theta) is forward scattering from a source ahead of
    // the observer. Direction coherence controls anisotropy, so multiple
    // opposing lamps do not invent a strong directional lobe.
    if(!reduced_quality){
        vec2 address=vec2(x+1.5,float(layer*96)+z+.5)/vec2(textureSize(volume_direction,0));
        vec4 dv=textureLod(volume_direction,address,0.0);
        vec3 incident=dv.rgb*2.0-1.0;
        float coherence=clamp(length(incident),0.0,1.0);
        float deep_lobe=smoothstep(210.0,540.0,-p.z);
        float g=mix(.22,.65,deep_lobe)*coherence;
        float ct=dot(incident/max(coherence,.001),ray);
        float phase=(1.0-g*g)/pow(max(1.0+g*g-2.0*g*ct,.08),1.5);
        // Bright nearby billboards should not veil their own buildings.
        // Strong forward scattering belongs to the deep urban light courts.
        float direct_gain=mix(.24,1.28,deep_lobe);
        s*=mix(1.0,clamp(phase,.38,4.5)*direct_gain,dv.a);
    }else{s*=mix(.58,1.0,smoothstep(210.0,540.0,-p.z));}
    float chroma=max(s.r,max(s.g,s.b))-min(s.r,min(s.g,s.b));
    s*=mix(.65,1.22,smoothstep(.00006,.00050,chroma));
	float luma=dot(s,vec3(.2126,.7152,.0722));
	s=mix(s,vec3(luma)*vec3(.83,.93,1.0),.045);
	return vec4(s,v.a*.0052);
}
vec4 city_medium(vec3 p,vec3 ray){
#ifndef CITY_WET_ROAD
	if(p.z>-65.0||p.z<-1500.0||p.y<-18.15||p.y>650.0){
#endif
		float d=exp(-max(p.y+18.15,0.0)/110.0);
		vec3 scatter=vec3(.000018,.000030,.000057)*d;
        if(p.z>-67.0&&p.z<-40.0&&p.y>-.5&&p.y<12.0){
            vec3 field=field_face(p,light_data(3,7).x,3);
            scatter+=field_photometric(field)*.00024*exp(-max(p.y,0.0)/7.0);
        }
        return vec4(scatter,.00014+.00065*d);
#ifndef CITY_WET_ROAD
	}
	int a=0;float lo=-18.15,hi=0.0;
	if(p.y>=480.0){a=10;lo=480.0;hi=650.0;}
	else if(p.y>=330.0){a=9;lo=330.0;hi=480.0;}
	else if(p.y>=225.0){a=8;lo=225.0;hi=330.0;}
	else if(p.y>=155.0){a=7;lo=155.0;hi=225.0;}
	else if(p.y>=110.0){a=6;lo=110.0;hi=155.0;}
	else if(p.y>=75.0){a=5;lo=75.0;hi=110.0;}
	else if(p.y>=48.0){a=4;lo=48.0;hi=75.0;}
	else if(p.y>=28.0){a=3;lo=28.0;hi=48.0;}
	else if(p.y>=12.0){a=2;lo=12.0;hi=28.0;}
	else if(p.y>=0.0){a=1;lo=0.0;hi=12.0;}
	return mix(city_volume_slice(p,a,ray),city_volume_slice(p,a+1,ray),clamp((p.y-lo)/(hi-lo),0.0,1.0));
#endif
}
// Shared path integral for opaque geometry and the actual sky boundary.
// A weak high-altitude aerosol term keeps distance legible without tinting
// the entire framebuffer. Direct volumetric emission comes from world lights.
vec4 city_path(vec3 camera,vec3 p){
    vec3 delta=p-camera;
    float distance=max(length(delta),.001);
    vec3 ray=delta/distance;
    float T=1.0;
    vec3 air=vec3(0.0);
    int samples=reduced_quality?4:(distance>500.0?10:7);
    vec4 art=light_data(8,7);
    float air_gain=mix(1.0,max(art.x,.6),art.w);
    for(int i=0;i<10;i++){
        if(i>=samples){break;}
        float a=float(i)/float(samples),b=float(i+1)/float(samples);
        // Nonlinear quadrature resolves the denser near canyon.
        float t0=pow(a,1.16),t1=pow(b,1.16);
        float ds=(t1-t0)*distance;
        vec3 q=camera+delta*(t0+t1)*.5;
        vec4 med=city_medium(q,ray);
#ifdef CITY_WET_ROAD
        // 高架与镜头一侧的积分点位于所有远景过渡带之前，保留近场介质的原有消光率。
        float extinction=max(med.a,.000001);
#else
        // A second, much thinner aerosol layer occupies the actual upper
        // air volume and leaves near buildings and the road alone.
        float high_air=exp(-max(q.y+18.15,0.0)/480.0);
        float street_air=exp(-max(q.y+18.15,0.0)/82.0)*smoothstep(100.0,250.0,-q.z);
        float deep=smoothstep(100.0,280.0,-q.z);
        float low_air=exp(-max(q.y+18.15,0.0)/29.0)*smoothstep(88.0,230.0,-q.z);
        med.rgb+=vec3(.000004,.000010,.000026)*high_air*deep+vec3(.000007,.000022,.000055)*street_air;
        // Additional real low-altitude aerosol in open-city shots; the
        // existing baked directional emitters stay spatially registered.
        med.rgb+=vec3(.000009,.000017,.000038)*low_air*air_gain;
        med.rgb*=mix(1.0,air_gain,.32*deep);
        float extinction=max(med.a+.00026*high_air*deep+.00025*street_air+.00018*low_air*air_gain,.000001);
#endif
        float tr=exp(-ds*extinction);
        air+=T*med.rgb*(1.0-tr)/extinction;
        T*=tr;
    }
    return vec4(air,T);
}
vec3 commercial_scatter(vec3 camera,vec3 p){
    if(reduced_quality){return vec3(0);}
    vec4 meta=light_data(7,7);
    int count=int(meta.y+.5);
    if(count<=0){return vec3(0);}
    vec3 delta=p-camera;
    float length_ray=length(delta);
    vec3 dir=delta/max(length_ray,.001);
    vec3 sum=vec3(0);
    for(int j=0;j<2;j++){
        if(j>=count){break;}
        int i=int(meta.x+.5)+j;
        vec4 source=light_data(i,0),power=light_data(i,1),extra=light_data(i,2);
        float t=clamp(dot(source.xyz-camera,dir),0.0,length_ray);
        vec3 closest=camera+dir*t;
        vec3 offset=closest-source.xyz;
        float r=source.w*.48;
        float fall=exp(-dot(offset,offset)/max(r*r,.01));
        float angle=extra.w-3.0;
        vec3 n=vec3(sin(angle),0.0,cos(angle));
        float forward=smoothstep(-.08,.38,dot(offset,n)/max(length(offset),.001));
        float integral=min(length_ray,2.0*r)*fall*forward;
        sum+=power.rgb*extra.x*integral*.020*exp(-t*.0007);
    }
    return sum;
}
#include "res://scripts/adventure/midnight_city/heart/curfew.gdshaderinc"
vec3 city_air(vec3 radiance,vec3 p,vec3 camera){
    radiance=district_response(radiance,p);
    // Only the actual road mirror camera is clipped at the reflection plane.
    // A negative virtual city eye is a valid camera, not a reflected ray.
    if(camera.y<-.001&&p.y>=0.0){
        float f=clamp(-camera.y/max(p.y-camera.y,.001),0.0,1.0);
        camera=mix(camera,p,f);
    }
    float distance=max(length(p-camera),.001);
    float tr_near=exp(-distance*.00054);
    vec3 near_scatter=vec3(.005,.011,.022);
    if(p.z>-67.0&&p.z<-40.0&&p.y>-.5&&p.y<12.0){
        vec3 f=field_face(p,light_data(3,7).x,3);
        near_scatter+=field_photometric(f)*.18;
    }
    vec3 near_color=radiance*tr_near+near_scatter*(1.0-tr_near);
    vec3 local_scatter=commercial_scatter(camera,p);
    if(distance<55.0){return near_color+local_scatter;}
    vec4 path=city_path(camera,p);
    vec3 atmospheric=radiance*path.a+path.rgb;
    if(press_current.x>0. && p.z< -74.){
        float loss=smoothstep(11.,94.,-p.z-63.)*press_current.y;
        atmospheric-=path.rgb*vec3(.54,.75,.65)*loss;
    }
    return mix(near_color,atmospheric,smoothstep(55.0,112.0,distance))+local_scatter;
}
