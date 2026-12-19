// 让三维格栅保持和角色相同的紫黑轮廓，内部仅在明暗交界处收细线。
shader_type canvas_item;
render_mode unshaded;

void fragment() {
	vec4 cell = texture(TEXTURE,UV); // 转动中的铬件与飘带。
	vec2 dx = vec2(TEXTURE_PIXEL_SIZE.x*1.42,0.0); // 横向锐边厚度。
	vec2 dy = vec2(0.0,TEXTURE_PIXEL_SIZE.y*1.42); // 纵向锐边厚度。
	vec4 a = texture(TEXTURE,UV+dx); // 右边缘。
	vec4 b = texture(TEXTURE,UV-dx); // 左边缘。
	vec4 c = texture(TEXTURE,UV+dy); // 下边缘。
	vec4 d = texture(TEXTURE,UV-dy); // 上边缘。
	float shell = max(max(a.a,b.a),max(c.a,d.a)); // 厚边延伸至主体之外。
	float edge = min(min(a.a,b.a),min(c.a,d.a)); // 抗锯齿交界。
	float darkest = min(min(a.g,b.g),min(c.g,d.g)); // 银片切到内衬的一线。
	float contrast = smoothstep(0.22,0.68,cell.g-darkest); // 顺着亮面留一道细边。
	vec3 ink = vec3(0.095,0.043,0.118); // 与人物同色的墨。
	vec3 color = mix(cell.rgb,ink,0.46*contrast); // 内线更轻。
	COLOR = vec4(mix(ink,color,cell.a*(0.79+0.21*edge)),max(cell.a,shell));
}
