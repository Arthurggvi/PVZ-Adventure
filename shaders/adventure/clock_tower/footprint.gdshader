// 只在连续的台面上接住八条脚从爪尖到膝部的投影。
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, depth_draw_never;
uniform vec2 origin;
uniform vec2 focus;
uniform vec3 lamp;
uniform float flux;
uniform vec4 legs[8];
uniform float strength = 1.;
varying vec2 floor_pos;
void vertex(){
	floor_pos = (MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}
void fragment(){
	vec2 q = floor_pos-origin;
	vec2 border = abs(floor_pos-vec2(-.62,2.88));
	float on_board = 1.-smoothstep(0.,.122,max(border.x-8.867,border.y-6.021));
	vec2 local = (q-focus)/vec2(4.74,3.87);
	float amount = .86*(1.-smoothstep(.112,1.,dot(local,local)));
	for(int i=0;i<8;i++){
		vec2 ab = legs[i].zw-legs[i].xy;
		vec2 ap = q-legs[i].xy;
		float t = clamp(dot(ab,ap)/max(.001,dot(ab,ab)),0.,1.);
		float d = length(ap-t*ab);
		float limb = (1.-smoothstep(.113,.39+.58*t,d))*(.97-.657*t);
		amount = max(amount,limb);
	}
	ALBEDO = vec3(.012,.006,.021)+lamp*.011;
	ALPHA = amount*min(.8,.447+flux*.241)*on_board*strength;
}
