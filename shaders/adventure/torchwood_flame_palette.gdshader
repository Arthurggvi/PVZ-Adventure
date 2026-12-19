shader_type canvas_item;
#include "res://shaders/adventure/torchwood_heat.gdshaderinc"
#include "res://shaders/adventure/torchwood_flame_color.gdshaderinc"
#include "res://shaders/adventure/wonderland/phase_mist.gdshaderinc"

// 原生火焰明暗转为分支色阶，保留贴图透明边缘与白热亮部。
uniform vec4 flame_tint : source_color = vec4(1.0, 0.5, 0.18, 1.0);
void vertex() {
	phase_world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 src = COLOR;
	COLOR = torchwood_flame_color(src, flame_tint.rgb);
	COLOR = phase_surface(torchwood_surface_heat(COLOR, FRAGCOORD.xy, TIME), UV);
}
