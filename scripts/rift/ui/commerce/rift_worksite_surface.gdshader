// 固定台面的局部木纹、磨亮金属、纤维与磨损。过渡用有序覆盖，保留实体深度和投影。
shader_type spatial;
uniform sampler2D wood_print : source_color, repeat_disable, filter_linear_mipmap;
uniform vec4 dye : source_color = vec4(0.4,0.3,0.2,1.0);
uniform float grain = 0.0;
uniform float metal = 0.0;
uniform float finish = 0.72;
uniform float reveal : hint_range(0.0,1.0) = 0.0;
varying vec3 local_pos;
varying vec3 local_n;

void vertex() {
	local_pos = VERTEX;
	local_n = NORMAL;
}
void fragment() {
	float pattern = fract(dot(floor(FRAGCOORD.xy),vec2(0.754877666,0.56984029)));
	if (reveal <= pattern) { discard; }
	vec2 p = abs(local_n.y) > 0.6 ? local_pos.xz : local_pos.xy;
	vec2 uv = vec2(0.49,0.265) + vec2(0.44,0.195) * (0.5+0.49*sin(p*vec2(0.56,1.16)+vec2(0.9,0.13)));
	vec3 print_color = texture(wood_print, uv).rgb;
	float scratch = sin(p.y*112.0+sin(p.x*1.9)*0.8)*0.5+0.5;
	ALBEDO = dye.rgb * mix(vec3(0.93+scratch*0.07),vec3(0.53)+print_color*1.45,grain);
	METALLIC = metal;
	ROUGHNESS = clamp(finish + (scratch-0.5)*0.085,0.18,0.98);
}
