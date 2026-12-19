#ifdef HOME_CUTOUT
#include "res://shaders/home/cutaway_dither.gdshaderinc"
uniform float coverage : hint_range(0.0, 1.0) = 1.0;
#endif
#include "res://shaders/home/editor_covering_sample.gdshaderinc"
varying vec3 panel_point;
varying vec3 shading_tint;

void vertex() {
	panel_point = VERTEX;
	shading_tint = COLOR.rgb;
}

void fragment() {
#ifdef HOME_CUTOUT
	if (home_dither(FRAGCOORD.xy) >= coverage) {
		discard;
	}
#endif
	if (style_id == 0) {
		// 改变灰泥色相，独立保留卫生间墙脚的陶砖及接触暗部。
		vec3 original = texture(surface_atlas, UV).rgb;
		float plaster = 1.0 - smoothstep(0.48, 0.52, UV.x);
		ALBEDO = original * mix(vec3(1.0), style_tint.rgb, plaster) * shading_tint;
		ROUGHNESS = mix(0.76, 0.94, plaster);
	} else if (style_id == 1) {
		ALBEDO = home_finish_oak(panel_point.xz);
		ROUGHNESS = 0.72;
	} else {
		ALBEDO = home_finish_tile(panel_point.xz);
		ROUGHNESS = 0.80;
	}

}
