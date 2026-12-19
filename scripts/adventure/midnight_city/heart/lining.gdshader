shader_type canvas_item;
render_mode unshaded;

// 沿腰线挂住原画，风压和重拍只带动布料下垂部分。
uniform float beat;
uniform float air;
uniform float timecode;

void vertex() {
	float t = UV.y;
	float wave = sin(timecode * 4.9 - 4.3 * t + UV.x * 1.1);
	float flutter = sin(timecode * 7.3 - 6.1 * t + UV.x * 3.);
	float fall = t * (266. - air * 40.);
	float drift = t * t * (air * 39. + 15. * wave + 6. * flutter);
	VERTEX = vec2((UV.x - .36) * 272. + 18. + drift, -34. + fall + t * t * 10. * flutter);
}

void fragment() {
	vec4 cloth = texture(TEXTURE, UV);
	float swing = sin(timecode * 4.9 - 4.3 * UV.y + UV.x * 2.);
	cloth.rgb *= .92 + .04 * beat + .07 * UV.y * swing;
	COLOR = cloth;
}
