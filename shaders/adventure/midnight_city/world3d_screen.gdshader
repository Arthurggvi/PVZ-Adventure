shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
#include "res://shaders/adventure/midnight_city/world3d_light.gdshaderinc"
#include "res://shaders/adventure/midnight_city/world3d_cinematic_projection.gdshaderinc"
#include "res://shaders/adventure/midnight_city/world3d_commercial_signal.gdshaderinc"
uniform int commercial_slot=-1;
uniform sampler2D screen_content : filter_linear, repeat_disable;
uniform sampler2D previous_news : filter_linear, repeat_disable;
uniform sampler2D news_banner : filter_linear, repeat_disable;
uniform float news_blend=1.0;
uniform bool live_feed=false;
uniform float panel_aspect=1.90;
uniform float panel_luminance=1.0;
varying vec3 wpos;
varying vec3 wnorm;
void vertex(){
	wpos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	wnorm=normalize(MODEL_NORMAL_MATRIX*NORMAL);

	POSITION=cinematic_position(wpos,VIEW_MATRIX,PROJECTION_MATRIX,CAMERA_POSITION_WORLD);
}
vec3 screen_signal(vec2 uv,float aspect){
	float source_aspect=float(textureSize(screen_content,0).x)/float(textureSize(screen_content,0).y);
	// Fit the actual signal to its physical display. Side strips remain a
	// branded section of the LED display, not a stretched image.
	float fit_x=min(1.0,source_aspect/aspect);
	float fit_y=min(1.0,aspect/source_aspect);
	vec2 pos=(uv-.5)/vec2(fit_x,fit_y)+.5;
	if(any(lessThan(pos,vec2(0)))||any(greaterThan(pos,vec2(1)))){
		float ribbon=smoothstep(.43,.47,abs(fract(uv.y*5.0)-.5));
		return vec3(.028,.036,.053)+vec3(.075,.045,.021)*ribbon;
	}
	return mix(city_linear(texture(previous_news,pos).rgb),city_linear(texture(screen_content,pos).rgb),news_blend);
}
void fragment(){
	vec3 eye=optical_eye(wpos,CAMERA_POSITION_WORLD);
	if(reflected_lens(CAMERA_POSITION_WORLD)&&wpos.y<.012){discard;}
	vec2 uv=UV;
	vec3 rgb;
	if(live_feed){
		if(uv.y>.83){
			rgb=city_linear(texture(news_banner,vec2(uv.x,(uv.y-.83)/.17)).rgb)*1.65;
		}else{
			rgb=screen_signal(vec2(uv.x,uv.y/.83),panel_aspect/.83)*1.56;
		}
	}else if(commercial_slot>=0){
		rgb=campaign_radiance(commercial_slot,uv,panel_aspect);
	}else{
		rgb=screen_signal(uv,panel_aspect)*3.85;
	}
    if(live_feed||commercial_slot<0){
        float scene_luma=dot(rgb,vec3(.2126,.7152,.0722));
        rgb*=panel_luminance/(1.0+scene_luma*(live_feed?.56:.20));
    }
	// The LED lattice is only resolved at sufficient sampling density.
	vec2 lattice=uv*vec2(460,240);
	float footprint=max(fwidth(lattice.x),fwidth(lattice.y));
	float pixel_mask=mix(.94+.06*smoothstep(.04,.16,min(fract(lattice.x),fract(lattice.y))),1.0,smoothstep(.25,.9,footprint));
	float view_angle=max(dot(normalize(wnorm),normalize(eye-wpos)),.05);
	rgb*=pixel_mask*mix(.61,1.0,pow(view_angle,.40));
	vec2 edge=min(uv,1.0-uv);
	rgb*=.91+.09*smoothstep(0.0,.008,min(edge.x,edge.y));
	ALBEDO=city_encode(city_air(rgb,wpos,eye));
}
