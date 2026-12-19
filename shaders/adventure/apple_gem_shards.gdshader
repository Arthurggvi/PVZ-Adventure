// 苹果断面在局部三维空间中翻滚，投影后仍用原战场的二维层级。每块晶体都以自己的面法线接受场景光。
shader_type canvas_item;
#include "res://shaders/adventure/apple_gem_optics.gdshaderinc"

uniform float age; // 自碰撞开始的战斗秒数。
uniform float ground; // 爆心到真实弹影的像素距离。
uniform float spin; // 果体撞击时的自转角。
uniform float phase; // 同帧不同落点的碎裂差异。
uniform vec3 core; // 最大晶体的位置与转角，和附在该断面上的真实点光共用。
uniform sampler2D lens : filter_linear, repeat_disable; // 与实际 PointLight2D 共用衰减曲线。
uniform mat4 sources; // 主光与果心光，每盏各占两列，分别是光心高度直径、光色与强度。
varying vec3 transmitted_light; // 只在晶体内部透过背面的光通量。
varying vec3 face; // 旋转后的平面法线。
varying vec3 bary; // 三角形重心权重，供切边抗锯齿。
varying vec2 plane; // 断面局部位置。
varying vec2 state; // 消隐权重与独立折射相位。

// 用 [param p] 的质心作为固定种子。同一块晶体的所有切面必须走同一条轨迹。
vec3 seeds(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973)); // 三个独立的扰动分量。
	q += dot(q, q.yxz + 33.33);
	return fract((q.xxy + q.yzz) * q.zyx);
}

// [param a] 为屏幕平面内的旋转弧度。
mat2 rotate_z(float a) {
	vec2 axis = vec2(cos(a), sin(a)); // 局部水平轴。
	return mat2(axis, vec2(-axis.y, axis.x));
}

// 按 [param axis] 绕轴旋转 [param p]。[param cs] 保存角度的余弦、正弦，顶点和面法线共用。
vec3 tumble(vec3 p, vec3 axis, vec2 cs) {
	return p * cs.x + cross(axis, p) * cs.y + axis * dot(axis, p) * (1.0 - cs.x);
}

// [param p] 为断面世界位置，[param n] 为该面的朝向。[param emitter]、[param power] 取自同一盏真实点光。
// 引擎逐灯阶段处理正面反射，这里只计算从晶体背面进入并在内部散射的分量。
vec3 through_face(vec2 p, vec3 n, vec4 emitter, vec3 power) {
	vec2 offset = emitter.xy - p; // 从表面到光心的平面距离。
	vec3 ray = normalize(vec3(offset, max(emitter.z, 0.01))); // 将原生灯高度纳入入射方向。
	float facing = clamp(dot(n, ray), -1.0, 1.0); // 背向光源的面更容易透出背光。
	float weight = textureLod(lens, vec2(0.5) - offset / max(emitter.w, 1.0), 0.0).r; // 沿用实际灯具的覆盖范围。
	return power * (weight * (0.78 + 0.48 * max(-facing, 0.0)));
}

