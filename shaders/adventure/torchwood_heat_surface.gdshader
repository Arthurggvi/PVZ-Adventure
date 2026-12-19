shader_type canvas_item;
#define TORCHWOOD_ALWAYS_HEATED
#include "res://shaders/adventure/torchwood_heat.gdshaderinc"

void fragment() {
	COLOR = torchwood_surface_heat(COLOR, FRAGCOORD.xy, TIME);
}
