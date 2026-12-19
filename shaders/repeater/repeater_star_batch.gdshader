// 原生星弹的明度映射与独立闪烁相位；年龄来自实际飞行快照。
shader_type canvas_item;
render_mode unshaded;
uniform vec4 shadow_color : source_color = vec4(0.04,0.04,0.08,1.0);
uniform vec4 body_color : source_color = vec4(0.25,0.32,0.65,1.0);
uniform vec4 light_color : source_color = vec4(0.8,0.9,1.0,1.0);
varying vec4 tint;
varying vec2 shot_clock;
void vertex(){
	tint=COLOR;
	shot_clock=INSTANCE_CUSTOM.xy;
}
float hash_cell(vec2 p){
	return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);
}
void fragment(){
	vec4 source=texture(TEXTURE,UV);
	float luminance=dot(source.rgb,vec3(0.2126,0.7152,0.0722));
	vec3 mapped=mix(shadow_color.rgb,body_color.rgb,smoothstep(0.06,0.72,luminance));
	mapped=mix(mapped,light_color.rgb,pow(smoothstep(0.42,1.0,luminance),3.0)*0.82);
	vec2 cells=floor(UV*9.0);
	vec2 local=fract(UV*9.0)-vec2(0.5);
	float seed=hash_cell(cells);
	float pin=exp(-dot(local,local)*95.0)*step(0.73,seed);
	float twinkle=pow(0.5+0.5*sin(shot_clock.x*(3.0+seed*4.0)+seed*40.0+shot_clock.y),4.0);
	mapped+=light_color.rgb*pin*(0.2+twinkle*1.5);
	COLOR=vec4(mapped,source.a)*tint;
}
