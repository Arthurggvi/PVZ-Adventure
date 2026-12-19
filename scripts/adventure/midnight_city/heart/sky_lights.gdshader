// 由高架外沿向上打出的六组探空灯。每盏灯是一段独立的三维锥面，经过楼群深度测试，并由倒影机拍到。
shader_type spatial;
render_mode unshaded,cull_disabled,fog_disabled,blend_mix,depth_draw_never;
#include "res://shaders/adventure/midnight_city/world3d_cinematic_projection.gdshaderinc"
#include "res://shaders/adventure/midnight_city/world3d_radiance_encoding.gdshaderinc"
#include "rain_lens.gdshaderinc"
uniform vec4 press_current;
uniform vec4 press_city;
varying vec3 world_m;
varying float fade;
varying float id;

void vertex(){
	float turn=press_current.x;
	float strike=press_current.w;
	float fixture=VERTEX.x;
	float group=VERTEX.y;
	float rank=VERTEX.z;
	float lane=rank-1.;
	float route=press_city.w;
	// 远近灯台在公路坐标系中静止，连续通过摄影机后才在远端回绕。
	float period=450.;
	float offset=mod(fixture+route+period*.5,period)-period*.5;
	float depth=mix(98.,155.,group);
	float meters=UV.y*70.;
	float lift=mix(-7.8,-11.4,group);
	float yaw=sin(turn*.66+fixture)*.47;
	float splay=.29+.21*cos(turn*.79+fixture*.04)+strike*.24;
	float lean=yaw+lane*splay;
	float width=(.34+meters*.108)*(.90+.13*lane);
	world_m=vec3(offset+lane*3.3+meters*lean+width*UV.x,lift+meters,-depth-meters*.38);
	vec4 clip=cinematic_position(world_m,VIEW_MATRIX,PROJECTION_MATRIX,CAMERA_POSITION_WORLD);
	if(main_lens(CAMERA_POSITION_WORLD) || reflected_lens(CAMERA_POSITION_WORLD)){
		float remap=clip.w*.00438+.334;
		clip.z=-PROJECTION_MATRIX[2].z*clip.w+PROJECTION_MATRIX[3].z*remap;
	}
	POSITION=clip;
	fade=(1.-smoothstep(139.,213.,abs(offset)))*(.85+.15*group);
	id=rank+group*.23+fixture;
}

void fragment(){
	if(reflected_lens(CAMERA_POSITION_WORLD)&&world_m.y<.012) discard;
	float t=press_current.x;
	float alarm=press_current.y;
	float strength=press_current.z;
	float call=press_current.w;
	float across=abs(UV.x);
	float front=exp(-across*across*3.97)*(1.-smoothstep(.75,1.,across));
	float spine=exp(-across*28.)*.45;
	float cloud=billow(vec2((world_m.x-press_city.w)*.094-t*.71,world_m.y*.23+id));
	float swirl=billow(vec2(UV.x*3.4-t*.32,UV.y*15.+id*.36-t*.46));
	float smoke=.43+.72*cloud+.51*swirl;
	float gate=.38+.62*pow(.5+.5*sin(id*.7+t*.76),1.7);
	float intensity=fade*(.084+.14*strength+.18*call)*gate;
	float open=1.-smoothstep(.02,.95,UV.y);
	float coverage=(front+spine)*smoke*open*smoothstep(.0,.13,UV.y);
	float fire=mix(.24,.91,smoothstep(-.6,.6,sin(id+1.2)));
	vec3 ice=mix(vec3(.21,.48,.93),vec3(1.,.61,.23),fire);
	vec3 hue=mix(ice,press_city.rgb,.52*call);
	hue=mix(hue,mix(vec3(.22,.47,1.),vec3(1.44,.021,.043),smoothstep(.24,.44,fire)),alarm);
	ALBEDO=rad_encode(hue*(1.19+.92*strength));
	ALPHA=clamp(intensity*coverage,.0,.43);
}
