// 真实车顶吊臂和灯具。镀铬件在移动中依次反射窗灯、冷白追光和灯内的光。
shader_type spatial;
render_mode cull_disabled,unshaded,fog_disabled;
#include "res://shaders/adventure/midnight_city/world3d_radiance_encoding.gdshaderinc"
uniform vec4 lamp_color : source_color=vec4(1.);
uniform float lamp_power=0.;
uniform float road_time;
varying vec3 paint;
varying vec3 wpos;
varying float axial;

void vertex(){
	paint=COLOR.rgb;
	wpos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	axial=-VERTEX.z;
}

void fragment(){
	vec3 n=normalize(NORMAL);
	vec3 r=reflect(-VIEW,n);
	float glancing=pow(max(.0,1.-abs(dot(n,VIEW))),3.);
	float street=pow(max(.0,cos(wpos.x*1.37-road_time*7.6+r.x*9.)),9.);
	float lamps=pow(max(.0,cos(wpos.x*.61-road_time*4.23+r.x*14.+r.z*11.)),15.);
	vec3 fill=vec3(.26,.31,.46)*(.33+.64*abs(n.y));
	vec3 shine=vec3(.51,.77,1.)*(street*.39+glancing*.151)+vec3(1.,.52,.26)*lamps*.52;
	vec3 rgb=paint*paint*(fill+.37*shine)+shine*(.086+glancing*.34);
	if(paint.b>.88){
		rgb+=mix(lamp_color.rgb,vec3(1.),.39)*lamp_power*(2.53+2.95*abs(dot(n,VIEW)));
	}else if(paint.r>.71 && paint.b<.21){
		rgb+=vec3(.57,.023,.005);
	}else if(axial<1.){
		rgb+=lamp_color.rgb*lamp_power*smoothstep(.11,.4,axial)*(.21+.48*glancing);
	}
	ALBEDO=rad_encode(rgb);
}
