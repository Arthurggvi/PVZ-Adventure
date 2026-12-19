## 灵魂摆渡的环城派送。领车和每只跟车幽灵一一对应实际飞行的刀锋。
extends "res://scripts/adventure/skills/unemployed_reaper_soul_ferry.gd"

## 渐变、闪光和短音。
const Fx := preload("res://scripts/adventure/skills/city_life/field.gd")
## 导航、骑手和跟车幽灵。
const Route := preload("res://scripts/adventure/skills/city_life/moi_route.gd")

## 仅在穿着骑手服施法时装配。
func _prepare_art() -> void:
	_atlas = Route.SHEET
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

## 启程鸣笛，保持整段原风声的起止位置。
func _play_cast() -> void:
	super()
	if not is_queued_for_deletion() and _context.is_active():
		Fx.sound(self, "scoot", -5.0, 1.10)

## 最后一名回站时同步响起签收铃。
func _play_return() -> void:
	super()
	if not is_queued_for_deletion() and _context.is_active():
		Fx.sound(self, "dispatch", -5.0)

## 导航点只在发车和最后一名回站时显示，留出战场中部。
func _draw() -> void:
	if _elapsed < REVEAL:
		return
	var flight := _elapsed - THROW # 出发秒与判定一致。
	var start := Fx.gate(flight, -0.38, -0.15, 0.07, 0.53) # 头车出发。
	var home := Fx.gate(flight - _motion_end, -0.50, -0.10, 0.19, 0.51) # 末车归位。
	var at := _edge_at(0.0) + Vector2(0, 0.26 * _blade_size) # 出发点以共同的探针为锚。
	Route.pin(self, at, _blade_size * 0.91, flight, maxf(start, home))
	for index: int in range(_passes.size() - 1, -1, -1): # 后车先画，弯道领车压住尾迹。
		_draw_blade(index, flight - float(index) * STAGGER)
	for spark: Spark in _sparks: # 仅在真实切中后弹出糖星。
		var t := _elapsed - spark.born_at # 接触后的实秒。
		var a := Fx.gate(t, -0.013, 0.04, 0.11, 0.38) # 与上一枚略有交叠。
		if a < 0.01:
			continue
		var ray := _center.direction_to(spark.position) # 星光朝轨道外侧散开。
		var point := spark.position + ray * _blade_size * t * 1.36 # 拉开和后续队员的距离。
		Fx.glint(self, point, 0.21 * _blade_size * a, Color(Route.CREAM, a), -0.45 + t)
		Fx.glint(self, point - ray.orthogonal() * 14.0, 0.075 * _blade_size * a, Color(Route.BERRY, a), 0.22 + t)

## [param index] 号队员随自己的 [param local] 飞行实秒出入站点。取样直接落在连续碰撞使用的圆心上。
func _draw_blade(index: int, local: float) -> void:
	var a := Fx.gate(local, -0.075, 0.041, ORBIT - 0.055, ORBIT + 0.19) # 刚出站和入站时逐渐隐现。
	if a < 0.004:
		return
	var lead := index == 0 # 头车带有前灯及保温箱。
	var span := _blade_size * (0.94 if lead else 0.66 - 0.024 * index) # 避免两端慢弯的跟车遮挡。
	var edge := _edge_at(local) # 真正的车身中心。
	var from := maxf(0.0, local - (0.186 if lead else 0.126)) # 前后间隔按原技能固定。
	var end := clampf(local, 0.0, ORBIT) # 进站时收尾。
	if end - from > 0.017:
		var path := PackedVector2Array() # 共享原刀刃位置取样。
		path.resize(TRAIL_SAMPLES)
		for i: int in TRAIL_SAMPLES: # 不外推下一份碰撞。
			path[i] = _edge_at(lerpf(from, end, float(i) / (TRAIL_SAMPLES - 1)))
		Route.trail(self, path, minf(0.46 * span, path[0].distance_to(path[-1]) * 0.65), a, lead)
	var forward := _edge_at(end + 0.019) - _edge_at(end - 0.019) # 按真实曲线转向。
	var face := forward.x >= 0.0 # 圆弧下半段向左。
	var lean := clampf(atan2(forward.y, absf(forward.x)), -0.58, 0.58) * (1.0 if face else -1.0) # 压弯时不翻车。
	Route.rider(self, edge, face, lean, 20.0 * local, lead, span, a * (1.0 if lead else 0.94 - index * 0.052))
