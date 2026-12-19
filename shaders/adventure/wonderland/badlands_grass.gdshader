shader_type canvas_item;
render_mode unshaded;
uniform float clock = 0.0;
uniform float strength = 0.15;
void vertex() {
	// UV.y represents height above fixed root; UV.x is per-blade phase.
	float h = UV.y;
	float sway = strength * 15.0 + sin(clock * 2.3 + UV.x * 6.283 + VERTEX.x * 0.015) * (2.0 + strength * 5.0);
	VERTEX.x += h * h * sway;
	VERTEX.y += h * h * strength * 3.0;
}
