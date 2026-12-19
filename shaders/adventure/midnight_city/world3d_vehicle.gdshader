shader_type spatial;
render_mode unshaded, fog_disabled;
#include "res://shaders/adventure/midnight_city/world3d_light.gdshaderinc"
#include "res://shaders/adventure/midnight_city/world3d_cinematic_projection.gdshaderinc"
#include "res://shaders/adventure/midnight_city/world3d_industrial_surface.gdshaderinc"
#include "res://shaders/adventure/midnight_city/world3d_media_reflection.gdshaderinc"
uniform sampler2D loam : filter_linear_mipmap, repeat_enable;
#include "res://shaders/adventure/midnight_city/drift_convoy.gdshaderinc"
#include "res://scripts/adventure/midnight_city/heart/deck_practicals.gdshaderinc"
uniform bool player_truck = false;
// Crossing vehicle render halves share one pose; no origin-based mask swap.
uniform int crossing_half=0;
uniform float crossing_split_z=-80.0;
uniform vec2 grid_half=vec2(9.25,4.9);
// 仅玩家供电失效时降低灯具和工作照明，环境反射继续成立。
uniform vec2 soil_half=vec2(9.45,5.10);
uniform float power_supply=1.0;
uniform float emission_gain=1.0;
uniform vec2 grid_count=vec2(10.0,4.0);
uniform float wheel_travel = 0.0;
uniform float suspension_offset = 0.0;
uniform float rain_amount=0.0;
uniform float surface_wetness=.32;
uniform float weather_clock=0.0;
varying vec3 wpos;
varying vec3 wnormal;
varying vec3 local_pos;
varying vec4 base_color;
varying vec2 parameters;
varying vec2 special;
void vertex(){
	// The exporter encodes the actual axle center and tire radius. Each
	// wheel rotates about its own Z-axis; chassis and suspension stay fixed.
	if(UV.x < -900.0){
		vec2 center=vec2(UV.x+1000.0,UV.y);
		float a=mod(wheel_travel/max(COLOR.a,0.18),6.283185307);
		float c=cos(a),s=sin(a);
		mat2 r=mat2(vec2(c,s),vec2(-s,c));
		VERTEX.xy=center+r*(VERTEX.xy-center);
		NORMAL.xy=r*NORMAL.xy;
	}else if(player_truck&&VERTEX.x<-10.4&&VERTEX.y>1.75&&UV.y<0.5){
		// Driver cab suspension moves independently of the immutable board.
		VERTEX.y+=suspension_offset*smoothstep(1.75,2.20,VERTEX.y);
	}
	if(run_enabled){
		if(UV.y < -5.5){VERTEX.y+=tread_lift(VERTEX,-UV.y);}
		if(player_truck && VERTEX.x < -10.4 && VERTEX.y>1.76){
			float damper=expansion_joint(-12.4);
			VERTEX.y+=(damper*.061+run_alarm.w*VERTEX.z*.013)*smoothstep(1.76,2.25,VERTEX.y);
		}
	}
	wpos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	wnormal=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	local_pos=VERTEX;
	base_color=COLOR;
	parameters=UV2;
	special=UV;

	POSITION=cinematic_position(wpos,VIEW_MATRIX,PROJECTION_MATRIX,CAMERA_POSITION_WORLD);
}
// Actual surface contact: short asymmetric expanding rings, independent of vehicle travel.
float contact_rain(vec2 p){
	vec2 grid=p*2.5;
	vec2 id=floor(grid);
	float seed=city_hash(id);
	float age=fract(weather_clock*1.95+seed);
	vec2 center=vec2(city_hash(id+11.6),city_hash(id-27.3))*.64+.18;
	vec2 delta=(fract(grid)-center)/2.5;
	float radius=.015+.13*age;
	float aa=max(.008,fwidth(length(delta)));
	float ring=1.0-smoothstep(aa*.35,aa+.009,abs(length(delta)-radius));
	float core=exp(-dot(delta,delta)/(.00035+.0021*age));
	float life=smoothstep(0.0,.07,age)*(1.0-smoothstep(.27,.91,age));
	return (ring*.42+core*.56)*life*step(1.0-rain_amount,city_hash(id+43.2));
}
void fragment(){
    if(crossing_half==1&&wpos.z>=crossing_split_z){discard;}
    if(crossing_half==2&&wpos.z<crossing_split_z){discard;}
	vec3 eye=optical_eye(wpos,CAMERA_POSITION_WORLD);
	if(reflected_lens(CAMERA_POSITION_WORLD)&&wpos.y<0.008){discard;}
	vec3 n=normalize(wnormal);
	float rough=clamp(parameters.x,0.07,1.0);
	float metal=clamp(parameters.y,0.0,1.0);
	vec3 axis=abs(n);
	vec2 uv=local_pos.xz;
	if(axis.y<0.6){uv=axis.z>axis.x?local_pos.xy:local_pos.zy;}
	float is_glass=(1.0-smoothstep(.24,.36,rough))*(1.0-smoothstep(.25,.37,metal))*(1.0-smoothstep(.16,.26,max(base_color.r,max(base_color.g,base_color.b))));
	vec3 base;
	industrial_surface(uv,base_color.rgb,1.0,is_glass,n,rough,metal,base);
	float wheel=step(special.x,-900.0);
	bool is_soil=player_truck&&special.y>0.5&&wheel<0.5;
	vec3 em=city_linear(base_color.rgb)*max(0.0,special.x)*(1.0-wheel)*1.65*power_supply*emission_gain;
	if(is_soil&&run_enabled){
		// 深灰阳极铝舱芯。仍以原生四十格作为唯一承载面。
		base=vec3(.155,.213,.227);
		rough=.39;
		metal=.24;
		em=vec3(.0);
	}else if(is_soil){
		vec2 soil_uv=local_pos.xz*.24;
		vec3 soil=texture(loam,soil_uv).rgb;
		vec3 grains=texture(loam,local_pos.xz*1.65+vec2(.37,.12)).rgb;
		float moisture=clamp(smoothstep(.24,.78,soil.g)*.72+surface_wetness*.34,0.0,1.0);
		float clumps=smoothstep(.18,.83,soil.r);
		base=mix(vec3(.34,.263,.184),vec3(.242,.177,.117),moisture);
		base*=mix(.84,1.16,clumps)*mix(.87,1.13,grains.r);
		// Diffuse earth does not behave like the wet asphalt beside it.
		rough=mix(.99,.81,moisture);metal=0.0;em=vec3(0);is_glass=0.0;
		// Metres in the exported mesh, including the real reflected view.
		vec2 cell_size=2.0*grid_half/grid_count;
		vec2 grid=(local_pos.xz+grid_half)/cell_size;
		vec2 edge=min(fract(grid),1.0-fract(grid))*cell_size;
		float inside=step(abs(local_pos.x),grid_half.x)*step(abs(local_pos.z),grid_half.y);
		float distance=min(edge.x,edge.y);
		float aa=clamp(fwidth(distance),.002,.065);
		float seam=(1.0-smoothstep(.018,.041+aa,distance))*inside;
		float loose=mix(.72,1.0,grains.r);
		// Shallow compressed earth grooves, not bright tile bevels.
		base*=1.0-seam*.46*loose;
		vec2 texel=1.0/vec2(textureSize(loam,0));
		float dx=texture(loam,soil_uv+vec2(texel.x*2.0,0)).b-texture(loam,soil_uv-vec2(texel.x*2.0,0)).b;
		float dz=texture(loam,soil_uv+vec2(0,texel.y*2.0)).b-texture(loam,soil_uv-vec2(0,texel.y*2.0)).b;
		n=normalize(n+vec3(dx,0,dz)*.105+vec3(grains.b-.5,0,grains.r-.5)*.045);
	}
	// No plastic look: rough soil stays diffuse, rubber stays matte, painted steel develops a thin film.
	float film=surface_wetness*(1.0-wheel)*(.25+.75*max(n.y,0.0));
	if(!is_soil){base*=1.0-film*.085;rough=max(.12,rough*(1.0-film*.28));}
	float splash=0.0;
	if(rain_amount>.002&&n.y>.78&&wheel<.5){splash=contact_rain(local_pos.xz)*rain_amount;}
	vec3 radiance=city_surface_light(city_linear(base),n,wpos,eye,rough,metal,.94)+em;
	radiance+=splash*(is_soil?.035:.15)*(vec3(.17,.24,.32)+field_photometric(field_face(wpos,light_data(3,7).x,4)));
	vec3 V=normalize(eye-wpos);
	vec3 R=reflect(-V,n);
	float fresnel=pow(1.0-max(dot(V,n),0.0),4.0);
	// Rough directional environment probe: steel/glass pick up broad cool
	// sky and the warm strip of urban light, rubber remains comparatively matte.
	vec3 f=field_irradiance(wpos,R,light_data(3,7).x);
    vec3 env=vec3(.010,.018,.035)+field_photometric(f)*.35;
	// Reflect actual material F0 instead of painting light on the metal.
	vec3 material_f0=mix(vec3(.038),city_linear(base),metal);
	radiance+=env*material_f0*(1.0-rough*.85)*(.22+1.62*fresnel);
    if(media_reflection_enabled&&!is_soil){
        vec3 F=material_f0+(1.0-material_f0)*fresnel;
        radiance+=media_surface_reflection(wpos,R,rough)*F*(1.0-rough*.72)*.55;
    }
	float pane=pow(clamp(R.y*.5+.5,0.0,1.0),3.0);
	vec3 glass_reflect=mix(vec3(.013,.018,.026),vec3(.095,.13,.19),pane)+env*.17;
	radiance=mix(radiance,radiance*.48+glass_reflect*(.22+fresnel*.65),is_glass*.82);
	radiance+=city_linear(base)*vec3(.085,.105,.16)*(.30+.70*max(n.y,0.0));
	if(is_soil){
		// Low-energy deck work lights, always registered to the physical
		// inward-facing rim luminaires. No shadow-crushing screen lift.
		float near_edge=max(0.0,soil_half.y-abs(local_pos.z));
		float line_gap=abs(mod(local_pos.x+2.075,4.15)-2.075);
		float along=1.0-.23*smoothstep(1.45,2.05,line_gap);
		float bounced=.40+.23*exp(-near_edge*.52)*along;
		radiance+=city_linear(base)*vec3(1.0,.88,.69)*bounced*power_supply;
	}
	if(run_enabled){
		vec2 slot=(local_pos.xz+grid_half)*grid_count/(2.*grid_half); // 与棋盘共用的种植槽。
		radiance=run_material(local_pos,n,V,base,radiance,special,wheel,is_soil,slot,power_supply);
	}
	if(theatre_count>0){radiance+=press_irradiance(wpos,n,V,rough,film);}
	ALBEDO=city_encode(city_air(radiance,wpos,eye));
}
