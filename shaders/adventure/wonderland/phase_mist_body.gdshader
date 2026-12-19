shader_type canvas_item;
#include "res://shaders/adventure/wonderland/phase_mist.gdshaderinc"
void vertex() {
	phase_world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}
void fragment() {
	COLOR = phase_surface(COLOR, UV);
}
