// 独立的玻璃器皿，只取本关已经完成的水面，不触发整屏回读。图鉴中保留瓶底的半透明青色。
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D creek : source_color, filter_linear, repeat_disable;
uniform vec4 crop;
uniform bool filled = false;
uniform float lamp = 0.0;
uniform float turn = 0.0;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 ink = texture(TEXTURE,UV);
	vec2 local = ((UV-crop.xy)/crop.zw-.5)*2.;
	float curved = mix(length(local*vec2(.8,1.)),length(local*vec2(1.,.83)),lamp);
	vec2 normal = normalize(local+vec2(.0001))*pow(min(curved,1.),1.7);
	float c = cos(turn);
	float s = sin(turn);
	vec2 wave = mat2(vec2(c,s),vec2(-s,c))*normal;
	vec3 glass = vec3(.45,.76,.66);
	if (filled) {
		glass = texture(creek,SCREEN_UV-wave*vec2(.014,.025)).rgb;
		glass = glass*vec3(.74,1.04,.95)+vec3(.05,.11,.08);
	}
	float interior = smoothstep(.05,.43,ink.a)*(1.-smoothstep(.68,.98,ink.a));
	float edge = pow(abs(normal.x),3.)*.56;
	float seam = smoothstep(.82,1.,cos(21.*local.x+wave.y*3.+turn*4.));
	vec3 light = vec3(.66,.86,.9)*(edge+seam*.23);
	vec3 color = mix(ink.rgb,glass+light+vec3(1.,.77,.12)*lamp*.75,interior*.84);
	COLOR = vec4(color,ink.a+interior*.28)*tint;
}
