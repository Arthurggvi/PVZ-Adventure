// 从深度还原当前画面每一点，反投影到 1/96 秒以前。只在入场专用机位使用。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled;

#include "res://shaders/adventure/clock_tower/nimbus.gdshaderinc"
uniform sampler2D spindrift : repeat_disable, filter_linear;
uniform mat4 nave_from_eye;
uniform float hour;
uniform sampler2D negative : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depths : hint_depth_texture, repeat_disable, filter_nearest;
uniform mat4 previous;
uniform vec3 exposure; // 焦距所在平面的距离，前后视锥之比，贴近眼球的进度

void vertex(){
	POSITION=vec4(VERTEX.xy,1.,1.);
}

void fragment(){
	vec2 uv=SCREEN_UV;
	vec2 ndc=uv*2.-1.;
	float z=textureLod(depths,uv,.0).r;
	vec4 pt=INV_PROJECTION_MATRIX*vec4(ndc,mix(CLIP_SPACE_FAR,1.,z),1.);
	pt/=pt.w;
	vec4 past=PROJECTION_MATRIX*previous*pt;
	vec2 span=(past.xy/past.w*exposure.y-ndc)*.5*VIEWPORT_SIZE;
	span*=min(1.,27./max(.001,length(span)));
	float iris=mix(261.,25.,smoothstep(.0,1.,exposure.z));
	float coc=min(8.5,iris*abs(1./exposure.x+1./pt.z));
	vec4 sharp=textureLod(negative,uv,.0);
	bool surface=z>.0 && sharp.a>.004;
	vec4 curtain=vec4(.0);
	if(hour>.0){
		float height=surface?(nave_from_eye*pt).z:-9.;
		if(height<9.) curtain=vault_mist(texture(spindrift,uv),height,hour);
	}
	// 取样圆随像距改变。成像平面内的主眼维持清晰，身后的羽片渐次离焦。
	vec4 film=surface?sharp:vec4(.0);
	if(surface && max(length(span),coc)>.534){
		vec2 radius=vec2(.968399,.249405);
		for(int i=0;i<14;i++){
			float n=(float(i)+.5)/14.;
			vec2 bokeh=sqrt(fract((float(i)+.5)*.357142857))*radius*coc;
			vec2 shift=(bokeh+span*n)/VIEWPORT_SIZE;
			film+=textureLod(negative,uv+shift,.0);
			radius=mat2(vec2(-.737369,.67549),vec2(-.67549,-.737369))*radius;
		}
		film/=15.;
	}else if(curtain.a<.001){discard;}
	// 镂空处也由这次曝光合成。同一片云扫过齿缝时，只衰减穿过它的那束光。
	float alpha=mix(film.a,1.,curtain.a);
	ALBEDO=mix(film.rgb,curtain.rgb,curtain.a)/max(.001,alpha);
	ALPHA=alpha;
}
