shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

// 每个局部四边形或刀尾三角带只采样一张图集。
varying vec4 ink;

void vertex() {
	ink = COLOR;
}

void fragment() {
	vec4 stamp = texture(TEXTURE, UV); // 纹理包含真实钢色、边缘羽化和岩石暗部。
	float alpha = stamp.a * ink.a; // 时间包络来自可调整的顶点透明度。
	float top = 1.0 - step(0.50, UV.y); // 上排的前三格为实体，右侧是流迹。
	float metal = (1.0 - step(0.75, UV.x)) * top;
	float stone_and_dust = step(0.25, UV.x) * (1.0 - step(0.75, UV.x)) * (1.0 - top); // 灰尘在草面保留暗体。
	float matte = max(metal, stone_and_dust); // 实体普通混合，其他印记作为散光。
	float ribbon = step(0.75, UV.x) * top; // 贴刀尾的丝绸从横图块映射上真实弧线。
	vec3 painted = stamp.rgb * ink.rgb; // 基色保留黑钢与薄霜的关系。
	if (ribbon > 0.5) {
		vec2 local = vec2((UV.x - 0.75) * 4.0, UV.y * 2.0); // 流迹图块自身的纵横比例。
		float passed = smoothstep(0.04, 0.38, local.x) * (1.0 - smoothstep(0.91, 0.96, local.x)); // 沿每条实际短弧自然隐去首尾。
		float lip = abs(local.y - 0.454 - 0.063 * sin(local.x * 5.57)); // 冷银内边随纹片弯折。
		float halo = (1.0 - smoothstep(0.024, 0.225, lip)) * passed; // 光层比金属亮线宽且透明。
		float face = (1.0 - smoothstep(0.012, 0.063, lip)) * passed; // 较亮的薄刃，在明亮草地也读得见。
		float thread = (1.0 - smoothstep(0.003, 0.019, lip)) * passed; // 极窄亮芯。
		vec3 ice = mix(ink.rgb, vec3(0.88, 0.94, 1.0), 0.56);
		vec3 glow = ink.rgb * (0.36 * halo + 0.42 * face) + ice * thread * 0.62;
		COLOR = vec4(painted * alpha + glow * ink.a, alpha * 0.29 + halo * ink.a * 0.20);
	} else {
		float scythe = step(0.50, UV.x) * (1.0 - step(0.75, UV.x)) * top; // 排除裂地的石缝和前锋的暗翼。
		float steel_peak = max(stamp.r, max(stamp.g, stamp.b)); // 只有原材质较亮的锋口偏冷。
		vec3 steel = mix(painted, mix(vec3(0.91, 0.98, 1.0), ink.rgb, 0.28),
			scythe * smoothstep(0.18, 0.74, steel_peak) * 0.78);
		COLOR = vec4(steel * alpha, alpha * mix(0.30, 1.0, matte));
	}
}
