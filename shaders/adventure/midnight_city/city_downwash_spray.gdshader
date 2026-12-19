// 近地外流的碎水雾：落风中心留出湿路，水汽沿两个错时扩散的低矮前锋向两侧卷起。
shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/adventure/midnight_city/world3d_road_field.gdshaderinc"
uniform sampler2D scene_light_data : filter_nearest, repeat_disable;
// 真实种植面的远左、远右、近左、近右边界，以及对应的屏幕纵坐标。
uniform vec4 board_edges;
uniform vec2 board_y;

uniform float travel = 0.0;
uniform vec2 footprint = vec2(700.0, 510.0);
uniform vec2 spot = vec2(-2500.0);
uniform float lamp_energy = 0.0;
uniform float strength = 0.0;
uniform float water_available=.32;
varying vec2 local_ground;
varying vec2 world;

void vertex() {
	local_ground = VERTEX;
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

float hash21(vec2 p) {
	vec3 h = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x),
		mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1)), f.x), f.y);
}

// 某一股外流在近地椭圆上的局部翻卷。风向、开口和宽度随这一次脉冲而定。
float front(vec2 p, float clock, float seed, float ragged, float vapor) {
	float age = fract(clock);
	float event = floor(clock);
	float direction = hash21(vec2(seed, event));
	float reach = mix(212.0, 342.0, hash21(vec2(event + 2.7, seed)));
	float advance = age * (1.72 - 0.72 * age);
	float start = mix(29.0, 49.0, direction);
	float radius = start + reach * advance;
	// 风贴地展开，前向地面透视缩短；横向半径随局部涡带扰动。
	vec2 pole = p - vec2((direction - 0.39) * age * 73.0, age * 11.0 - 5.0);
	vec2 planar = vec2(pole.x * (0.95 + direction * 0.12), pole.y * (2.85 + direction * 1.1));
	float radius_here = length(planar);
	vec2 radial = planar / max(radius_here, 1.0);
	float angle = 6.28318 * direction;
	vec2 lobe = vec2(cos(angle), sin(angle) * 0.74);
	float patch = smoothstep(-0.26, 0.81, dot(radial, lobe) + ragged * 0.87);
	float width = 11.0 + 25.0 * age;
	float band = (radius_here - radius - ragged * (21.0 + age * 29.0)) / width;
	float crest = exp(-band * band) * patch;
	float life = smoothstep(0.015, 0.16, age) * (1.0 - smoothstep(0.55, 0.99, age));
	return crest * life * (0.17 + 0.83 * vapor);
}

void fragment() {
	vec2 p = local_ground;
	float t = travel / 420.0;
	// 两侧雾向相反方向迁移，路面细纹在水粒下面横向擦过。
	float side = p.x / sqrt(p.x * p.x + 2200.0);
	vec2 moving = vec2(p.x * 0.014 - side * t * 1.20, p.y * 0.037 + t * 0.26);
	float coarse = noise2(moving);
	float curled = noise2(moving * vec2(2.35, 1.83) + vec2(coarse * 2.8, t * -0.54));
	float fine = noise2(vec2(p.x * 0.087 - side * t * 4.7, p.y * 0.13 + 2.5 * curled));
	float ragged = (coarse - 0.5) * 0.92 + (curled - 0.5) * 0.59;
	float vapor = smoothstep(0.28, 0.76, coarse * 0.32 + curled * 0.43 + fine * 0.25);
	float pulse = front(p, t * 0.76, 2.3, ragged, vapor)
		+ front(p + vec2(-13.0, 3.0), t * 0.70 + 0.49, 6.6, -ragged, vapor);
	// 路面有两条宽而破碎的低位拖雾；中间空腔和雨幕中的局部清场一致。
	float lobe_x = (abs(p.x) - 136.0 - ragged * 88.0) / 137.0;
	float lobe_y = (p.y + 12.0 + 12.0 * sin(p.x * 0.012) + 19.0 * ragged) / 29.0;
	float low = exp(-lobe_x * lobe_x - lobe_y * lobe_y) * vapor * smoothstep(23.0, 97.0, abs(p.x));
	vec2 light_offset = (world - spot) / vec2(158.0, 94.0);
	float illuminated = exp(-dot(light_offset, light_offset)) * lamp_energy;
	// 透视梯形替代旧固定矩形，原有 13×24 像素内缩和羽化不变。
	float board_t = clamp((world.y - board_y.x) / max(board_y.y - board_y.x, 0.01), 0.0, 1.0);
	vec2 board_span = mix(board_edges.xy, board_edges.zw, board_t);
	vec2 board = vec2(max(board_span.x - world.x, world.x - board_span.y),
		max(board_y.x - world.y, world.y - board_y.y)) + vec2(13.0, 24.0);
	float outside = smoothstep(-21.0, 50.0, max(board.x, board.y));
	float pavement = smoothstep(387.0, 406.0, world.y);
	float border = (1.0 - smoothstep(365.0, 444.0, abs(p.x))) * (1.0 - smoothstep(78.0, 99.0, abs(p.y)));
	float alpha = (low * 0.42 + pulse * 0.66) * strength * mix(0.35, 1.0, outside) * pavement * border;
	vec3 world_point=field_on_deck(world,1.5);
    float route=texelFetch(scene_light_data,ivec2(3,7),0).x;
    vec3 urban=field_face(world_point,route,3)*.55+field_face(world_point,route,4)*.45;
    urban/=1.0+max(urban.r,max(urban.g,urban.b))*.6;
    vec3 mist=mix(clamp(vec3(.27,.35,.44)+sqrt(max(urban,vec3(0)))*.34,0.0,1.0),vec3(.81,.85,.89),illuminated*.84+.10*vapor);
	COLOR = vec4(mist, min(alpha*water_available, 0.52));
}
