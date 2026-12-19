// Three actual compositing depths; advected by the real camera travel AND an independent rain clock.
shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/adventure/midnight_city/world3d_road_field.gdshaderinc"
uniform sampler2D scene_light_data : filter_nearest, repeat_disable;
uniform int band=0;
uniform float rain_amount=0.0;
uniform float clock_seconds=0.0;
uniform float travel=0.0;
uniform float speed=420.0;
uniform vec2 rotor_foot=vec2(-3000.0);
uniform float rotor_strength=0.0;
uniform vec2 lamp_source=vec2(-3000.0);
uniform vec2 spot=vec2(-3000.0);
uniform float lamp_energy=0.0;
uniform vec4 board_edges;
uniform vec2 board_y;
uniform bool reduced_quality=false;
varying vec2 point;
void vertex(){point=(MODEL_MATRIX*vec4(VERTEX,0.0,1.0)).xy;}
float rain_hash(vec2 p){
	vec3 q=fract(p.xyx*vec3(.1031,.1030,.0973));
	q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);
}
float streaks(vec2 coord,vec2 cell_size,float density,float len,float width,float seed,vec2 angle){
	vec2 id=floor(coord/cell_size);
	vec2 cell=fract(coord/cell_size)*cell_size;
	float a=rain_hash(id+seed),b=rain_hash(id.yx+seed*2.3),c=rain_hash(id+vec2(17.4,seed));
	float mask=smoothstep(1.0-density-.055,1.0-density+.055,c);
	// Centres are kept inside their cell even at the longest streak.
	vec2 d=cell-vec2(mix(.12,.88,a)*cell_size.x,mix(.33,.67,b)*cell_size.y);
	d=vec2(d.x*angle.y-d.y*angle.x,d.x*angle.x+d.y*angle.y);
	float length_px=len*mix(.66,1.36,b);
	float across=1.0-smoothstep(width*.25,width+.55,abs(d.x));
	float along=(1.0-smoothstep(length_px*.18,length_px*.53,abs(d.y)));
	return across*along*mask*mix(.44,1.0,a);
}
vec3 light_at(vec3 p){
	float route=texelFetch(scene_light_data,ivec2(3,7),0).x;
	vec3 lit=field_face(p,route,3)*.62+field_face(p,route,4)*.38;
	if(band>0&&!reduced_quality){
		int count=int(texelFetch(scene_light_data,ivec2(0,7),0).x+.5);
		vec3 target=texelFetch(scene_light_data,ivec2(2,7),0).xyz;
		for(int j=0;j<10;j++){
			if(j>=count){break;}
			vec4 source=texelFetch(scene_light_data,ivec2(j,0),0);
			vec4 energy=texelFetch(scene_light_data,ivec2(j,1),0);
			float type=texelFetch(scene_light_data,ivec2(j,2),0).w;
			lit+=energy.rgb*energy.a*city_lamp_distribution(p,source,type,target)*.20;
		}
	}
	return lit/(1.0+max(lit.r,max(lit.g,lit.b))*.48);
}
void fragment(){
	// Close droplets move farther laterally than the distant city rain.
	float s=clamp(speed/420.0,0.0,1.5);
	float height=band==0?1.0:(band==1?3.5:7.0);
	float down=band==0?370.0:(band==1?610.0:980.0);
	float along=band==0?.23:(band==1?.80:1.42);
	float slant=(.14+s*420.0*along/down);
	vec2 d=point-rotor_foot;
	float wind_y=smoothstep(-360.0,12.0,d.y)*(1.0-smoothstep(10.0,145.0,d.y));
	float rotor=exp(-d.x*d.x/78000.0)*rotor_strength*wind_y;
	float turn=d.x/sqrt(d.x*d.x+1700.0)*rotor*105.0;
	// Integrated travel controls lateral advection. Rain keeps falling when the convoy stops.
	vec2 q=point-vec2(travel*along+turn,clock_seconds*down);
	float gust=.065*sin(clock_seconds*.82)+.034*sin(clock_seconds*2.1+point.y*.004);
	vec2 axis=normalize(vec2(slant+gust,1.0));
	vec2 basis=normalize(vec2(.14+420.0*along/down,1.0));
	vec2 cross_axis=vec2(basis.y,-basis.x);
	vec2 p=vec2(dot(q,cross_axis),dot(q,basis));
	vec2 rotation=vec2(dot(axis,cross_axis),dot(axis,basis));
	vec2 spacing=band==0?vec2(27,85):(band==1?vec2(36,116):vec2(76,185));
	float density=clamp(rain_amount*(band==0?1.22:(band==1?1.18:.80)),0.0,.98);
	float length_px=(band==0?23.0:(band==1?45.0:94.0))*mix(.82,1.2,s);
	float width=band==0?.66:(band==1?1.05:2.05);
	float mask=streaks(p,spacing,density,length_px,width,12.2+float(band)*23.7,rotation);
	float eye=exp(-d.x*d.x/16000.0)*smoothstep(-265.0,-30.0,d.y)*(1.0-smoothstep(24.0,130.0,d.y));
	mask*=1.0-.82*rotor_strength*eye;
	float board_t=clamp((point.y-board_y.x)/max(board_y.y-board_y.x,.01),0.0,1.0);
	vec2 span=mix(board_edges.xy,board_edges.zw,board_t);
	float outside=smoothstep(-18.0,42.0,max(max(span.x-point.x,point.x-span.y),max(board_y.x-point.y,point.y-board_y.y)));
	// Avoid washing out planting targets, but retain unmistakable rain over the deck.
	float read=mix(band==2?.58:.76,1.0,outside);
	vec3 wp=field_on_deck(point,height);
	vec4 overpass=texelFetch(scene_light_data,ivec2(4,7),0);
	float shelter=1.0-.75*(1.0-smoothstep(overpass.y-.5,overpass.y+1.0,abs(wp.x-overpass.x)))*smoothstep(0.0,1.0,7.6-height);
	mask*=shelter;
	float opacity=(band==0?.27:(band==1?.47:.49))*pow(rain_amount,.48)*read;
	float a=mask*opacity;
	// Distant light scatter is thin, hue-preserving, and preferentially present above the deck.
	float veil=band==0?rain_amount*.035*(1.0-smoothstep(240.0,665.0,point.y)):0.0;
	vec3 color=vec3(.51,.62,.73);
	if(a>.004||veil>.003){
		vec3 lit=light_at(wp);
		vec2 beam=spot-lamp_source;
		float along_beam=clamp(dot(point-lamp_source,beam)/max(dot(beam,beam),1.0),0.0,1.0);
		vec2 b=point-(lamp_source+beam*along_beam);
		float beam_width=26.0+along_beam*73.0;
		float glint=exp(-dot(b,b)/(beam_width*beam_width))*lamp_energy;
		float luma=dot(lit,vec3(.2126,.7152,.0722));
		color=clamp(vec3(.43,.53,.65)+sqrt(max(lit,vec3(0)))*.43,0.0,1.0);
		color=mix(color,vec3(.83,.93,1.0),clamp(glint*.72,0.0,.82));
		a*=.85+clamp(luma*.7+glint*.66,0.0,.82);
	}
	COLOR=vec4(color,clamp(a+veil,0.0,.66));
}
