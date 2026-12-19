// 折射只作用于水下的分件。沿用本关水色与实际树影，不会把潜水面罩上方的呼吸管染成透明。
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D creek : source_color, filter_linear, repeat_disable;
uniform float seconds; // 潜泳动作秒数。
uniform float beam; // 罐口逸出的点光对局部的照度。
varying vec2 pos;
varying vec4 tint;
void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, .0, 1.)).xy;
	tint = COLOR;
}
void fragment() {
	float crest = sin(pos.x*.152+pos.y*.35+seconds*3.67)+.65*sin(pos.y*.47-seconds*5.1); // 随水移动的微波。
	vec4 ink = texture(TEXTURE,UV+TEXTURE_PIXEL_SIZE*vec2(1.02*crest,.39*crest));
	vec3 surface = texture(creek,SCREEN_UV).rgb;
	vec3 absorbed = ink.rgb*vec3(.32,.54,.59)+surface*.19+vec3(.0,.053,.069);
	float caustic = smoothstep(.64,1.62,crest);
	absorbed += vec3(.04,.121,.119)*caustic;
	absorbed += beam*(.18+.81*ink.rgb)*vec3(.55,.72,.17);
	COLOR = vec4(absorbed,ink.a*(.97-.24*surface.g))*tint;
}
