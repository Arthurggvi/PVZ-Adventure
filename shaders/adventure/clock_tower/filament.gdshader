// 珐琅边两粒铆钉留下的瞬时轨迹。光迹受真实机芯遮挡，宽度向旧端收尖。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
void fragment() {
	float d = abs(UV.x);
	float life = clamp(UV.y,0.,1.);
	float haze = max(.0,1.-d*d);
	float thread = 1.-smoothstep(.043,.342,d);
	vec3 verdigris = vec3(.023,.87,.647);
	ALBEDO = mix(verdigris,vec3(.962,1.,.826),thread*life);
	ALPHA = life*(.382*haze*haze+.618*thread);
}
