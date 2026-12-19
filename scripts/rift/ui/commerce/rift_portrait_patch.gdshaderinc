// Shared local ink patch; the stock texture remains the original full-size paper.
uniform bool portrait_enabled = false;
uniform sampler2D portrait_patch : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 portrait_region = vec4(0.,0.,1.,1.);

vec3 rift_portrait_ink(vec3 paper, vec2 uv) {
	if (!portrait_enabled) { return paper; }
	vec2 local_uv = (uv - portrait_region.xy) / portrait_region.zw;
	// The patch includes original paper outside the art. Feather only this padding
	// so that different high mip levels cannot create a seam on the common stock.
	vec2 edge_px = min(local_uv, vec2(1.) - local_uv) * vec2(textureSize(portrait_patch,0));
	float coverage = smoothstep(0.,4.,min(edge_px.x,edge_px.y));
	return mix(paper,texture(portrait_patch,local_uv).rgb,coverage);
}
