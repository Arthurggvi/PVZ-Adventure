// 星图绘制沿边缘投下巡逻灯反光。视口内侧完全透明，不截取战场画面。
shader_type canvas_item;
render_mode unshaded;

// 与原星图绘制共用窗口、余量、计时状态、流速和碰撞脉冲。
uniform vec2 view_size = vec2(1066.0, 600.0);
uniform float presence = 0.0;
uniform float energy = 0.0;
uniform float reserve = 1.0;
uniform float running = 0.0;
uniform float phase = 0.0;
uniform float surge = 0.0;

void fragment() {
	vec2 p = min(UV, vec2(1.0) - UV) * view_size; // 所在点离最近屏幕边界的逻辑像素。
	float unit = min(view_size.x / 1066.0, view_size.y / 600.0); // 跟随视口等比。
	float edge = min(p.x, p.y * 1.34) / max(unit, 0.01); // 上下端给操作区让路。
	float band = 1.0 - smoothstep(0.0, 82.0, edge); // 只有两侧和上下窄带有颜色。
	float side = step(0.5, UV.x); // 路灯左右错开。
	float wave = 0.5 + 0.5 * sin((UV.y - side) * 3.6 + phase * 3.0); // 持续缓慢扫动，无闪烁切换。
	float along = (UV.y - 0.5) * view_size.y * (1.0 - 2.0 * side) / max(unit, 0.01); // 两侧路标朝相反方向移动。
	float lane = (1.0 - smoothstep(2.5, 5.2, abs(edge - 7.3))) * smoothstep(13.0, 60.0, p.y); // 车道反光带。
	float tape = abs(fract((along - edge * 0.6) / 31.0 - phase * (0.7 + 0.84 * running)) - 0.5); // 间隔一致的反光块。
	float dashes = lane * (1.0 - smoothstep(0.23, 0.30, tape)); // 反光块边缘抗锯齿。
	float caution = (1.0 - smoothstep(0.04, 0.30, reserve)) * running; // 余量不足时换琥珀色。
	vec3 patrol = mix(vec3(0.09, 0.55, 1.0), vec3(0.99, 0.22, 0.22), smoothstep(0.14, 0.95, wave)); // 冰蓝和红灯反光。
	vec3 gold = mix(vec3(0.97, 0.96, 0.77), vec3(1.0, 0.61, 0.12), caution); // 警戒色。
	float strength = 0.29 + energy * 0.32 + surge * 0.35 + caution * 0.22; // 裁切力度只推亮边缘。
	float base = band * band * (0.64 + wave * 0.36) * strength; // 中心衰减到透明。
	vec3 tint = mix(patrol, gold, max(dashes, caution * 0.51)); // 反光边缘比底色暖。
	COLOR = vec4(tint, clamp(base + dashes * 0.42, 0.0, 0.81) * presence);
}
