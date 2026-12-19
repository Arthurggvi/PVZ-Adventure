shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled, shadows_disabled, ambient_light_disabled;

// 颜色贴图用于头发和脸。颜色来源只由材质决定，角色外观可共用同一着色器。
uniform sampler2D paint_texture : source_color, hint_default_white, filter_linear_mipmap, repeat_disable;
uniform bool use_vertex_paint = false;
// 面部贴图从左到右排布。单张头发贴图仍使用完整 UV。
uniform int atlas_columns : hint_range(1, 8) = 1;
uniform int atlas_cell : hint_range(0, 7) = 0;
uniform bool blink_enabled = false;
uniform float blink_offset = 0.0;
// 线性光强倍率和明暗分界。脸部可使用更浅的暗部。
uniform vec3 shadow_band = vec3(0.74, 0.67, 0.70);
uniform float band_threshold : hint_range(-0.3, 0.8) = 0.25;
uniform float band_softness : hint_range(0.02, 0.35) = 0.14;

varying vec3 vertex_paint;

void vertex() {
	// glTF 的顶点色为线性 RGB，Compatibility 渲染器的着色器输出使用 sRGB。
	vertex_paint = COLOR.rgb;
	if (use_vertex_paint && OUTPUT_IS_SRGB) {
		vec3 linear_paint = max(vertex_paint, vec3(0.0));
		vertex_paint = mix(12.92 * linear_paint,
			1.055 * pow(linear_paint, vec3(1.0 / 2.4)) - 0.055,
			step(vec3(0.0031308), linear_paint));
	}
}

void fragment() {
	// 普通帧短暂切至闭眼帧，哭泣帧始终保留自己的眉眼与泪痕。
	int cell = atlas_cell;
	float blink_time = mod(TIME + blink_offset, 4.0);
	if (blink_enabled && cell == 0 && blink_time >= 2.24 && blink_time < 2.38) {
		cell = 1;
	}
	vec2 local_uv = clamp(UV, vec2(0.003), vec2(0.997));
	local_uv.x = (local_uv.x + float(cell)) / float(atlas_columns);
	ALBEDO = use_vertex_paint ? vertex_paint : texture(paint_texture, local_uv).rgb;
	// 自带偏暖的底色层，避免环境光把眉眼与泪痕冲成白块。
	EMISSION = ALBEDO * vec3(0.68, 0.68, 0.69);
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}

void light() {
	// 每盏灯只产生两档漫反射。窄过渡减少游戏镜头下的锯齿闪动。
	float face_light = dot(normalize(NORMAL), LIGHT);
	float band = smoothstep(band_threshold - band_softness, band_threshold + band_softness, face_light);
	DIFFUSE_LIGHT += mix(shadow_band, vec3(1.0), band) * ATTENUATION * LIGHT_COLOR * (0.29 / PI);
}