void vertex() {
	vec2 tag = floor(UV / 64.0 + 0.5); // 类型和三角形顶点序号。
	bool splash = tag.x == 2.0; // 溅射标志属于两块断面网格，所有受击点共享。
	vec2 origin = UV - 64.0 * tag; // 原果体坐标中的碎片质心。
	vec3 r = seeds(origin + vec2(phase, -phase)); // 初速度、高度和寿命。
	vec3 s = seeds(origin.yx - vec2(11.3, 4.8)); // 不依赖战斗随机数的转轴和折射相位。
	float t = age * (splash ? 1.62 : 1.0); // 受击框边缘的两块晶体先退场。
	float life = 0.56 + 0.14 * r.z; // 错开各块沉降后的消隐时刻。
	float opacity = 1.0 - smoothstep(life - 0.21, life, t); // 保留厚度到落地，再整体淡出。
	mat2 pose = rotate_z(spin); // 和离场果体对齐。
	vec2 start = pose * origin; // 断开的起点。
	vec2 dir = rotate_z((s.x - 0.5) * 0.48) * normalize(start + vec2(0.001)); // 大块沿各自的断面分开。
	float width = splash ? 22.0 : mix(35.0, 59.0, r.x); // 溅射收在接触点附近。
	float travel = 1.0 - exp(-t * 6.5); // 初次撞击先崩开，再靠惯性滑行。
	float lift = mix(61.0, 122.0, r.y); // 较短的抛起弧线。
	vec2 pos = start + dir * vec2(1.0, 0.72) * travel * width; // 断口质心的位置。
	pos.y += (540.0 * t - lift) * t;
	float floor_y = (splash ? 34.0 : max(12.0, ground - 5.0)) + 16.0 * (s.y - 0.5); // 弹影对应地面，留出半块晶体的厚度。
	float bounce = clamp((pos.y - floor_y) / 46.0, 0.0, 1.0); // 落地后仅回弹一次。
	pos.y = min(pos.y, floor_y) - 4.2 * sin(PI * bounce);
	float roll = (4.4 + s.z * 6.0) * (t + 0.04 * travel) + 0.72 * bounce; // 放缓自旋，保留整片反光。
	vec3 axis = normalize(vec3(2.0 * s.xy - 1.0, r.z - 0.46)); // 每一块有独立的三维自旋轴。
	if (tag.x == 1.0) {
		pos = start + core.xy;
		roll = core.z;
		axis = vec3(0.6, 0.8, 0.0);
		opacity = 1.0 - smoothstep(0.42, 0.65, t);
	}
	vec2 cs = vec2(cos(roll), sin(roll)); // 前后两面共享自旋角。
	bary = vec3(equal(vec3(tag.y), vec3(0.0, 1.0, 2.0)));
	vec3 p = vec3(pose * VERTEX, COLOR.a * 16.0 - 8.0); // 高度从顶点色还原。
	vec3 n = COLOR.rgb * 2.0 - 1.0; // 原切面外法线。
	n.xy = pose * n.xy;
	face = tumble(normalize(n), axis, cs);
	p = tumble(p, axis, cs);
	float lift_scale = smoothstep(0.0, 0.09, t) * (1.0 - smoothstep(0.23, 0.54, t)); // 透视放大保持到开始下落。
	float size = (1.0 + (0.56 + 0.28 * s.y) * lift_scale) * (0.8 + 0.2 * opacity); // 淡出时不缩成散点。
	plane = p.xy / 7.0;
	VERTEX = pos + p.xy * size * (1.0 + 0.027 * p.z);
	vec2 world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy; // 每个溅射实例独立定位到原生点光。
	vec2 world_x = normalize(MODEL_MATRIX[0].xy); // 由网格局部坐标还原未受相机影响的方向。
	vec3 world_face = vec3(mat2(world_x, vec2(-world_x.y, world_x.x)) * face.xy, face.z); // 当前断面世界法线。
	transmitted_light = through_face(world, world_face, sources[0], sources[1].rgb)
		+ through_face(world, world_face, sources[2], sources[3].rgb);
	vec2 axis_x = (CANVAS_MATRIX * MODEL_MATRIX)[0].xy; // 溅射网格还带有指向真实接触点的额外旋转。
	magnification = length(axis_x);
	vec2 right = normalize(axis_x); // 镜头与网格共同确定切面的画布朝向。
	face.xy = mat2(right, vec2(-right.y, right.x)) * face.xy;
	state = vec2(opacity, s.z);
}

void fragment() {
	vec3 distances = bary / max(fwidth(bary), vec3(0.0001)); // 当前像素到各断边的屏幕距离。
	float rim = min(distances.x, min(distances.y, distances.z)); // 最近切边，用于产生实际倾斜的倒角。
	vec2 bevel_axis = -vec2(dFdx(rim), dFdy(rim) * sign(dFdy(SCREEN_UV.y))); // 倒角法线向晶片外侧偏转。
	if (face.z <= 0.0 || state.x <= 0.0) {
		discard;
	}
	float bevel = 1.0 - smoothstep(0.0, 1.16 * magnification, rim); // 窄倒角只改变反射方向和厚度。
	vec3 n = normalize(face + vec3(bevel_axis, 0.0) * (0.64 * bevel)); // 翻滚后的真实切面，保留迎光与背光的区别。
	float thickness = mix(0.18, 0.71, bary.z) + 0.23 * (1.0 - n.z); // 从薄断口到完整果心的相对光程。
	float depth = thickness * (1.0 - 0.65 * bevel); // 最外缘的薄层减少吸收。
	vec3 tint = stone_color(n, depth, state.y + 0.19 * plane.x); // 色散与同一块晶体一起转动。
	NORMAL = n;
	reflectance = tint * 0.69;
	vec3 indirect = scene_glass(SCREEN_UV, SCREEN_PIXEL_SIZE, n, tint, depth, 0.64); // 反射、色散与背景折射。
	vec3 scatter = transmitted_light * mix(tint, fire_tint.rgb, 0.61 * bevel) * (1.84 - 1.4 * depth + 1.25 * bevel); // 薄棱透光强于果心。
	COLOR = vec4(indirect + scatter, state.x);
}
