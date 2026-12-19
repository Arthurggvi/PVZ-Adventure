uniform sampler2D surface_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D oak_pattern : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 style_tint : source_color = vec4(1.0);
uniform int style_id = 0;

// 房间和百货样板沿用同一尺度的橡木和瓷砖。
vec3 home_finish_oak(vec2 point_m) {
	return texture(oak_pattern, point_m / 6.0 + vec2(0.5)).rgb * style_tint.rgb;
}

vec3 home_finish_tile(vec2 point_m) {
	vec2 tile_point = point_m / 0.46;
	vec2 tile_scale = vec2(463.0 / 2048.0);
	vec2 tile_uv = vec2(1048.5, 24.5) / 2048.0 + fract(tile_point) * tile_scale;
	// 连续米制导数避免跨砖边时错误选取 mip 级别。
	return textureGrad(surface_atlas, tile_uv, dFdx(tile_point) * tile_scale,
			dFdy(tile_point) * tile_scale).rgb * style_tint.rgb;
}
