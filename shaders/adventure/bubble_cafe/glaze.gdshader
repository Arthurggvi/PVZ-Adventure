// 咖啡厅切入的标题保留原笔画，按公共时间轴掠过一层茶金反光。
shader_type canvas_item;
render_mode unshaded;

// 本次切入自开幕起的实际秒数。
uniform float elapsed = 0.0;
// 进退场的透明度在镀色后统一应用。
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 image = texture(TEXTURE, UV); // 原始技能字图。
	// 宽幅技能字按原本明度重镀茶金，保留深色阴影以压住窗光。
	float value = dot(image.rgb, vec3(0.23,0.61,0.16)); // 原始刻字明暗。
	vec3 base = mix(vec3(0.08,0.025,0.02),vec3(0.38,0.16,0.065),smoothstep(0.04,0.39,value)); // 咖啡色字影。
	vec3 foil = mix(vec3(1.0,0.54,0.12),vec3(1.0,0.99,0.82),smoothstep(0.38,0.91,value)); // 金箔反射。
	float swipe = exp(-pow(abs(UV.x + UV.y*0.19 - elapsed*2.14 + 0.52)*8.0,2.0)); // 一次斜向扫光。
	image.rgb = mix(base,foil,smoothstep(0.27,0.49,value)) + vec3(1.0,0.92,0.70)*swipe*value*0.64;
	COLOR = image * tint;
}
