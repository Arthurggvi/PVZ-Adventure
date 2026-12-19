// 脱落物沿原生抛物线通过当前一行的水线。入水部分偏冷、折射和消光，保留角色本身的闪烁与透明度。
shader_type canvas_item;
render_mode unshaded;

uniform float line; // 泳姿阴影处的真实世界纵坐标，逻辑像素。
uniform float seconds; // 使用本关镜头时钟，暂停时水线一同冻结。
uniform float evening; // 从白天到暮色的散射色变化。
varying vec2 spot; // 画布变换前的位置，避免视口伸缩影响水位。
varying vec4 dye; // 保留调制和原生消散。

void vertex() {
	spot = (MODEL_MATRIX*vec4(VERTEX,.0,1.)).xy;
	dye = COLOR;
}

void fragment() {
	float crease = sin(spot.x*.399-seconds*9.3)+.773*sin(spot.x*.176+seconds*14.4); // 水唇的小波。
	float depth = spot.y-line-crease*1.16; // 入水深度。
	float water = smoothstep(-.36,1.12,depth); // 一像素湿边。
	vec2 bend = vec2(water*(1.16*crease+.049*depth),-water*min(3.,.17*depth)); // 入水截面略微折移。
	vec4 source = texture(TEXTURE,UV+bend*TEXTURE_PIXEL_SIZE)*dye; // 只取自身的纹理。
	vec3 veil = mix(vec3(.073,.44,.48),vec3(.061,.177,.389),evening); // 水下偏色。
	source.rgb = mix(source.rgb,source.rgb*vec3(.34,.581,.666)+veil*.46,water);
	source.rgb += (1.-smoothstep(.0,1.82,abs(depth)))*vec3(.43,.713,.833);
	source.a *= 1.-.397*water-.603*smoothstep(1.,18.,depth);
	COLOR = source;
}
