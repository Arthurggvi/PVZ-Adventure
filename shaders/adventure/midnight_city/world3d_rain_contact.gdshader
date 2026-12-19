// Sparse true 3D splash crowns. The authored surface remains the collision/occlusion authority.
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;
#include "res://shaders/adventure/midnight_city/world3d_light.gdshaderinc"
uniform float rain_amount=0.0;
uniform float weather_clock=0.0;
varying vec3 wpos;
varying vec4 drop_info;
void vertex(){
	wpos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	drop_info=INSTANCE_CUSTOM;
}
float seg_dist(vec2 p,vec2 a,vec2 b){
	vec2 v=b-a;
	return length(p-a-v*clamp(dot(p-a,v)/max(dot(v,v),.0001),0.0,1.0));
}
void fragment(){
	float seed=drop_info.x;
	float t=weather_clock*(.78+.42*drop_info.y)+seed;
	float age=fract(t);
	float gate=city_hash(vec2(seed*109.0,floor(t)));
	float life=age/.23;
	if(life>=1.0||gate>rain_amount){discard;}
	vec2 p=vec2(UV.x-.5,1.0-UV.y);
	float spread=.07+.26*life;
	float height=(.28+.38*drop_info.y)*4.0*life*(1.0-life);
	float fan=1.0-smoothstep(.013,.040,seg_dist(p,vec2(-.035,.035),vec2(-spread,height)));
	fan=max(fan,1.0-smoothstep(.013,.036,seg_dist(p,vec2(.035,.035),vec2(spread*.84,height*.70))));
	vec2 droplet=vec2(spread*.58,height*.91+.08);
	float bead=1.0-smoothstep(.021,.055,length(p-droplet));
	float fade=smoothstep(0.0,.14,life)*(1.0-smoothstep(.55,1.0,life));
	float metal=drop_info.z;
	float a=(fan*.72+bead*.6)*fade*mix(.52,.88,metal);
	vec3 light=field_photometric(field_face(wpos,light_data(3,7).x,4));
	ALBEDO=city_encode(vec3(.23,.28,.35)+sqrt(max(light,vec3(0)))*.54);
	ALPHA=clamp(a,0.0,.75);
}
