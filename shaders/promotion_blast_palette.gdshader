// 按同阶色表重映射爆炸的原有明暗，保留透明度、卷云纹理和火焰边缘。
shader_type canvas_item;

// 用同一阶配色的暗部、主体与高光还原原图中的温差。
uniform vec4 shade_tone : source_color;
uniform vec4 body_tone : source_color;
uniform vec4 light_tone : source_color;

void fragment() {
	// 输入包含贴图与动画染色。暖色源的红色通道容易饱和，蓝绿仍能分开橙焰和浅色火芯。
	vec4 source = COLOR;
	float heat = dot(source.rgb, vec3(0.18, 0.43, 0.39));
	vec3 shadow = mix(shade_tone.rgb * 0.20, shade_tone.rgb, smoothstep(0.0, 0.24, heat)); // 最深处保留描边。
	vec3 body = mix(shadow, body_tone.rgb, smoothstep(0.14, 0.73, heat)); // 暗烟和有色外焰保留足够明度区间。
	vec3 lit = mix(body, light_tone.rgb, smoothstep(0.69, 0.96, heat)); // 火芯与受光面在更高的区间过渡。
	vec3 peak = mix(light_tone.rgb, vec3(1.0), 0.52); // 最高光保留少量色相，四转仍是冷灰。
	vec3 rgb = mix(lit, peak, smoothstep(0.91, 1.0, heat)); // 只有原图最亮的部分进入短闪的高光。
	COLOR = vec4(rgb, source.a);
}
