// 直接从原房间画取样，固定 UI、货柜与正在加工的实体永远不会被卷积。
shader_type canvas_item;
#include "res://shaders/rift/rift_forge_room_light.gdshaderinc"
uniform float focus_amount : hint_range(0.0,1.0) = 0.0;
uniform bool forge_focus = false;
void fragment() {
	vec4 base = texture(TEXTURE, UV);
	vec3 picture = base.rgb;
	if (focus_amount > 0.001) {
		vec2 px = TEXTURE_PIXEL_SIZE * 2.6;
		vec3 cross_taps = texture(TEXTURE,UV+vec2(px.x,0.0)).rgb + texture(TEXTURE,UV-vec2(px.x,0.0)).rgb
			+ texture(TEXTURE,UV+vec2(0.0,px.y)).rgb + texture(TEXTURE,UV-vec2(0.0,px.y)).rgb;
		vec3 blurred = base.rgb * 0.52 + cross_taps * 0.12;
		if (!forge_focus) {
			blurred += (texture(TEXTURE,UV+px).rgb + texture(TEXTURE,UV-px).rgb
				+ texture(TEXTURE,UV+px*vec2(-1.0,1.0)).rgb + texture(TEXTURE,UV-px*vec2(-1.0,1.0)).rgb - 4.0 * base.rgb) * 0.08;
		}
		picture = mix(picture, blurred * 0.73 + vec3(0.019,0.014,0.011), focus_amount);
	}
	if (forge_focus) {
		picture = rift_forge_room_light(picture, UV);
	}
	COLOR = vec4(picture, base.a);
}
