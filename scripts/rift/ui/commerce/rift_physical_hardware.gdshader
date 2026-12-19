shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// 框材、釉面、卡芯和书封按各自截面受光。磨痕始终固定在实物上。
uniform vec4 tint : source_color = vec4(1.);
uniform vec4 core : source_color = vec4(1.);
uniform vec4 liner : source_color = vec4(1.);
uniform float metalness = .0;
uniform float roughness = .5;
uniform int surface_kind = 0;
uniform int edition = 0;
uniform float caliper = .1;
varying vec3 local_point;

void vertex() {
	local_point = VERTEX;
}

float grain(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float seam(float p, float at, float width, float aa) {
	return 1. - smoothstep(width, width + aa, abs(p - at));
}

void fragment() {
	vec3 base = tint.rgb;
	float polish = metalness;
	float tooth = roughness;
	float reflectance = .38;
	vec2 p = local_point.xy + vec2(.33, .19) * local_point.z;
	if (surface_kind == 0) {
		// 拉丝有方向，细纹在远处渐退。零星高点磨亮，深处保留氧化色。
		float width = fwidth(p.y);
		float grain_visibility = 1. - smoothstep(.002, .014, width);
		float brush = grain(floor(p * vec2(11., 800.))) * grain_visibility;
		vec2 cell = floor(p * vec2(26., 23.));
		float chip = step(.87, grain(cell));
		chip *= 1. - smoothstep(.015, .17, abs(fract(p.y * 23.) - .46));
		chip *= smoothstep(.09, .27, fract(p.x * 26.)) * (1. - smoothstep(.53, .89, fract(p.x * 26.)));
		base = base * (.88 + brush * .16) + base * chip * grain_visibility * .37;
		tooth = clamp(roughness + (.5 - brush) * .10 - chip * grain_visibility * .13, .22, .91);
	} else if (surface_kind == 1) {
		// 珐琅在浅盘里成釉，局部暗部仍可辨金属肩。
		float pool = .91 + .09 * sin(5.7 * p.x + 2.3 * p.y);
		base *= pool;
		reflectance = .51;
	} else if (surface_kind == 2) {
		// 同一实心倒角网格上的层压横截面，边线不会和主体网格抢深度。
		float z = clamp(.5 + local_point.z / caliper, 0., 1.);
		float aa = clamp(fwidth(z), .012, .12);
		float skin = smoothstep(.27 - aa, .39 + aa, abs(z - .5));
		float fillet = smoothstep(.39 - aa, .46 + aa, abs(z - .5));
		float fiber = grain(floor(vec2(UV.x * 355., z * 133.)));
		float joint = max(seam(z, .36, .014, aa), seam(z, .64, .014, aa));
		base = mix(core.rgb * (.83 + .16 * fiber), tint.rgb, skin);
		tooth = mix(.87, roughness, skin);
		polish *= skin;
		if (edition > 0) {
			float foil = max(seam(z, .23, .022, aa), seam(z, .77, .022, aa));
			base = mix(base, liner.rgb, max(foil, fillet * .79));
			tooth = mix(tooth, .34, max(foil, fillet));
			polish = max(polish, max(foil, fillet * .68) * .79);
		}
		if (edition > 1) {
			float channel = 1. - smoothstep(.100, .136 + aa, abs(z - .5));
			base = mix(base, core.rgb * 1.18, channel);
			tooth = mix(tooth, .34, channel);
		}
		base *= 1. - joint * .29;
	} else if (surface_kind == 4) {
		// 晶体的染色层固定在托内，掠角高光来自棱面法线。
		float inclusion = .55 + .45 * cos(p.x * 52. - p.y * 15.);
		base *= .74 + .32 * inclusion;
		reflectance = .63;
	} else if (surface_kind == 5) {
		// 玫瑰切面各自使用真实法线；内部细薄的乳白绵层沿石体固定。
		float veil = smoothstep(.19, .86, .5 + .5 * sin(p.x * 20. + p.y * 9. + sin(p.y * 14.)));
		base = mix(base, vec3(.86, .90, .93), veil * .115);
		reflectance = .67;
		tooth = roughness + veil * .045;
	} else if (surface_kind == 6) {
		// 滚光后的斜肩露出香槟金，侧面中段仍看得见深蓝漆芯。
		float z = clamp(.5 + local_point.z / caliper, 0., 1.);
		float aa = clamp(fwidth(z), .008, .10);
		float shoulder = smoothstep(.315 - aa, .399 + aa, abs(z - .5));
		float line = max(seam(z, .315, .015, aa), seam(z, .685, .015, aa));
		float metal_band = max(shoulder, line * .83);
		base = mix(mix(core.rgb, tint.rgb, .63), liner.rgb, metal_band);
		polish = mix(.27, .82, metal_band);
		tooth = mix(.34, .24, metal_band);
		reflectance = .54;
	} else {
		// 布皮纤维随板和脊转动；颜色微差比反光更重要。
		vec2 fabric = local_point.xy + vec2(.72, .17) * local_point.z;
		float weave = sin(fabric.x * 435.) * sin(fabric.y * 386.);
		float attenuation = 1. - smoothstep(.003, .015, max(fwidth(fabric.x), fwidth(fabric.y)));
		float speckle = grain(floor(fabric * 105.));
		base *= .91 + .14 * speckle + .10 * weave * attenuation;
	}
	ALBEDO = base;
	METALLIC = polish;
	// 磨砂金属在阴影保留微弱的漫色反射，避免窄星尖和铆钉掉成纯黑。
	EMISSION = surface_kind == 0 ? tint.rgb * metalness * .078 : vec3(0.);
	ROUGHNESS = tooth;
	SPECULAR = reflectance;
}
