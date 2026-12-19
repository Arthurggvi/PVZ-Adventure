shader_type canvas_item;
render_mode unshaded;

// 用源裁片明度区分烧焦暗部和淡紫热点，透明区域仍由原纹理裁切。
void fragment() {
	vec3 source = texture(TEXTURE, UV).rgb; // 不受原生受击闪白乘色影响的底图。
	float shade = dot(source, vec3(0.2126, 0.7152, 0.0722)); // 原画纹理明度。
	vec3 violet = mix(vec3(0.22, 0.025, 0.40), vec3(0.97, 0.54, 1.0), smoothstep(0.03, 0.86, shade)); // 从深紫边缘过渡到亮色灼光。
	COLOR = vec4(violet, COLOR.a); // 保留裁片与本次烧闪包络的合成透明度。
}
