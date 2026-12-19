// 毁灭菇配色以感知亮度为轴。给定亮度时仅增加色度，避免色阶在高光或阴影中被裁平。
const vec3 DOOM_LUMA = vec3(0.2126, 0.7152, 0.0722);

// value 为原图亮度，dye 提供色相，strength 控制在可用色域内的色度。
vec3 doom_dye_at_value(float value, vec3 dye, float strength) {
	float level = clamp(value, 0.0, 1.0); // 留出黑色描边和纯白高光。
	vec3 axis = dye - vec3(dot(dye, DOOM_LUMA)); // 沿亮度不变的方向上色。
	float rise = max(max(axis.r, axis.g), axis.b); // 最先到达白端的通道。
	float fall = -min(min(axis.r, axis.g), axis.b); // 最先到达黑端的通道。
	float room = min(level / max(fall, 0.0001), (1.0 - level) / max(rise, 0.0001)); // 高光与阴影限制的可用色度。
	return vec3(level) + axis * (strength * room);
}

// source 为非预乘颜色。冷烟压低色度，较亮的火舌保留染料，白色染料自然得到等亮度灰阶。
vec3 doom_blast_palette(vec3 source, vec3 dye) {
	float value = dot(source, DOOM_LUMA); // 爆心、明焰及余烟沿用各自原亮度。
	float heat = smoothstep(0.12, 0.49, value); // 由炭灰到热边平滑加深色度，保留烟褶。
	return doom_dye_at_value(value, dye, mix(0.35, 0.72, heat));
}
