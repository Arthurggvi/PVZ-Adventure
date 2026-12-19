shader_type spatial;
render_mode unshaded, fog_disabled;
// 不把楼体烘焙、直播和车站金属反射同时塞进同一个 GLES 片元程序。
// 默认程序供静态楼面，轨道、桥面、列车及灯具由同一份源码生成交通程序。
#ifndef CITY_TRANSPORT
#define CITY_FACADE
#endif
#include "res://shaders/adventure/midnight_city/world3d_light.gdshaderinc"
#include "res://shaders/adventure/midnight_city/world3d_cinematic_projection.gdshaderinc"
#ifdef CITY_TRANSPORT
#include "res://shaders/adventure/midnight_city/world3d_industrial_surface.gdshaderinc"
#include "res://shaders/adventure/midnight_city/world3d_media_reflection.gdshaderinc"
#endif
uniform bool commercial_mean_enabled=false;
uniform vec3 commercial_mean=vec3(0.0);
uniform bool facade_live=false;
uniform bool train_interior=false;
uniform float urban_life_clock=0.0;
uniform bool route_fixture=false;
uniform float fixture_radiance=5.0;
uniform sampler2D facade_albedo : filter_linear_mipmap, repeat_disable;
uniform sampler2D facade_normal : filter_linear_mipmap, repeat_disable;
uniform sampler2D facade_mask : filter_linear_mipmap, repeat_disable;
uniform sampler2D facade_bounce : filter_linear_mipmap, repeat_disable;
uniform sampler2D facade_room : filter_linear_mipmap, repeat_disable;
uniform sampler2D micro_surface : filter_linear_mipmap, repeat_enable;
#ifdef CITY_FACADE
uniform sampler2D reflection_probes : filter_linear, repeat_disable;
uniform sampler2D reflection_distance : filter_linear, repeat_disable;
uniform sampler2D surface_light : filter_nearest, repeat_disable;
#endif
uniform sampler2D room_vignettes : filter_linear_mipmap, repeat_disable;
uniform int surface_offset=0;
uniform vec3 baked_scale=vec3(1.0);
uniform bool indexed_semantics=false;
#ifdef CITY_FACADE
uniform sampler2D news_content : filter_linear, repeat_disable;
uniform sampler2D previous_news : filter_linear, repeat_disable;
uniform float news_blend=1.0;
uniform bool news_facade = false;
#endif
uniform float district_seed = 0.0;
uniform float window_scale = 1.0;
uniform float room_energy=1.0;
uniform bool windows_enabled=true;
uniform bool neon_district=false;
uniform vec3 neon_fixture_hue=vec3(.26,.63,1.0);
uniform int transport_kind=0;
uniform vec3 media_light_center=vec3(0,37,17.5);
uniform vec3 media_light_extent=vec3(23,15,3.2);
uniform bool train_leading=false;
uniform bool precinct_train=false;
uniform bool industrial_coherent=false;
uniform int precinct_half=0;
uniform float precinct_split_z=-80.0;
varying vec3 wpos;
varying vec3 wnormal;
varying vec3 local_pos;
varying vec4 material_color;
varying vec2 detail_uv;
varying flat vec2 semantic;

void vertex() {
	wpos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	wnormal=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	local_pos=VERTEX;
	baked_local=VERTEX;
	detail_uv=UV;
	semantic=vec2(round(UV2.x),indexed_semantics?round(fract(UV2.y)*128.0)/128.0:UV2.y);
    dedicated_light=vec4(0.0,0.0,0.0,1.0);
#ifdef CITY_FACADE
    if(surface_baked){
        int index=surface_offset+int(floor(UV2.y));
        ivec2 size=textureSize(surface_light,0);
        vec4 value=texelFetch(surface_light,ivec2(index%size.x,index/size.x),0);
        vec3 q=value.rgb*value.rgb*16.0/17.25;
        dedicated_light=vec4(1.25*q/max(vec3(.0001),1.0-q),value.a);
    }
#endif
	material_color=COLOR;

	POSITION=cinematic_position(wpos,VIEW_MATRIX,PROJECTION_MATRIX,CAMERA_POSITION_WORLD);
}

