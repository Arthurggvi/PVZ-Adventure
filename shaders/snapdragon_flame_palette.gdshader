shader_type canvas_item;

// 三段火焰调色保留原始纹理的轮廓、透明度与明暗变化。
uniform vec4 shadow_tone : source_color = vec4(0.08, 0.01, 0.16, 1.0);
uniform vec4 middle_tone : source_color = vec4(0.64, 0.08, 0.97, 1.0);
uniform vec4 core_tone : source_color = vec4(0.98, 0.83, 1.0, 1.0);

void fragment() {
	vec4 original = COLOR;
	float heat = clamp(original.b, 0.0, 1.0);
	vec3 tone = mix(shadow_tone.rgb, middle_tone.rgb, smoothstep(0.01, 0.42, heat));
	tone = mix(tone, core_tone.rgb, smoothstep(0.82, 0.995, heat));
	COLOR = vec4(tone, original.a);
}
