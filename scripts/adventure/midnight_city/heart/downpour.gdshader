shader_type canvas_item;
render_mode unshaded;
#include "wet_skin.gdshaderinc"

uniform float seconds;
uniform vec4 head;
uniform vec4 appearance;
uniform vec4 spill : source_color = vec4(1.);
uniform bool reflection = false;
// 由场边转台照向演员。换行和摆动时只在朝向灯口的一侧勾亮轮廓。
uniform vec2 key_axis = vec2(0.,-1.);
varying vec4 tint;

void vertex(){
	tint=COLOR;
}

void fragment(){
	vec2 uv=UV;
	float deck=(788.-uv.y*896.)/355.;
	if(reflection){
		uv.x+=sin(uv.y*174.+seconds*7.)*.007*deck;
		uv.y+=sin(uv.y*416.-seconds*8.)*.009;
	}
	vec2 d=TEXTURE_PIXEL_SIZE*1.70;
	vec4 src=texture(TEXTURE,uv)*.43;
	vec4 side=texture(TEXTURE,uv+d*.79)+texture(TEXTURE,uv-d*.79)
		+texture(TEXTURE,uv+vec2(d.x,-d.y)*.79)+texture(TEXTURE,uv-vec2(d.x,-d.y)*.79);
	src+=side*.1425;
	vec3 rgb=src.rgb/max(.012,src.a);
	float opacity=src.a;
	vec2 p=uv/TEXTURE_PIXEL_SIZE;
	if(reflection){
		rgb*=vec3(.62,.73,.97);
		opacity*=.36*(1.-smoothstep(.0,.91,deck))*smoothstep(-.006,.014,deck);
	} else if(src.a>.015){
		vec2 local=mat2(vec2(cos(head.z),-sin(head.z)),vec2(sin(head.z),cos(head.z)))*(p-head.xy)/max(.01,head.w);
		float beat=appearance.w;
		rgb=duke_skin(rgb,local,seconds,appearance.x,1.,beat);
		vec2 step_px=d*2.14;
		float left=1.-texture(TEXTURE,uv-step_px).a;
		float right=1.-texture(TEXTURE,uv+vec2(step_px.x,-step_px.y*.54)).a;
		rgb*=mix(vec3(.96,1.,1.05),vec3(.82,.87,1.03),appearance.x);
		float top=1.-texture(TEXTURE,uv-vec2(0.,step_px.y*1.48)).a;
		float facing=clamp(dot(vec2(right-left,-top),key_axis),0.,1.);
		vec3 key=mix(spill.rgb,vec3(.97,1.,1.),.31);
		rgb+=key*facing*(.57+.27*beat);
		rgb+=vec3(.34,.73,.91)*left*.46;
		rgb+=mix(spill.rgb,vec3(1.,.07,.055),appearance.x*.77)*right*(.38+.17*beat);
		rgb+=spill.rgb*beat*.041;
		if(appearance.x>.5){
			vec2 iris = duke_eye_offset(local, duke_optics(true));
			float flash = length(iris / vec2(44., 23.));
			rgb+=vec3(.008,.17,.48)*exp(-flash*1.35);
		}
	}
	float mist=smoothstep(.02,.71,appearance.z);
	if(appearance.z>.0){
		rgb=mix(rgb,vec3(.77,.95,1.),mist);
		opacity*=1.-smoothstep(.13,.83,appearance.z);
	}
	COLOR=vec4(rgb,opacity*appearance.y)*tint;
}
