shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/character/john/body_lighting.gdshaderinc"
uniform vec2 eye_uv=vec2(.39,.26);
uniform vec2 face_uv=vec2(.39,.26);
uniform vec2 core_uv=vec2(.44,.45);
uniform float overload=0.0;
uniform float overload_clock=-1.0;
uniform sampler2D stand_mask : filter_linear,repeat_disable;
uniform float cut_arm=0.;
uniform bool arm_only=false;
varying vec2 local_pos;
varying vec2 world_pos;
varying vec4 tint;
void vertex(){
 local_pos=VERTEX;world_pos=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;tint=COLOR;
}
void fragment(){
 float phase_time=overload_clock>=0.?overload_clock:clock;
 vec2 q=UV-face_uv;
 float face=exp(-dot(q*vec2(7.5,8.0),q*vec2(7.5,8.0)));
 float strain=overload*(.5+.5*sin(phase_time*27.+sin(UV.y*61.)*2.));
 vec2 d=vec2(sin(UV.y*118.+phase_time*31.)*.019,sin(UV.x*91.-phase_time*23.)*.008)*face*strain;
 vec4 src=texture(TEXTURE,clamp(UV+d,0.,1.));
 vec2 pixel=TEXTURE_PIXEL_SIZE*8.;
 float below=texture(TEXTURE,clamp(UV+d+vec2(0.,pixel.y),0.,1.)).a;
 float rim=smoothstep(.23,.8,src.a)*(1.-smoothstep(.13,.88,below));
 float edge=src.a*(1.-min(min(texture(TEXTURE,UV+vec2(pixel.x,0.)).a,texture(TEXTURE,UV-vec2(pixel.x,0.)).a),min(texture(TEXTURE,UV+vec2(0.,pixel.y)).a,texture(TEXTURE,UV-vec2(0.,pixel.y)).a)));
 vec3 rgb=john_shade(src.rgb,UV,local_pos,world_pos,rim,eye_uv);
 float core=exp(-dot((UV-core_uv)*vec2(9.,12.),(UV-core_uv)*vec2(9.,12.)));
 float hot=pow(.5+.5*sin(phase_time*17.+UV.y*33.+sin(UV.x*22.)),3.);
 float slash=exp(-pow(sin(UV.y*82.+UV.x*21.-phase_time*26.)*6.,2.))*face;
 float violet=clamp((src.b-src.g)*4.0,0.,1.);
 rgb+=overload*(violet*vec3(.31,.045,.65)+core*hot*vec3(.8,.27,1.4)+edge*vec3(1.25,.50,1.6)+face*slash*vec3(1.6,.65,2.2));
 rgb=mix(rgb,vec3(1.,.93,1.),clamp(overload*face*strain*.85,0.,.83));
 float near_part=texture(stand_mask,UV).g;
 // Original rig masking; preserve the central torso backing behind the lifted forearm.
 vec2 central=(UV-vec2(.495,.465))/vec2(.23,.255);
 float backing=1.-smoothstep(.72,1.,dot(central,central));
 float alpha=arm_only?src.a*near_part*cut_arm:src.a*(1.-near_part*cut_arm*(1.-backing));
 COLOR=vec4(rgb,alpha)*tint;
}

