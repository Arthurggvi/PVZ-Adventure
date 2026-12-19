## 研究所铭牌的小图章。只绘制可辨认的符号，所有交互由底下的原生按钮负责。
extends Control
class_name ResearchGrowthGlyph

## 效果、触发条件与操作共用同一种线条和雕刻层次。
enum Kind { SUN, HEAL, REFRESH, BURST, LANCE, SNOW, CLOCK, BOLT, SHIELD, FLAG,
	LOCK, UNLOCK, CHEVRON, CHECK, INFO, CROSS, STAR }

## 背侧压印线，在亮底和暗底上均能辨认。
const SHADOW := Color("26180fdf")
## 新技能机制的工具图形。
const EFFECTS: Dictionary = {
	CharacterSkillRoster.Effect.SUN: Kind.SUN,
	CharacterSkillRoster.Effect.HEAL: Kind.HEAL,
	CharacterSkillRoster.Effect.CARD_REFRESH: Kind.REFRESH,
	CharacterSkillRoster.Effect.FIELD_HIT: Kind.BURST,
	CharacterSkillRoster.Effect.FRONT_HIT: Kind.LANCE,
	CharacterSkillRoster.Effect.SLOW: Kind.SNOW,
	CharacterSkillRoster.Effect.RECHARGE: Kind.CLOCK,
	CharacterSkillRoster.Effect.TAIL_SWEEP: Kind.LANCE,
	CharacterSkillRoster.Effect.MAX_HEALTH_HEAL: Kind.HEAL,
	CharacterSkillRoster.Effect.COLD_VULNERABILITY: Kind.SNOW,
	CharacterSkillRoster.Effect.COLD_DURATION: Kind.CLOCK,
	CharacterSkillRoster.Effect.SOLAR_BLAST: Kind.BURST,
	CharacterSkillRoster.Effect.SOLAR_BEAM: Kind.BOLT,
	CharacterSkillRoster.Effect.SOLAR_PRODUCTION: Kind.CLOCK,
}

## 当前图章的形状。
var _kind: Kind = Kind.STAR
## 当前压印亮色。
var _ink: Color = Color("ffe4a9")

## 添加 [param kind] 的图章至 [param parent] 的 [param bounds]，使用 [param ink] 着色。
static func mount(parent: Control, bounds: Rect2, kind: Kind, ink: Color = Color("ffe4a9")) -> ResearchGrowthGlyph:
	var glyph := ResearchGrowthGlyph.new() # 同一符号控件按显式范围放置。
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glyph.position = bounds.position
	glyph.size = bounds.size
	parent.add_child(glyph)
	glyph.set_glyph(kind, ink)
	return glyph

## 按 [param effect] 取技能作用图章，未知效果使用原有主动的星徽。
static func for_effect(effect: CharacterSkillRoster.Effect) -> Kind:
	return EFFECTS.get(effect, Kind.STAR)

## 将 [param kind] 与 [param ink] 设为当前图章。
func set_glyph(kind: Kind, ink: Color) -> void:
	_kind = kind
	_ink = ink
	queue_redraw()

## 坐标以图章中心为原点；缩放后仍保留完整描边。
func _draw() -> void:
	draw_set_transform(size * 0.5, 0.0, Vector2.ONE * (minf(size.x, size.y) / 64.0))
	match _kind:
		Kind.SUN:
			_draw_sun()
		Kind.HEAL:
			_stamp(PackedVector2Array([Vector2(-8,-25), Vector2(8,-25), Vector2(8,-8), Vector2(25,-8),
				Vector2(25,8), Vector2(8,8), Vector2(8,25), Vector2(-8,25), Vector2(-8,8),
				Vector2(-25,8), Vector2(-25,-8), Vector2(-8,-8)]))
		Kind.REFRESH:
			_draw_refresh()
		Kind.BURST:
			_draw_star(25.0, 10.0, 8)
		Kind.LANCE:
			_stamp(PackedVector2Array([Vector2(-23,18), Vector2(13,-14), Vector2(2,-18), Vector2(25,-25),
				Vector2(21,0), Vector2(16,-9), Vector2(-18,24)]))
			_stroke(PackedVector2Array([Vector2(-26,4), Vector2(-10,-11)]), 2.8)
		Kind.SNOW:
			_draw_snow()
		Kind.CLOCK:
			_ring(22.0)
			_stroke(PackedVector2Array([Vector2(0,-13), Vector2.ZERO, Vector2(10,6)]), 4.5)
		Kind.BOLT:
			_stamp(PackedVector2Array([Vector2(4,-29), Vector2(-23,5), Vector2(-4,5), Vector2(-10,28),
				Vector2(23,-8), Vector2(4,-8)]))
		Kind.SHIELD:
			_stamp(PackedVector2Array([Vector2(0,-24), Vector2(23,-15), Vector2(21,5),
				Vector2(15,16), Vector2(0,27), Vector2(-15,16), Vector2(-21,5), Vector2(-23,-15)]))
			_stroke(PackedVector2Array([Vector2(-9,1), Vector2(-3,8), Vector2(11,-9)]), 3.0, _ink.darkened(0.55))
		Kind.FLAG:
			_stroke(PackedVector2Array([Vector2(-15,25), Vector2(-15,-24), Vector2(22,-24),
				Vector2(12,-13), Vector2(22,-3), Vector2(-15,-3)]), 5.0)
		Kind.LOCK, Kind.UNLOCK:
			_draw_lock(_kind == Kind.UNLOCK)
		Kind.CHEVRON:
			_stroke(PackedVector2Array([Vector2(-8,-18), Vector2(10,0), Vector2(-8,18)]), 6.0)
		Kind.CHECK:
			_stroke(PackedVector2Array([Vector2(-21,0), Vector2(-7,15), Vector2(22,-18)]), 7.0)
		Kind.INFO:
			_ring(23.0)
			_stroke(PackedVector2Array([Vector2(0,-2), Vector2(0,12)]), 5.0)
			draw_circle(Vector2(0,-11), 3.5, _ink, true, -1.0, true)
		Kind.CROSS:
			_stroke(PackedVector2Array([Vector2(-15,-15), Vector2(15,15)]), 5.5)
			_stroke(PackedVector2Array([Vector2(15,-15), Vector2(-15,15)]), 5.5)
		Kind.STAR:
			_draw_star(26.0, 12.0, 5)

