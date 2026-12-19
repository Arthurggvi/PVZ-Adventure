// 高架桥外的真人比例全息广告改接原骨架。只有起灯区域在逆光幕上成像。
shader_type canvas_item;
render_mode unshaded,blend_disabled;
uniform sampler2D stage_feed : filter_linear, repeat_disable;
// 跟焦点、雨夜装束、影像电平
uniform vec4 anchor;
uniform vec4 meter;
uniform vec4 cue;
uniform float timecode;

void fragment(){
	vec2 pixel=anchor.xy+(UV-vec2(.495,.56))*vec2(341.,554.);
	vec2 st=pixel/vec2(960.,896.);
	float rain=anchor.z;
	float scan=sin(UV.y*1103.+timecode*1.8);
	float phasing=sin(UV.y*57.+.8*timecode);
	float band=exp(-abs(UV.y-fract(timecode*.19))/.023);
	st.x+=.0017*band*phasing;
	vec4 sample_a=texture(stage_feed,st);
	vec2 ex=vec2(.005,.003);
	float glow=clamp(texture(stage_feed,st+ex).a+texture(stage_feed,st-ex).a-2.*sample_a.a,0.,1.);
	vec3 base=sample_a.rgb/max(sample_a.a,.03);
	float hit=dot(base,vec3(.31,.56,.13));
	vec3 pale=vec3(.61,.88,1.);
	vec3 warm=mix(vec3(1.,.86,.59),vec3(1.,.17,.09),rain);
	float edge=smoothstep(.13,.85,UV.x);
	vec3 print=mix(base,vec3(hit)*mix(pale,warm,edge),.53);
	print+=mix(pale,warm,edge)*(.077+.57*glow+.09*meter.y);
	print+=mix(vec3(1.),cue.rgb,.67)*(.11+.21*cue.a)*band;
	print*=.868+.084*scan+.086*meter.x;
	vec2 eye=(UV-vec2(.5,.56))*vec2(.9,12.);
	print+=pale*rain*exp(-length(eye)*6.)*.89;
	float coverage=max(sample_a.a,glow*.43);
	coverage*=smoothstep(.076,.27,UV.y)*(1.-smoothstep(.83,1.,UV.y));
	COLOR=vec4(print,coverage*anchor.w);
}
