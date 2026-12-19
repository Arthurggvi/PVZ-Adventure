## 莫伊的加急配送。斜坡急刹和横穿三路沿用原刃的实际投影，送达后的蛋糕没有二次命中。
extends "res://scripts/adventure/skills/unemployed_reaper_slash.gd"

## 路面与车身的绘制工具。
const Fx := preload("res://scripts/adventure/skills/city_life/field.gd")
## 骑手、导航和甜品。
const Route := preload("res://scripts/adventure/skills/city_life/moi_route.gd")
## 刀口采样原图集，换用反光漆和奶油色。
const EXPRESS := preload("res://shaders/adventure/city_life_express.gdshader")

## 让 [param shaded] 继续使用原斩击的姿态和动作格。奶油与车身保留完整色彩。
func _prepare_art(shaded: ShaderMaterial) -> void:
	_world_atlas = Route.SHEET
	shaded.shader = EXPRESS
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

## 车身经过刀光前方。保留原有落刀声，在蓄力段补入短促的发动声。
func _ready() -> void:
	super()
	_blade.show_behind_parent = true
	create_tween().set_ignore_time_scale(true).tween_callback(_depart).set_delay(WINDUP_START)

## 战场仍有效时只鸣笛一次。
func _depart() -> void:
	if not is_queued_for_deletion() and _context.is_active():
		Fx.sound(self, "scoot", -4.0, 1.08 if _lanes.is_empty() else 0.93)

## 斜坡以中心线落地，横斩则在每条实际攻击路上压一条车辙。
func _draw_ground() -> void:
	var a := Fx.gate(_age, -0.35, -0.08, 0.58, 2.20) # 车身退场后一点点隐去。
	if a < 0.004:
		return
	if _lanes.is_empty():
		_road(_blade_to_world * Vector2(0, -0.37), _blade_to_world * Vector2(0, 0.35), 41.0, a)
	else:
		for lane: int in _lane_bounds: # 每一条都使用锁定的落刀跨度。
			var rect: Rect2 = _lane_bounds[lane] # 端点落在真实地格边缘。
			_road(Vector2(rect.end.x, rect.get_center().y), Vector2(rect.position.x, rect.get_center().y), 25.0, a * 0.84)

## 在 [param first] 到 [param last] 之间铺设 [param width] 像素宽的导航轨迹，[param a] 为轮迹可见度。
func _road(first: Vector2, last: Vector2, width: float, a: float) -> void:
	var span := first.distance_to(last) # 短路只显示一组反光标。
	var axis := first.direction_to(last) # 向前为局部正横轴。
	_ground.draw_set_transform(first, axis.angle())
	_ground.draw_rect(Rect2(0, -width * 0.5, span, width), Color(Route.GRAPE, a * 0.49))
	for bank: int in [-1, 1]: # 双侧反光边。
		var y := bank * width * 0.47 # 护边内移一小段。
		_ground.draw_line(Vector2(0, y), Vector2(span, y), Color(Route.HONEY, a * 0.8), 2.0, true)
	var count := maxi(roundi(span / 58.0), 1) # 标线随地格投影等分。
	for i: int in count: # 明度波从出发点跑到终点。
		var x := span * (i + 0.5) / count # 标线中心。
		var pulse := 0.57 + 0.43 * cos(1.0 * i - 10.0 * _age) # 地面亮度在接触时达到峰值。
		var points := PackedVector2Array([Vector2(x - 6, -width * 0.27), Vector2(x + 4, 0), Vector2(x - 6, width * 0.27)]) # 反光箭头。
		_ground.draw_polyline(points, Color(Route.CREAM, pulse * a), 4.0, true)
	_ground.draw_set_transform(Vector2.ZERO)

## 斜坡急刹令甜品向下飞出。横向三车按路况前后错开，领车在正中。
func _draw() -> void:
	if _age < -0.35 or _age > 1.7:
		return
	if _lanes.is_empty():
		_drop()
		return
	var center_y := _blade_to_world.origin.y # 靠近中央的车携带保温箱。
	for lane: int in _lane_bounds: # 遵照实际剩余的攻击路数量。
		var area: Rect2 = _lane_bounds[lane] # 行高决定头盔与拖尾大小。
		var side := signf(area.get_center().y - center_y) if absf(area.get_center().y - center_y) > area.size.y * 0.45 else 0.0 # 前后两路错峰。
		_sprint(area, side)

