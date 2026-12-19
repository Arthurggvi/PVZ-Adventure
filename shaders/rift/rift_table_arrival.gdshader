shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/rift/rift_forge_room_light.gdshaderinc"

// 两张底图的窗框和纹理一一对齐，只在转腕期间变换桌面和前景的光照。
uniform sampler2D before_light : source_color, filter_linear, repeat_disable;
uniform float light_travel = 0.0;
uniform vec2 light_direction = vec2(0.44, 0.56);
uniform float light_feather = 0.26;
uniform bool forge_light = false;

void fragment() {
	// 跟随窗光的斜边，从窗缘掠过木纹；头尾分别完整使用原来的两张桌面。
	float window_angle = dot(UV - vec2(0.5), light_direction) + 0.5;
	float overrun = max(0.30, light_feather + 0.025);
	float shade_edge = mix(-overrun, 1.0 + overrun, light_travel);
	float shade = smoothstep(window_angle - light_feather, window_angle + light_feather, shade_edge);
	// 过桌的最后一帧与实际房间使用同一光池，接手时边缘亮度不跳。
	vec3 destination = forge_light ? rift_forge_room_light(COLOR.rgb, UV) : COLOR.rgb;
	COLOR.rgb = mix(texture(before_light, UV).rgb, destination, shade);
}