float room_identity(float seed){return city_hash(vec2(seed*79.37,district_seed*51.13));}
float room_active(float seed){
	float occupancy=room_identity(seed);
	float floor_activity=city_hash(vec2(floor(seed*6.0)*0.157,district_seed*13.7));
	return step(occupancy,mix(0.18,0.49,floor_activity));
}
vec3 room_hue(float seed,bool landmark){
	float choice=city_hash(vec2(seed*43.2,district_seed+2.31));
	vec3 warm=mix(vec3(1.0,.69,.38),vec3(1.0,.91,.73),choice);
	vec3 cool=vec3(0.56,0.76,1.0);
	vec3 color=mix(warm,cool,step(0.72,choice)*0.80);
    if(neon_district){
        // Small warm pockets retain human occupation; high-tech interiors
        // are blue-white, violet, and pale cyan at different actual windows.
        if(choice<.12){color=warm;}
        else if(choice<.50){color=mix(vec3(.27,.45,.94),vec3(.72,.88,1.0),choice);}
        else if(choice<.78){color=vec3(.64,.39,.97);}
        else{color=vec3(.43,.79,1.0);}
    }
	if(landmark){color=mix(color,district_hue,0.28);}
	return city_linear(color);
}
vec2 atlas_uv(float style,float variant,vec2 f){
	return (vec2(style*272.0+8.0,variant*272.0+8.0)+clamp(f,vec2(0.001),vec2(0.999))*256.0)/vec2(1360.0,816.0);
}
vec4 aperture_bounds(float style){
	if(style==1.0){return vec4(0.07,0.34,0.93,0.73);}
	if(style==2.0){return vec4(0.20,0.10,0.80,0.84);}
	if(style==3.0){return vec4(0.13,0.19,0.87,0.79);}
	if(style==4.0){return vec4(0.085,0.15,0.915,0.82);}
	return vec4(0.08,0.12,0.92,0.87);
}
// The room pattern is defined in metric facade coordinates. Integrate
// the intersecting apertures when a pixel covers more than one window.
float occupancy_probability(vec2 room,float seed,float kind){
	float floor_active=city_hash(vec2(floor(room.y/4.0),seed*83.0));
	float p=mix(.11,.39,floor_active);
	if(kind==2.0){p*=.83;}
	if(kind==3.0){p*=.72;}
	if(kind==5.0){p=mix(.37,.62,floor_active);}
	return p;
}
vec3 integrated_room(vec2 q,vec2 footprint,float seed,float kind,float style){
	vec2 half_width=clamp(footprint*.5,vec2(.025),vec2(.95));
	vec2 lo=q-half_width,hi=q+half_width;
	vec2 origin=floor(lo);
	vec4 bounds=aperture_bounds(style);
	vec3 sum=vec3(0);
	for(int y=0;y<3;y++){
		for(int x=0;x<3;x++){
			vec2 room=origin+vec2(float(x),float(y));
			vec2 overlap=max(min(hi,room+bounds.zw)-max(lo,room+bounds.xy),vec2(0));
			float area=overlap.x*overlap.y;
			if(area<=.00001){continue;}
			float probability=occupancy_probability(room,seed,kind);
			float occupied=step(city_hash(room+seed*vec2(71.1,19.3)),probability);
			float identity=city_hash(room*vec2(1.13,3.27)+seed*13.0);
			vec3 hue=room_hue(seed+identity*37.0,kind==5.0);
			float power=mix(.45,3.8,pow(identity,1.9))*(kind==5.0?1.06:1.0);
			sum+=hue*occupied*(.45*power+.26)*area;
		}
	}
	sum/=max((hi.x-lo.x)*(hi.y-lo.y),.0001);
	float aperture=(bounds.z-bounds.x)*(bounds.w-bounds.y);
	float probability=kind==5.0?.495:(kind==2.0?.295:(kind==3.0?.255:.355));
	vec3 mean=(neon_district?vec3(.30,.43,.82):vec3(.65,.48,.31))*probability*aperture*.65;
	if(kind==5.0){mean=mix(mean,city_linear(district_hue)*probability*aperture*.85,.28);}
	return mix(sum,mean,smoothstep(1.25,2.65,max(footprint.x,footprint.y)));
}
#ifdef CITY_FACADE
// Baked angular radiance: two heights, three facade directions per
// building. Rays were intersected against the actual authored city.
// Rough surfaces use the diffuse environment rather than a mirror image.
vec2 oct_project(vec3 d){
	d/=max(abs(d.x)+abs(d.y)+abs(d.z),.0001);
	vec2 p=d.xz;
	if(d.y<0.0){
		p=(1.0-abs(p.yx))*mix(vec2(-1.0),vec2(1.0),step(vec2(0),p));
	}
	return p*.5+.5;
}
vec3 probe_position(int face,int level){
    vec3 p=(baked_bounds_min+baked_bounds_max)*.5;
    p.y=mix(baked_bounds_min.y,baked_bounds_max.y,level==0?.12:.56);
    if(face==0){p.x=baked_bounds_max.x+.32/baked_scale.x;}
    else if(face==1){p.x=baked_bounds_min.x-.32/baked_scale.x;}
    else{p.z=baked_bounds_max.z+.32/baked_scale.z;}
    return p;
}
vec2 probe_address(int tile,vec3 r){
    return vec2(float(tile%24)*34.0,float(tile/24)*34.0)+vec2(1.5)+oct_project(r)*31.0;
}
vec3 reflected_probe_tile(int face,int h,vec3 r){
	int tile=baked_light_index*6+face*2+h;
	vec2 sz=vec2(textureSize(reflection_probes,0));
	vec2 texel=probe_address(tile,r);
    if(surface_baked){
        float enc=texture(reflection_distance,texel/sz).r;
        float dist=max(1.0,exp2(enc*log2(951.0))-1.0);
        vec3 offset=(local_pos-probe_position(face,h))*baked_scale;
        // Distance-guided approximate parallax correction; limit distortion
        // for rays hitting geometry extremely near the probe.
        vec3 corrected=normalize(r*dist+offset);
        float valid=smoothstep(1.0,6.0,dist)*(1.0-smoothstep(620.0,950.0,dist));
        texel=probe_address(tile,normalize(mix(r,corrected,valid*.72)));
    }
	vec2 q=texel-.5;ivec2 i=ivec2(floor(q));vec2 f=fract(q);
    vec3 a=texelFetch(reflection_probes,i,0).rgb;
    vec3 b=texelFetch(reflection_probes,i+ivec2(1,0),0).rgb;
    vec3 c=texelFetch(reflection_probes,i+ivec2(0,1),0).rgb;
    vec3 d=texelFetch(reflection_probes,i+ivec2(1,1),0).rgb;
    return mix(mix(a*a,b*b,f.x),mix(c*c,d*d,f.x),f.y)*4.0;
}
vec3 reflected_city(vec3 n,vec3 r){
	float h=clamp((local_pos.y-baked_bounds_min.y)/max(baked_bounds_max.y-baked_bounds_min.y,.01),0.0,1.0);
	float blend=smoothstep(.12,.56,h);
	int side=n.x>=0.0?0:1;
	// Two facade probes, smoothly weighted for chamfered corners.
	vec3 a=mix(reflected_probe_tile(side,0,r),reflected_probe_tile(side,1,r),blend);
	vec3 b=mix(reflected_probe_tile(2,0,r),reflected_probe_tile(2,1,r),blend);
	return mix(a,b,abs(n.z)/(abs(n.x)+abs(n.z)+.0001));
}
#endif
// Filtered grid coverage: thin mullions remain stable under minification.
float aperture_axis(float f,float a,float b,float footprint){
	float w=max(.001,footprint*.5);
	float resolved=smoothstep(a-w,a+w,f)*(1.0-smoothstep(b-w,b+w,f));
	return mix(resolved,max(0.0,b-a),smoothstep(.35,1.25,footprint));
}
void fragment() {
    if(precinct_half==1&&wpos.z>=precinct_split_z){discard;}
    if(precinct_half==2&&wpos.z<precinct_split_z){discard;}
	vec3 eye=optical_eye(wpos,CAMERA_POSITION_WORLD);
	if(reflected_lens(CAMERA_POSITION_WORLD)&&wpos.y<0.012){discard;}
	vec3 n=normalize(wnormal);
	vec3 color=material_color.rgb;
	float kind=floor(semantic.x+0.5);
	float seed=semantic.y+district_seed;
	vec3 base=vec3(0.29,0.30,0.32)*color;
	float rough=0.72,metal=0.11,ao=0.93;
	vec3 em=vec3(0.0),bounce=vec3(0.0);
	float glass_weight=0.0;
	vec3 micro=texture(micro_surface,detail_uv*0.29).rgb;
	float variation=0.88+micro.r*0.20;
	// Far and middle structures: meter-scaled repeated bays, three independent
	// room layouts, emissive source cores and local offline transport.
	if(kind>=1.0&&kind<=5.0){
		float style=kind-1.0;
		vec2 cell=vec2(1.75,3.25);
		if(kind==2.0){cell=vec2(2.55,3.05);}
		if(kind==3.0){cell=vec2(1.48,3.10);}
		if(kind==4.0){cell=vec2(2.05,3.25);}
		if(kind==5.0){cell=vec2(1.20,2.75);}
		vec2 q=detail_uv/(cell*window_scale);
		vec2 room=floor(q);
		vec2 f=fract(q);
		float id=city_hash(room+seed*vec2(71.1,19.3));
		float floor_active=city_hash(vec2(floor(room.y/4.0),seed*83.0));
		float probability=mix(0.11,0.39,floor_active);
		if(kind==2.0){probability*=0.83;}
		if(kind==3.0){probability*=0.72;}
		if(kind==5.0){probability=mix(.37,.62,floor_active);}
		float occupied=step(id,probability);
		float footprint=max(length(dFdx(q)),length(dFdy(q)));
		occupied=mix(occupied,probability,smoothstep(0.60,1.7,footprint));
		float identity=city_hash(room*vec2(1.13,3.27)+seed*13.0);
		float variant=floor(identity*2.999);
		vec2 uv=atlas_uv(style,variant,f);
		vec2 gs=vec2(256.0)/vec2(1360.0,816.0);
		vec2 gx=dFdx(q)*gs,gy=dFdy(q)*gs;
		vec3 a=textureGrad(facade_albedo,uv,gx,gy).rgb;
		vec4 mask=textureGrad(facade_mask,uv,gx,gy);
		vec3 detail_n=textureGrad(facade_normal,uv,gx,gy).rgb*2.0-1.0;
		vec3 tangent=normalize(cross(vec3(0,1,0),n)+vec3(0.00001,0,0));
		n=normalize(n+tangent*detail_n.x*0.36+vec3(0,1,0)*detail_n.y*0.36);
		base=a*sqrt(max(color,vec3(0.0)))*variation*.83;
		rough=mask.r;metal=mask.g;ao=mask.b;
		glass_weight=mask.a*.55;
		vec3 room_tex=textureGrad(facade_room,uv,gx,gy).rgb;
		vec3 transfer=textureGrad(facade_bounce,uv,gx,gy).rgb;
		vec3 hue=room_hue(seed+identity*37.0,kind==5.0);
		float power=mix(0.30,2.35,pow(identity,2.0));
		if(kind==5.0){power*=1.06;}
		em=hue*mask.a*occupied*(room_tex.r*power+room_tex.b*1.4);
		vec2 pixel_footprint=abs(dFdx(q))+abs(dFdy(q));
		float distance=length(wpos-eye);
		float view_depth=max(-(VIEW_MATRIX*vec4(wpos,1.0)).z,1.0);
		float focal=PROJECTION_MATRIX[0][0]*VIEWPORT_SIZE.x*.5;
		// Motion footprint is projected from actual world travel, so far
		// skyline retains its stable tiny windows, not a screen-wide smear.
		float motion_pixels=light_data(5,7).x*focal/view_depth;
		float close_weight=1.0-smoothstep(160.0,630.0,distance);
		// City exposure is reconstructed once from depth after opaque rendering.
		float minification=smoothstep(.27,.95,max(pixel_footprint.x,pixel_footprint.y));
		if(minification>.001){
			em=mix(em,integrated_room(q,pixel_footprint,seed,kind,style),minification);
		}
		bounce=hue*transfer.r*occupied*power*0.58;
		base+=vec3(0.013,0.021,0.035)*mask.a;
	// Near buildings: actual recessed panes and physical illuminated jambs.
#ifdef CITY_FACADE
    // 凹窗与门框只属于固定建筑。交通模型仍保留普通窗格。
	}else if(kind>=12.0&&kind<=16.0){
		float style=kind-12.0;
		float identity=room_identity(seed);
		float variant=floor(city_hash(vec2(seed*19.0,3.17))*2.999);
		vec4 bound=aperture_bounds(style);
		vec2 f=mix(bound.xy,bound.zw,detail_uv);
		vec2 uv=atlas_uv(style,variant,f);
		vec3 r=texture(facade_room,uv).rgb;
		float occupied=room_active(seed);
		float power=mix(0.58,4.2,identity*identity);
		vec3 hue=room_hue(seed,false);
		base=vec3(0.055,0.073,0.100)*(0.91+micro.r*0.15);
		rough=0.18+micro.g*0.17;metal=0.11;ao=0.87;
		// Ceiling sources remain distinct from the lit room and its dark sill.
		em=hue*occupied*(r.r*power+r.b*1.65);
	}else if(kind==17.0||kind==18.0){
		base=vec3(0.38,0.36,0.35)*sqrt(max(color,vec3(0)))*variation;
		rough=0.72;metal=0.11;ao=0.72;
		float occupied=room_active(seed);
		float power=mix(0.58,4.2,pow(room_identity(seed),2.0));
		float transfer=(0.030+0.16*pow(clamp(detail_uv.x,0.0,1.0),1.8));
		if(kind==18.0){transfer=0.018+0.15*pow(clamp(1.0-detail_uv.y,0.0,1.0),1.7);}
		bounce=room_hue(seed,false)*occupied*power*transfer;
#endif
	}else if(kind>=25.0&&kind<=31.0){
        // Metric material families: each surface has a different response,
        // independent of window occupancy and district colour.
        vec2 q=detail_uv;
        float grain=texture(micro_surface,q*0.74).r;
        float joint=1.0;
        if(kind==25.0){
            vec2 brick=q/vec2(.255,.082);
            brick.x+=mod(floor(brick.y),2.0)*.5;
            vec2 f=fract(brick);
            vec2 aa=max(fwidth(brick),vec2(.015));
            joint=smoothstep(.025,.025+aa.x,min(f.x,1.0-f.x))*smoothstep(.09,.09+aa.y,min(f.y,1.0-f.y));
            base=mix(vec3(.36,.34,.31),vec3(.53,.31,.22)*sqrt(max(color,vec3(.01))),joint)*(.8+.35*grain);
            rough=.86;metal=.02;ao=.9;
        }else if(kind==26.0){
            vec2 panel=fract(q/vec2(3.4,2.8));
            float seam=smoothstep(.008,.035,min(min(panel.x,1.0-panel.x),min(panel.y,1.0-panel.y)));
            base=vec3(.49,.48,.45)*sqrt(max(color,vec3(.01)))*(.75+.27*grain)*mix(.62,1.0,seam);
            rough=.84;metal=.015;ao=.86;
        }else if(kind==27.0||kind==31.0){
            vec2 panel=fract(q/vec2(1.9,3.25));
            float frame=smoothstep(.018,.038,min(min(panel.x,1.0-panel.x),min(panel.y,1.0-panel.y)));
            base=mix(vec3(.20,.25,.29),vec3(.06,.13,.17)*sqrt(max(color,vec3(.01))),frame);
            rough=mix(.52,.13,frame);metal=mix(.55,.04,frame);ao=.95;glass_weight=frame;
        }else if(kind==28.0){
            float rib=.68+.32*sin(q.x*29.0);
            base=vec3(.40,.44,.46)*sqrt(max(color,vec3(.01)))*(.77+.23*grain)*rib;
            rough=.32+.23*micro.g;metal=.76;ao=.92;
        }else if(kind==29.0){
            vec2 p=fract(q/vec2(1.15,.62));
            float seam=smoothstep(.011,.032,min(min(p.x,1.0-p.x),min(p.y,1.0-p.y)));
            base=vec3(.65,.60,.49)*sqrt(max(color,vec3(.01)))*(.83+.20*grain)*mix(.72,1.0,seam);
            rough=.70;metal=.025;ao=.92;
        }else{
            float interior=pow(max(0.0,1.0-abs(fract(q.x*.20)-.5)*2.0),.6);
            base=vec3(.13,.16,.18);rough=.19;metal=.06;
            em=city_linear(vec3(.95,.75,.49))*(.25+interior*.85);
        }
	}else if(kind>=34.0&&kind<=42.0){
		// Premium architecture: glazed lobby, smoked curtain wall, brushed
		// aluminium/bronze, office modules, hotel ribbons, spandrels and LEDs.
		vec2 q=detail_uv;
		float grain=texture(micro_surface,q*.37).r;
		if(kind==34.0||kind==35.0||kind==38.0||kind==39.0){
			vec2 cell=kind==34.0?vec2(3.4,6.8):(kind==39.0?vec2(3.2,4.1):vec2(3.15,3.65));
			vec2 room=q/cell;
			vec2 f=fract(room);
			vec2 fp=max(fwidth(room),vec2(.002));
			float opening=aperture_axis(f.x,.035,.965,fp.x)*aperture_axis(f.y,.09,.87,fp.y);
			float sill=aperture_axis(f.y,.86,.96,fp.y);
			float row=city_hash(vec2(floor(room.y),seed*39.3));
			float bay=city_hash(floor(room)+seed*vec2(43.5,77.2));
			float group=city_hash(vec2(floor(room.x/3.0),floor(room.y/2.0))+seed*23.1);
			float probability=kind==34.0?.65:(kind==35.0?.045:(kind==39.0?.40:mix(.07,.38,row)));
			float lit=mix(step(bay,probability)*step(.13,group),probability*.87,smoothstep(.38,1.2,max(fp.x,fp.y)));
			vec3 pane=kind==35.0?vec3(.065,.085,.11):(kind==39.0?vec3(.18,.155,.13):(kind==34.0?vec3(.13,.165,.19):vec3(.085,.12,.15)));
			vec3 frame_color=kind==39.0?vec3(.29,.24,.18):(kind==34.0?vec3(.28,.27,.24):vec3(.18,.21,.24));
			base=mix(frame_color,pane*sqrt(max(color,vec3(.01))),opening);
			base=mix(base,vec3(.21,.24,.27),sill*.52);
			rough=mix(.52,kind==35.0?.13:.21,opening);
			metal=mix(.49,.035,opening);
			glass_weight=opening;
			float ceiling=aperture_axis(f.y,.75,.86,fp.y);
			float room_gradient=.18+.82*pow(clamp(f.y,0.0,1.0),2.6);
			float blinds=kind==39.0?mix(.5,1.0,smoothstep(.27,.33,fract(f.x*5.0))):1.0;
			vec3 hue=mix(vec3(1.,.73,.43),vec3(.66,.83,1.),step(kind==39.0?.86:.58,bay));
			if(kind==34.0){hue=mix(vec3(1.,.78,.46),vec3(.76,.89,1.),.28);}
			if(kind==39.0){room_gradient*=.9+.1*group;}
			em=city_linear(hue)*opening*lit*blinds*(room_gradient*.82+ceiling*.68);
			// Dark glass of the monumental tower remains a large, continuous
			// surface with real reflectance and isolated bright bands.
			if(kind==35.0){em*=.30;}
			ao=.95;
		}else if(kind==36.0||kind==37.0){
			float brushing=texture(micro_surface,q*vec2(.18,1.7)).g;
			base=(kind==36.0?vec3(.58,.64,.70):vec3(.64,.48,.29))*sqrt(max(color,vec3(.01)))*(.86+.23*brushing);
			rough=kind==36.0?.24:.31;metal=.82;ao=.93;glass_weight=.28;
		}else if(kind==40.0){
			base=vec3(.14,.18,.22)*sqrt(max(color,vec3(.01)))*(.85+.20*grain);
			rough=.34;metal=.56;ao=.90;
		}else{
			base=vec3(.22,.25,.28);rough=.23;metal=.05;ao=.96;
			em=kind==42.0?vec3(2.1,.18,.035):city_linear(color)*5.1;
		}
#ifdef CITY_FACADE
    // 大厅玻璃独有的室内视差与人物剪影。
    }else if(kind>=44.0&&kind<=46.0){
        // Geometry owns the frame and its module. Every pane has its own
        // 0..1 coordinates, and actual room vignettes rendered offline in
        // Blender. View-dependent parallax is confined to the glass opening.
        vec2 f=vec2(detail_uv.x,1.0-detail_uv.y);
        vec3 v=normalize(eye-wpos);
        vec3 tangent=normalize(cross(vec3(0,1,0),n)+vec3(.00001,0,0));
        float vn=max(dot(v,n),.19);
        vec2 parallax=vec2(-dot(v,tangent),dot(v,vec3(0,1,0)))/vn;
        float room_id=kind-44.0;
        vec2 room_uv=clamp(f+clamp(parallax,vec2(-1.2),vec2(1.2))*vec2(.18,.13),vec2(.018),vec2(.982));
        vec2 atlas_uv=vec2((room_id+room_uv.x)/3.0,room_uv.y);
        vec3 interior=city_linear(texture(room_vignettes,atlas_uv).rgb);
        float minification=smoothstep(.12,.75,max(length(dFdx(f)),length(dFdy(f))));
        interior=mix(interior,kind==45.0?vec3(.27,.15,.077):vec3(.16,.23,.31),minification*.84);
        float id=city_hash(vec2(seed*97.13,district_seed*31.17));
        float probability=kind==46.0?.74:kind==45.0?.48:.30;
        float lit=mix(step(id,probability),probability,minification*.48);
        float shade=mix(.035,.80,lit);
        float grazing=pow(1.0-clamp(vn,0.0,1.0),4.0);
        base=kind==45.0?vec3(.085,.068,.058):vec3(.044,.065,.090);
        rough=kind==46.0?.15:kind==45.0?.23:.16;
        metal=.025;ao=.96;glass_weight=1.0;
        float aperture=smoothstep(.0,.028,min(min(f.x,1.0-f.x),min(f.y,1.0-f.y)));
        vec3 tint=kind==45.0?vec3(1.0,.87,.69):vec3(.80,.93,1.0);
        // A small number of occupants move within illuminated lobby
        // windows. The sill/aperture masks keep them behind the glazing.
        float tt=reduced_quality?0.0:urban_life_clock;
        float cx=.5+.24*sin(tt*.38+seed*12.0);
        vec2 q=(f-vec2(cx,.36))/vec2(.10,.16);
        float head=1.0-smoothstep(.82,1.15,length(q-vec2(0.0,.96)));
        float shoulders=(1.0-smoothstep(.80,1.12,abs(q.x)))*(1.0-smoothstep(.80,1.1,abs(q.y+.38)));
        float person=max(head,shoulders)*step(.48,id)*(1.0-minification);
        interior*=1.0-person*.70;
        em=interior*tint*shade*aperture*(1.0-.86*grazing)*2.05;
        bounce=interior*lit*.025;
        // A faint change in glass normal breaks the plastic uniformity
        // without changing the actual frame or doubling window grids.
        float tiny=(texture(micro_surface,local_pos.xy*.27).r-.5)*.013;
        n=normalize(n+tangent*tiny);
        // Edge-sealed pane: a dark gasket and polished interior glass
        // separate mullions from the reflected light.
        float gasket=smoothstep(.008,.036,min(min(f.x,1.0-f.x),min(f.y,1.0-f.y)));
        glass_weight*=gasket;
        base*=mix(.58,1.0,gasket);
        em*=gasket;
#endif
    }else if(kind==50.0){
        // Physical recessed warm area emitter. Framing and transverse
        // ribs are distinct geometry, not a screen-space glow card.
        base=vec3(.28,.18,.10);rough=.42;metal=.12;ao=.96;
        float edge=smoothstep(.02,.16,min(fract(detail_uv.x/4.0),1.0-fract(detail_uv.x/4.0)));
        float vertical=.38+.62*exp(-pow((local_pos.y-115.0)/117.0,2.0));
        float cells=smoothstep(.055,.12,min(fract(local_pos.y/8.0),1.0-fract(local_pos.y/8.0)));
        em=vec3(7.0,2.05,.24)*vertical*(.70+.30*edge)*mix(.60,1.0,cells);
#ifdef CITY_FACADE
    // 固定建筑门面及招牌，不参与交通网格。
    }else if(kind==49.0){
        base=vec3(.17,.16,.13);rough=.31;metal=.05;ao=.92;
        em=city_linear(color)*4.3;
	}else if(kind==32.0){
		// Signal tower: tightly structured emerald facade with independent
		// glazing and integrated facade lighting, not a coloured overlay.
		vec2 q=detail_uv/vec2(1.35,2.8);
		vec2 f=fract(q);
		float id=city_hash(floor(q)+seed);
		vec2 aa=max(fwidth(q),vec2(.025));
		float window_mask=smoothstep(.055,.055+aa.x,min(f.x,1.0-f.x))*smoothstep(.23,.23+aa.y,min(f.y,1.0-f.y));
		float occupation=mix(step(.13,id),.87,smoothstep(.35,1.1,max(aa.x,aa.y)));
		base=vec3(.045,.16,.115)*(.8+.2*micro.r);
		rough=.21;metal=.08;ao=.93;
		float belt=.55+.45*smoothstep(.14,.48,abs(fract(local_pos.y/58.0)-.5));
        float region=.72+.28*city_hash(vec2(floor(local_pos.x/13.0),floor(local_pos.y/29.0)));
        em=vec3(.50,3.9,.42)*window_mask*occupation*belt*region*1.22;
		glass_weight=.32;
	}else if(kind==33.0){
		// Architectural gold lighting strips; physical geometry carries the
		// long bands and vertical shaft, not the window atlas.
		float module=fract(detail_uv.x/.70);
		float segment=mix(smoothstep(.015,.08,min(module,1.0-module)),1.0,smoothstep(.1,.7,fwidth(module)));
		base=vec3(.34,.22,.08);rough=.28;metal=.42;
		em=vec3(30.0,13.2,1.7)*segment;
#endif
	}else if(kind==6.0){
		base=vec3(0.28,0.28,0.29)*sqrt(max(color,vec3(0)))*variation;rough=0.77;metal=0.24;
	}else if(kind==7.0){
		base=vec3(0.18)*color;rough=0.22;metal=0.1;
		em=route_fixture?city_linear(district_hue)*fixture_radiance:city_linear(color)*3.0;
	}else if(kind==19.0){
		base=vec3(.14,.12,.10);rough=.28;metal=.12;
		em=city_linear(mix(color,district_hue,.78))*8.0;
#ifdef CITY_TRANSPORT
    // 交通模型使用道路、车站及列车语义，固定楼面没有这些三角面。
    }else if(kind>=96.0&&kind<=104.0){
        // Dedicated industrial materials: small scale, low-amplitude grain.
        // Paint does not inherit concrete weathering or large facade mottles.
        float fine=texture(micro_surface,detail_uv*vec2(7.0,6.0)).r;
        if(kind==96.0){
            base=color;rough=.25;metal=.38;ao=.96;
        }else if(kind==97.0){
            float brush=texture(micro_surface,detail_uv*vec2(.18,13.0)).g;
            base=color;rough=.28;metal=.80;ao=.94;
        }else if(kind==98.0){
            base=color;rough=.48;metal=.43;ao=.92;
        }else if(kind==99.0){
            float grain=texture(micro_surface,detail_uv*3.6).b;
            float wear=texture(micro_surface,detail_uv*.18).r;
            base=color*(.91+.10*grain)*(.94+.09*wear);rough=.78;metal=.015;ao=.94;
        }else if(kind==100.0){
            base=color*(.90+.12*fine);rough=.88;metal=.015;ao=.88;
        }else if(kind==101.0){
            base=color*(.95+.08*fine);rough=.54;metal=.025;ao=.95;
        }else if(kind==102.0||kind==103.0){
            base=color*.22;rough=.20;metal=.06;ao=.94;
            float on=kind==102.0?(train_leading?1.0:0.0):(train_leading?0.0:1.0);
            em=city_linear(color)*on*(kind==102.0?5.0:3.1);
        }else{
            base=color*.68;rough=.27;metal=.04;ao=.96;
            em=city_linear(color)*2.1;
        }
    }else if(kind>=90.0&&kind<=95.0){
        // Dedicated close-range material semantics. Physical highlights
        // on machined metal and wet asphalt remain distinct from emission.
        vec2 metric=detail_uv;
        float fine=texture(micro_surface,metric*2.1).r;
        float broad=texture(micro_surface,metric*.23).g;
        if(kind==90.0){
            base=color*(.77+.22*fine)*mix(.83,1.06,broad);
            rough=.51;metal=.42;ao=.91;
        }else if(kind==91.0){
            float brush=texture(micro_surface,metric*vec2(.35,2.5)).g;
            base=color*(.68+.16*brush);rough=.39;metal=.66;ao=.93;
        }else if(kind==92.0){
            base=color*.41;rough=.16;metal=.08;ao=.97;glass_weight=.75;
        }else if(kind==93.0){
            base=color*.63*(.90+.13*fine);rough=.74;metal=.09;ao=.85;
        }else if(kind==94.0){
            // Metric asphalt grain, wheel tracks and patchy surface water.
            float aggregate=texture(micro_surface,metric*3.8).r;
            float wet=smoothstep(.44,.83,texture(micro_surface,metric*vec2(.16,.055)).g);
            float track=exp(-pow((abs(metric.x)-1.84)/.64,2.0));
            base=mix(vec3(.205,.222,.241),vec3(.183,.201,.225),wet*.40+track*.14);
            base*=.94+.12*aggregate;
            rough=mix(.73,.42,wet*.62);metal=.02;ao=.95;
        }else{
            base=color*(.88+.12*fine);rough=.50;metal=.06;ao=.94;
        }
	}else if(kind==20.0){
		// Asphalt and stone paving have their own microstructure and finish.
		base=(transport_kind==4?vec3(.25,.255,.27):vec3(.18,.185,.20))*(.83+.24*micro.r);
		rough=.68-.13*micro.g;metal=.02;ao=.96;
	}else if(kind==21.0){
		base=vec3(.54,.53,.47);rough=.76;metal=.02;ao=.96;
	}else if(kind==22.0||kind==23.0||kind==24.0){
		base=vec3(.13,.12,.10);
		rough=.35;metal=.07;
		vec3 hue=kind==22.0?vec3(1,.18,.06):(kind==23.0?vec3(1,.72,.36):vec3(.18,.78,.52));
		em=city_linear(hue)*2.6;
#endif
	}else if(kind==8.0){
		base=vec3(0.20,0.025,0.015);em=vec3(2.8,0.045,0.012);
	}else if(kind==9.0){
		base=vec3(0.33,0.34,0.36)*sqrt(max(color,vec3(0)))*variation;
		rough=0.40+micro.g*0.19;metal=0.60;
	}else if(kind==10.0){
		float slot=smoothstep(0.29,0.42,fract(detail_uv.y*3.25));
		base=vec3(0.30,0.30,0.31)*sqrt(max(color,vec3(0)))*variation*mix(0.36,1.0,slot);
		rough=0.66;metal=0.38;ao=mix(0.50,1.0,slot);
	}else{
		base=vec3(0.39,0.38,0.36)*sqrt(max(color,vec3(0)))*variation;
		rough=0.81;metal=0.08;ao=0.86+0.13*micro.g;
	}
	// Age the real construction surfaces, not the camera. Different
	// scales preserve broad masonry masses and localized runoff at joints.
	if(kind==0.0||kind==17.0||kind==18.0||kind==25.0||kind==26.0||kind==29.0){
		float streak=texture(micro_surface,detail_uv*vec2(.085,.012)+seed*.037).g;
		float deposit=texture(micro_surface,detail_uv*.057+vec2(seed*.11,.13)).r;
		float weather=mix(.79,1.11,streak)*mix(.86,1.06,deposit);
		float wall=1.0-abs(n.y);
		base*=mix(1.0,weather,wall*.72);
		rough=clamp(rough+(deposit-.5)*.12,.13,1.0);
	}
	if(kind==9.0||kind==28.0||kind==36.0||kind==37.0||kind==40.0){
		float oxidation=texture(micro_surface,detail_uv*vec2(.091,.035)+seed).b;
		base*=mix(.82,1.08,oxidation);
		rough=clamp(rough+(oxidation-.5)*.10,.09,1.0);
	}
	vec3 dn1=dFdx(n),dn2=dFdy(n);
	float variance=clamp((dot(dn1,dn1)+dot(dn2,dn2))*.32,0.0,.28);
	rough=sqrt(clamp(rough*rough+variance,.013,1.0));
	// The original railway mesh has individually modeled glazing at kind 2.
	// Its occupied cabin is distinct from an office facade.
	if(train_interior&&kind==2.0){
		vec2 pane=vec2(fract((local_pos.x+16.1)/2.55),clamp((local_pos.y-1.39)/1.12,0.0,1.0));
		float seed2=city_hash(vec2(floor((local_pos.x+16.1)/2.55),3.7));
		float bob=sin(urban_life_clock*.83+seed2*6.2)*.018;
		vec2 person=(pane-vec2(.54+bob,.43))/vec2(.14,.24);
		float head=1.0-smoothstep(.82,1.16,length(person-vec2(0,.75)));
		float body=(1.0-smoothstep(.65,1.12,abs(person.x)))*(1.0-smoothstep(.85,1.1,abs(person.y+.65)));
		float silhouette=max(head,body)*step(.26,seed2);
		base=vec3(.07,.10,.13);
		em=mix(vec3(.46,.65,.70),vec3(.012,.017,.025),silhouette)*.72;
		rough=.17;metal=.03;glass_weight=.42;
	}
    if(neon_district){
        // Actual fixture surfaces share the district light sources. Ordinary
        // wall pigments remain dark steel, rather than emissive RGB objects.
        base=mix(base,base*vec3(.66,.82,1.08),.76);
        if(kind==7.0||kind==19.0||kind==22.0||kind==23.0||kind==24.0||kind==41.0||kind==49.0){
            float peak=max(em.r,max(em.g,em.b));
            em=mix(em,city_linear(neon_fixture_hue)*peak,.92);
        }else if((kind==30.0||kind==34.0||kind==35.0||kind==44.0||kind==45.0||kind==46.0)&&em.r>em.b*1.20){
            float keep=step(.89,room_identity(seed));
            float peak=max(em.r,max(em.g,em.b));
            em=mix(city_linear(vec3(.62,.75,1.0))*peak,em,keep);
        }
    }
	if(!windows_enabled && ((kind>=1.0&&kind<=5.0)||(kind>=12.0&&kind<=18.0)||kind==30.0||kind==32.0||kind==34.0||kind==35.0||kind==38.0||kind==39.0||(kind>=44.0&&kind<=46.0)||kind==49.0)){em=vec3(0);bounce=vec3(0);}
	if(surface_baked){ao*=mix(.24,1.0,dedicated_light.a);}
    // Recessed structural lights and landmark strips are the heroes;
    // occupied room windows remain small, varied subordinate detail.
    float architectural_emitter=(kind==50.0||kind==32.0||kind==33.0||kind==19.0||kind==49.0)?1.20:0.72;
#ifdef CITY_TRANSPORT
    bool finished_metal=kind==90.0||kind==91.0||(kind>=96.0&&kind<=98.0);
    if(industrial_coherent&&(finished_metal||kind==100.0||kind==101.0)){
        float wear=kind==96.0?.77:kind==97.0?1.0:kind==98.0?.92:kind==100.0?.52:kind==101.0?.44:.77;
        vec3 finished_base;
        industrial_surface(detail_uv,base,wear,0.0,n,rough,metal,finished_base);
        base=finished_base;
    }
#endif
	vec3 radiance=city_surface_light(city_linear(base),n,wpos,eye,rough,metal,ao)+em*room_energy*architectural_emitter+bounce*room_energy*ao;
#ifdef CITY_TRANSPORT
    if(industrial_coherent&&finished_metal&&media_reflection_enabled){
        vec3 V=normalize(eye-wpos);
        vec3 R=reflect(-V,n);
        vec3 F0=mix(vec3(.038),city_linear(base),metal);
        float f=pow(1.-max(dot(V,n),0.),4.);
        vec3 F=F0+(1.-F0)*f;
        radiance+=media_surface_reflection(wpos,R,rough)*F*(1.-rough*.72)*.60;
    }
#endif
#ifdef CITY_FACADE
	// The sky and nearby city enter smooth surfaces through a directional,
	// geometry-baked specular probe. It is not a repeated screen overlay.
	if(baked_architecture&&glass_weight>.01&&!reduced_quality){
		vec3 v=normalize(eye-wpos);
		vec3 r=reflect(-v,n);
		float fresnel=.055+.945*pow(1.0-clamp(dot(n,v),0.0,1.0),5.0);
		vec3 reflection=reflected_city(n,r);
		float smoothness=1.0-smoothstep(.22,.78,rough);
		// Broad pane normals and the genuine directional reflection probe
		// carry the wall; tiny interior window highlights stay subordinate.
		float wall_variation=.76+.24*texture(micro_surface,local_pos.xy*.031+local_pos.zy*.017).g;
		radiance+=reflection*glass_weight*smoothness*(.14+1.68*fresnel)*mix(.38,1.0,ao)*wall_variation;
	}
#endif
#ifdef CITY_TRANSPORT
	// Physically located fixture pools on the lower road and adjacent deck.
	// Each pool follows the authored lamp geometry, not the screen.
	if((kind==20.0||kind==21.0)&&n.y>.5&&transport_kind>0){
		float pool=0.0;
		if(transport_kind==1||transport_kind==6){
			// Match the actual lamp-head positions in avenue(): 32 m spacing, -18 m phase.
			float dx=abs(abs(local_pos.x)-(transport_kind==6?8.14:5.513));
			float dz=abs(mod(local_pos.z+18.0+16.0,32.0)-16.0);
			pool=2.35*exp(-dx*dx/53.0-dz*dz/105.0);
			// Indirect street bounce keeps the carriageway readable between the luminaires.
			radiance+=city_linear(base)*vec3(.32,.39,.52)*.8;
		}else if(transport_kind==7){
			// Collectors run along X and have no independent row of lamps.
			radiance+=city_linear(base)*vec3(.33,.39,.49)*.82;
		}else if(transport_kind==2){
			pool=.31+.69*exp(-pow((abs(local_pos.z)-2.8)/2.0,2.0));
		}else{
			pool=.14+.30*exp(-pow(local_pos.x/3.5,2.0));
		}
		radiance+=city_linear(base)*vec3(.95,.62,.31)*pool*.74;
	}
	// Diffuse environment illumination of the real close structure, with
	// distinct warm side and cooler overhead reflectance. Emission remains
	// tied to actual marker lamps, not the whole object.
	if((transport_kind==4||transport_kind==5)&&!precinct_enabled){
		float top=.23+.46*max(n.y,0.0);
		float side=.24*max(n.z,0.0)+.17*max(n.x,0.0);
		radiance+=city_linear(base)*(vec3(.49,.53,.60)*top+vec3(.86,.57,.33)*side);
	}
    if(kind>=90.0&&kind<=95.0&&!precinct_enabled){
        // Broad street bounce is evaluated from world normals, never a
        // viewport tint. The wet road and glass have separate directional
        // reflected sky/urban light with a restrained Fresnel response.
        vec3 v=normalize(eye-wpos);
        float front=.28+.48*max(n.z,0.0)+.16*abs(n.x);
        float up=.20+.40*max(n.y,0.0);
        vec3 incoming=vec3(.27,.38,.56)*front+vec3(.39,.47,.58)*up;
        vec3 incident=field_photometric(field_irradiance(wpos,n,light_data(3,7).x));
        incoming+=incident*.30;
        radiance+=city_linear(base)*incoming*ao;
        vec3 reflection=reflect(-v,n);
        float rim=.055+.945*pow(1.0-clamp(dot(n,v),0.0,1.0),4.5);
        vec3 sky=mix(vec3(.028,.046,.077),vec3(.15,.23,.34),smoothstep(-.12,.85,reflection.y));
        vec3 bounced=field_photometric(field_irradiance(wpos,reflection,light_data(3,7).x));
        if(kind==92.0){
            radiance+=sky*(.15+rim*.85)+bounced*.12;
        }else if(kind==91.0||kind==94.0){
            vec3 f0=mix(vec3(.038),city_linear(base),metal);
            radiance+=(sky+bounced*.16)*f0*(.22+rim*2.0)*(1.0-rough*.65);
        }
    }
    if(precinct_train&&kind>=96.0&&kind<=101.0&&abs(local_pos.z)<1.19&&local_pos.y>.82&&local_pos.y<2.72){
        // True cabin wall, passengers and seats receive a dedicated soft
        // interior bounce from the emitting ceiling strip, not the roof.
        float inside=smoothstep(.79,1.05,local_pos.y)*(1.0-smoothstep(1.03,1.19,abs(local_pos.z)));
        radiance+=city_linear(base)*vec3(.24,.31,.41)*inside;
    }
    // Elevated ambient is already evaluated by city_surface_light.
    // Do not add a second direction-independent field to the same material.
#endif
#ifdef CITY_FACADE
	// The embedded LED wall's actual video determines the spill on its own
	// supports. No per-frame GPU readback; the same captured texture is sampled.
	if(news_facade){
		vec3 q=(local_pos-media_light_center)/max(media_light_extent,vec3(.1));
		float falloff=exp(-dot(q,q));
		if(falloff>0.004){
			vec3 c=vec3(0);
			for(int i=0;i<4;i++){
				vec2 uv=vec2(i%2==0?.25:.75,i<2?.25:.75);
				vec3 signal;
				if(commercial_mean_enabled&&!facade_live){
				    signal=commercial_mean;
				}else{
				    signal=mix(city_linear(texture(previous_news,uv).rgb),city_linear(texture(news_content,uv).rgb),news_blend);
				}
				c+=signal*.25;
			}
			c/=1.0+dot(c,vec3(.2126,.7152,.0722))*.65;
			radiance+=c*falloff*(0.045+0.22*max(n.z,0.0))*ao;
		}
	}
#endif
	// 收住对向平行桥的整片高光，远处车流和灯箱保留原来的层次。
#ifdef CITY_TRANSPORT
	if(transport_kind==2){
		float road_peak=max(radiance.x,max(radiance.y,radiance.z));
		radiance*=.73/(1.+road_peak*.86);
	}
#endif
	ALBEDO=city_encode(city_air(radiance,wpos,eye));
}