## 纵斩先下坡冲刺，急刹将蛋糕沿惯性抛向定位点。接触瞬间前轮处在刃心。
func _drop() -> void:
	var unit := clampf(_blade_to_world.y.length() / 737.0, 0.58, 1.19) # 保持较小地形中的演出比例。
	var progress := smoothstep(-0.35, 0.34, _age) # 最快的过线时点与实际落刀重合。
	var stop := smoothstep(0.09, 0.40, _age) # 刹车时车头抬起。
	var pin := _blade_to_world * Vector2(0, 0.35) # 定位点位于下坡接地处。
	var wheel := _blade_to_world * Vector2(0, lerpf(-0.36, 0.21, progress)) # 出发段对齐原始刀线。
	var a := Fx.gate(_age, -0.35, -0.16, 0.45, 0.87) # 画面停顿后轻退。
	var tilt := -0.47 + stop * 0.62 - 0.23 * sin(stop * PI) # 轮胎贴地时回弹。
	var center := wheel + Vector2(30, -43).rotated(tilt) * unit # 以轮心为锚。
	Route.pin(self, pin, 99 * unit, _age, Fx.gate(_age, -0.35, -0.14, 0.19, 0.51))
	if a > 0.004:
		var start := center - _blade_to_world.y * (0.31 - 0.23 * stop) # 刹车后短尾收拢。
		Route.trail(self, PackedVector2Array([start, start.lerp(center, 0.57), center]), 55.0 * unit, a * (1.0 - stop), true)
		Route.rider(self, center, false, tilt, _age * 26.0, true, 164.0 * unit, a)
		var u := smoothstep(0.06, 0.57, _age) # 顶盖掀开，蛋糕脱手。
		var toss := Vector2(84 * smoothstep(0.22, 0.73, u), 169) * sin(u * PI) * unit # 先从后箱上方翻过头盔，再顺制动惯性飞到车前。
		var cake := (center + Vector2(57, -10) * unit).lerp(pin, u) - toss # 运动终点始终是奶油中心。
		Fx.stamp(self, Route.SHEET, 2, cake, (56 + 67 * u) * unit, -u * 3.92, Color(Color.WHITE, Fx.gate(_age, 0.05, 0.16, 0.47, 0.58)))
	Route.splash(self, pin, 175.0 * unit, _age - 0.50, -1.0)

## 在 [param area] 中按 [param side] 区分中路领车与两翼。每辆车在斩击波后紧贴本路送达。
func _sprint(area: Rect2, side: float) -> void:
	var lead := is_zero_approx(side) # 领车早于两侧的幽灵。
	var unit := clampf(area.size.y / 99.0, 0.57, 1.23) # 换算到实格高度。
	var t := _age - (0.0 if lead else 0.116 + side * 0.062) # 错开前后排的动作。
	var a := Fx.gate(t, -0.32, -0.12, 0.43, 0.71) # 车队在场时长。
	var u := smoothstep(-0.33, 0.65, t) # 进出两端减速。
	var target := Vector2(area.position.x + 0.088 * area.size.x, area.get_center().y + 20.0 * unit) # 行末奶油只飞溅一次。
	if a > 0.004:
		var pos := Vector2(lerpf(area.end.x, target.x, u), area.get_center().y - unit * (8.0 + 14.0 * sin(u * TAU + side))) # 保持车身处于对应行。
		var tail := pos + Vector2(1, 0.14 * side) * minf(241.0 * unit, area.end.x - pos.x) # 飞行痕迹不越出发端。
		Route.trail(self, PackedVector2Array([tail, pos.lerp(tail, 0.55), pos]), unit * (51 if lead else 32), a, lead)
		Route.rider(self, pos, false, 0.12 + 0.09 * sin(u * PI), t * 21.0, lead, (134 if lead else 96) * unit, a)
	Route.splash(self, target, (119 if lead else 76) * unit, t - 0.49, -1.0)
