shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled, depth_draw_never;

uniform vec4 ink : source_color = vec4(0.38, 0.79, 0.64, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 1.0;
uniform bool footprint = true;
uniform bool confirmed = false;
uniform float travel : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	ALBEDO = ink.rgb;
	if (footprint) {
		vec2 edge = abs(UV - vec2(0.5)) * 2.0;
		float rim = max(edge.x, edge.y);
		float feather = max(fwidth(rim), 0.012);
		float border = smoothstep(0.86 - feather, 0.86 + feather, rim)
				* (1.0 - smoothstep(1.0 - feather, 1.0, rim));
		if (confirmed) {
			float front = mix(0.22, 1.04, travel);
			float wave = 1.0 - smoothstep(0.025, 0.12 + feather, abs(rim - front));
			ALPHA = (0.055 + border * 0.44 + wave * 0.28) * strength;
		} else {
			ALPHA = (0.14 + border * 0.66) * strength;
		}
	} else {
		float facing = abs(normalize(NORMAL).z);
		ALBEDO *= mix(0.70, 1.07, facing);
		ALPHA = mix(0.34, 0.56, facing) * strength;
	}
}