## 绘制带压印阴影的 [param radius] 圆环。
func _ring(radius: float) -> void:
	draw_arc(Vector2(0, 1.5), radius, 0.0, TAU, 32, SHADOW, 7.0, true)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 32, _ink, 3.8, true)

## 绘制 [param points]、[param width] 的压印描线；[param color] 为空时沿用铭牌墨色。
func _stroke(points: PackedVector2Array, width: float, color: Color = Color.TRANSPARENT) -> void:
	draw_polyline(points, SHADOW, width + 3.0, true)
	draw_polyline(points, _ink if color.a == 0.0 else color, width, true)

## 填充并描边 [param points] 围住的铜片。
func _stamp(points: PackedVector2Array) -> void:
	draw_colored_polygon(points, _ink)
	points.append(points[0])
	draw_polyline(points, SHADOW, 2.7, true)
	draw_polyline(points, _ink.lightened(0.18), 1.0, true)

## 按 [param outer]、[param inner] 两个半径画 [param tips] 角星或爆发图章。
func _draw_star(outer: float, inner: float, tips: int) -> void:
	var points := PackedVector2Array() # 星角与内凹交替，主题形状可以直观分辨。
	for i: int in range(tips * 2): # 使用整角步幅，正上方保留一个顶点。
		var direction := Vector2.UP.rotated(PI * i / tips) # 相邻两点为一枚星角。
		points.append(direction * (outer if i % 2 == 0 else inner))
	_stamp(points)

## 阳光使用中央日轮和八道光芒。
func _draw_sun() -> void:
	draw_circle(Vector2.ZERO, 13.0, SHADOW, true, -1.0, true)
	draw_circle(Vector2.ZERO, 10.5, _ink, true, -1.0, true)
	for i: int in range(8): # 让图形区别于时钟。
		var direction := Vector2.UP.rotated(TAU * i / 8.0) # 每道日芒保持同样长度。
		_stroke(PackedVector2Array([direction * 17.0, direction * 26.0]), 4.0)

## 双回转箭头表示冷却推进，与固定时钟区分。
func _draw_refresh() -> void:
	for half: int in range(2): # 两个箭头围绕同一中心旋转。
		var start: float = -2.84 + PI * half # 每一段圆弧首角。
		var finish: float = start + 2.1 # 箭头末角。
		draw_arc(Vector2.ZERO, 20.0, start, finish, 18, SHADOW, 8.0, true)
		draw_arc(Vector2.ZERO, 20.0, start, finish, 18, _ink, 4.8, true)
		var tip := Vector2.from_angle(finish) * 20.0 # 贴合弧尾的箭头。
		var tangent := Vector2.from_angle(finish + PI * 0.5) # 向前旋转方向。
		_stamp(PackedVector2Array([tip + tangent * 7.0, tip - tangent * 7.0 + tip.normalized() * 7.0,
			tip - tangent * 7.0 - tip.normalized() * 7.0]))

## 六角冰晶对应寒冷和减速。
func _draw_snow() -> void:
	for i: int in range(6): # 每支冰晶从中心伸出。
		var axis := Vector2.UP.rotated(TAU * i / 6.0) # 当前冰晶主轴。
		_stroke(PackedVector2Array([Vector2.ZERO, axis * 26.0]), 3.6)
		_stroke(PackedVector2Array([axis * 22.0 + axis.orthogonal() * 8.0, axis * 14.0,
			axis * 22.0 - axis.orthogonal() * 8.0]), 3.6)

## 绘制 [param opened] 指定闭合或开启的技能锁。
func _draw_lock(opened: bool) -> void:
	var shackle := Vector2(6, -11) if opened else Vector2(0, -5) # 打开的锁梁抬起并错开锁身。
	draw_arc(shackle, 13.0, PI, TAU, 18, SHADOW, 9.0, true)
	draw_arc(shackle, 13.0, PI, TAU, 18, _ink, 5.0, true)
	_stamp(PackedVector2Array([Vector2(-21,-5), Vector2(21,-5), Vector2(21,21),
		Vector2(15,26), Vector2(-15,26), Vector2(-21,21)]))
	draw_circle(Vector2(0,7), 4.8, SHADOW, true, -1.0, true)
	draw_rect(Rect2(-2, 7, 4, 10), SHADOW)
